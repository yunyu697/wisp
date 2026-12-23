import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/utils/format.dart';
import '../../models/device.dart';
import '../../models/transfer.dart';
import '../../services/receiver_service.dart';
import '../../services/trust_store.dart';
import '../../state/app_state.dart';
import '../pages/contacts_page.dart';
import '../pages/history_page.dart';
import '../pages/messages_page.dart';
import '../pages/send_page.dart';
import '../pages/settings_page.dart';
import '../responsive.dart';
import '../widgets/device_tile.dart';
import '../widgets/wisp_bottom_nav.dart';
import '../widgets/wisp_motion.dart';
import '../widgets/wisp_title_bar.dart';

/// 指纹只露前 8 位，大写。
///
/// 弹层上写全 64 位没人读得下去；前 8 位够用户在两台设备之间对一眼"是不是
/// 变过"，也够拿设置页「固定指纹」那几条对得上。
String _shortFingerprint(String? raw) {
  final String fp = (raw ?? '').replaceAll(RegExp(r'[:\s]'), '').toUpperCase();
  if (fp.isEmpty) return '（未知）';
  return fp.length <= 8 ? fp : '${fp.substring(0, 8)}…';
}

/// 主容器：四个页面（会话 / 联系人 / 文件 / 设置）+ 磨砂底栏 + 接收请求的拦截层。
///
/// 导航照设计稿只有四项：设备发现收进「会话 → 新消息」，发文件通过
/// 拖拽 / 重发触发的「发送」路由页完成，不再各占导航位。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  // 默认落在「会话」（index 0）：打开就是三栏聊天主场。
  // 四个页面常驻同一棵树：切换时直接换页，不再做整页横移。
  // 微信的底部四栏是「瞬时换页 + 图标轻微反馈」，整页位移会让人误以为列表被拖走。
  int _index = 0;
  int _composeTick = 0;
  int _openConversationTick = 0;
  bool _sendRouteOpen = false;
  int _unread = 0;
  AppState? _state;
  bool _sheetOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppState state = context.read<AppState>();
    if (!identical(state, _state)) {
      _state?.removeListener(_onStateChanged);
      _state = state..addListener(_onStateChanged);
      // 证书变更的确认弹层只能由界面层提供：状态层没有 context。
      state.onTrustConflict = _confirmTrustConflict;
    }
  }

  @override
  void dispose() {
    _state?.removeListener(_onStateChanged);
    if (identical(_state?.onTrustConflict, _confirmTrustConflict)) {
      _state?.onTrustConflict = null;
    }
    super.dispose();
  }

  /// 对方证书变了：停下来问一次，而不是默默连上去。
  ///
  /// 两种可能摆在用户面前，别替他猜：对方重装/换了机器，或者同网段有人冒充。
  Future<bool> _confirmTrustConflict(WispDevice device, PinnedPeer pinned) async {
    if (!mounted) return false;
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: WispColors.surface(dialogContext),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: const Text('这台设备的证书变了'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '${device.alias} 上次的证书指纹是 '
              '${_shortFp(pinned.fingerprint)}，这次是 ${_shortFp(device.fingerprint)}。',
              style: Theme.of(dialogContext).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Text(
              '对方重装过 Wisp、换过机器，都会换一张证书；同网段有人冒充它也会。'
              '确认是前者再继续——继续之后会把这台设备的固定值更新成新证书。',
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('先不发'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认并继续'),
          ),
        ],
      ),
    );
    return go == true;
  }

  String _shortFp(String fp) {
    final String value = fp.trim().toUpperCase();
    if (value.length <= 12) return value;
    return '${value.substring(0, 8)}…${value.substring(value.length - 4)}';
  }

  void _onStateChanged() {
    final AppState? state = _state;
    if (state == null) return;

    if (state.incoming != null && !_sheetOpen) {
      _sheetOpen = true;
      final IncomingRequest request = state.incoming!;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _openIncoming(request));
    }

    // 请求在别处（悬浮球气泡/系统通知）被处理掉了：把还开着的确认弹层收掉。
    //
    // 这里有两条**必须**遵守的约束，否则会把整个应用 pop 空（黑屏）：
    //
    // 1. 标志必须**当场**置 false，不能等 await 返回。
    //    `_openIncoming` 要等 showModalBottomSheet 的 Future 完成才把 _sheetOpen
    //    置回 false，而一次接收流程里 notifyListeners 会连着来好几趟
    //    （清 incoming、开传输、第一帧进度…），每一趟都看到 _sheetOpen==true
    //    就会调度好几次 pop。
    // 2. pop 之前必须确认"还有东西可 pop"。
    //    第一次 pop 关掉弹层后 canPop 就变成 false（只剩 home 这一条路由），
    //    第二次 pop 会把 home 也弹掉：Navigator 空了，框架什么都不画，
    //    窗口客户区整块纯黑，而且再也回不来。
    if (state.incoming == null && _sheetOpen) {
      _sheetOpen = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final NavigatorState nav = Navigator.of(context);
        if (!nav.canPop()) return;
        nav.pop();
      });
    }

    if (state.banner != null) {
      final String message = state.banner!;
      // 不能在通知回调里再触发一次通知，放到下一帧处理。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _state?.clearBanner();
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
      });
    }

    // 未读角标：只在数字真的变了才重建，别让传输进度那 100ms 一次的
    // notifyListeners 把整个外壳也跟着重画。
    if (state.unreadMessages != _unread) {
      _unread = state.unreadMessages;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }

    // 联系人页点了某台设备：请求打开它的会话。会话页会消费这个请求并选中/
    // push 聊天，但**外壳必须先把导航切回「会话」**——否则宽屏下只是后台
    // 把会话选中了，用户眼前还停在联系人页，表现就是「点了没反应」。
    if (state.openConversationTick != _openConversationTick) {
      _openConversationTick = state.openConversationTick;
      if (_index != kMessagesNavIndex) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _index != kMessagesNavIndex) {
            _select(kMessagesNavIndex);
          }
        });
      }
    }

    // 有内容进待发清单了（拖拽 / 历史重发）：打开发送路由页。
    // 只在计数变化时响应，避免每次 notify 都把用户拽过去。
    // 发送不再占导航位（设计稿四项：会话 / 联系人 / 文件 / 设置）。
    if (state.composeTick != _composeTick) {
      _composeTick = state.composeTick;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_sendRouteOpen) _openSendRoute();
      });
    }
  }

  void _openSendRoute() {
    _sendRouteOpen = true;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭发送',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: WispMotion.base,
      pageBuilder: (BuildContext _, __, ___) => const SendPage(),
      transitionBuilder: (
        BuildContext _,
        Animation<double> animation,
        Animation<double> secondaryAnimation,
        Widget child,
      ) =>
          FadeTransition(opacity: animation, child: child),
    ).whenComplete(() => _sendRouteOpen = false);
  }

  Future<void> _openIncoming(IncomingRequest request) async {
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    await showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 460),
      backgroundColor: WispColors.surface(context),
      barrierColor: Colors.black.withValues(alpha: 0.45),
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (BuildContext sheetContext) => _IncomingSheet(request: request),
    );
    _sheetOpen = false;
    // 用户直接下滑关掉时，视为拒绝，避免对端一直等。
    if (!request.isResolved && mounted) {
      _state?.rejectIncoming();
    }
  }

  void _select(int index) {
    if (_index == index) return;
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    const List<Widget> tabs = <Widget>[
      MessagesPage(),
      ContactsPage(),
      HistoryPage(),
      SettingsPage(),
    ];
    // 四页常驻、非当前页 Offstage：切换是瞬时的，只有导航图标做 180ms 反馈。
    // 之前用 PageView 横向扫页，从「设置」点回「会话」会连扫三页，视觉上像被拽走。
    final Widget pages = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        for (int i = 0; i < tabs.length; i++)
          Offstage(
            offstage: _index != i,
            child: TickerMode(
              enabled: _index == i,
              child: WispPageEntrance(
                active: _index == i,
                child: tabs[i],
              ),
            ),
          ),
      ],
    );

    // 仅移动端：底部导航 + 单栏。桌面端被 responsive.dart 的平台护栏
    // 直接排除，不会走到这里。
    if (!isWideLayout(context)) {
      return Scaffold(
        body: SafeArea(bottom: false, child: pages),
        bottomNavigationBar:
            WispBottomNav(index: _index, onChanged: _select, unread: _unread),
      );
    }

    // 横屏 / 宽窗口：侧边导航 + 内容区。
    // 列表型页面（会话 / 联系人）贴轨铺满，列表列 337 贴 54 图标轨；
    // 设置页分类栏同样贴轨左缘，不套居中外框，与会话 / 联系人同一左缘；
    // 文件页仍是阅读型正文列，在 980 框内居中，正文列走 kReadingContentWidth 760。
    // 只认三栏会让 900~1100 的窗口被限宽居中，两栏挤在 980 里留白。
    final bool listPage = (_index == 0 || _index == 1) &&
        isConversationSplitLayout(context);
    final bool settingsPage = _index == 3;
    final bool fullBleed = listPage || settingsPage;
    return Scaffold(
      body: Column(
        children: <Widget>[
          const WispTitleBar(),
          Expanded(
            child: Row(
              children: <Widget>[
                WispNavRail(
                  index: _index,
                  onChanged: _select,
                  unread: _unread,
                ),
                Expanded(
                  child: SafeArea(
                    // 四页 Stack 始终待在同一棵树位置。旧写法用
                    // `fullBleed ? pages : Center(ConstrainedBox(pages))` 两套结构：
                    // 从会话页切到别的页时，fullBleed true→false，父节点从 SafeArea
                    // 变成 Center，页面被卸载重建，点设置/联系人会没反应。
                    // 层数恒定、只切约束，页面状态才能跨导航保留。
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: fullBleed
                              ? double.infinity
                              : kMaxContentWidth,
                        ),
                        child: pages,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 收到传输请求：先讲清楚"谁、发什么、多大"，再让用户决定。
class _IncomingSheet extends StatelessWidget {
  const _IncomingSheet({required this.request});

  final IncomingRequest request;

  @override
  Widget build(BuildContext context) {
    // 空间读数是在弹层推开之后异步回来的（FFI 读一次磁盘），必须 watch：
    // 用 read 的话第一次构建拿到 null，之后再也不重建，警告永远不出现。
    final AppState state = context.watch<AppState>();
    final int total =
        request.files.fold(0, (int sum, TransferFile f) => sum + f.size);
    final String summary = request.isMessage
        ? '一条文字消息'
        : '${request.files.length} 个文件 · ${Format.bytes(total)}';
    final int shortfall = state.incomingShortfall ?? 0;
    final bool full = shortfall > 0;

    return SafeArea(
      key: const ValueKey<String>('incoming-sheet'),
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                DeviceAvatar(
                    kind: request.sender.kind,
                    size: 44,
                    name: request.sender.alias),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        request.sender.alias,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: WispColors.text(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(summary,
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // 2.10.0 身份一行：谁发来的、核没核对过。
            //
            // 只在这一行说三件事——核对通过、没能核对、换了证书——不做第四种
            // "看起来很安全"的装饰。换了证书就一定用警示色，并且把两次的
            // 指纹都露前 8 位：用户手里的判断依据必须是数字，不是措辞。
            if (request.identityChanged)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: WispColors.dangerOf(context).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '这台设备换了证书：上次 ${_shortFingerprint(request.trust.pinned?.fingerprint)}，'
                    '这次 ${_shortFingerprint(request.identity.declared)}。'
                    '可能是它重装了 Wisp，也可能是同网段有人在冒充——不确定就先拒绝。',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: WispColors.dangerOf(context),
                    ),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: <Widget>[
                    Icon(
                      request.identity.isVerified
                          ? WispIcons.shieldCheck
                          : WispIcons.shield,
                      size: 13,
                      color: WispColors.secondaryText(context),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        request.identity.isVerified
                            ? '证书已核对'
                                '（${_shortFingerprint(request.identity.declared)}）'
                            : request.identity.summary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: WispColors.secondaryText(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (request.isMessage)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 190),
                child: SingleChildScrollView(
                  child: Text(
                    request.text ?? '',
                    maxLines: 8,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              )
            else
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 190),
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    itemCount: request.files.length,
                    separatorBuilder: (BuildContext _, int __) =>
                        const SizedBox(height: 2),
                    itemBuilder: (BuildContext context, int index) {
                      final TransferFile file = request.files[index];
                      final Color tint = FileKind.colorFor(file.name);
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 8),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: tint.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                FileKind.iconFor(file.name),
                                size: 16,
                                color: tint,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                file.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: WispColors.text(context),
                                ),
                              ),
                            ),
                            Text(Format.bytes(file.size),
                                style: Theme.of(context).textTheme.labelMedium),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            const SizedBox(height: 18),
            // 空间预检：装不下就别让用户点。以前这条信息要等写到一半才由
            // 系统报"磁盘已满"，对方半截文件被删、还要重传。
            if (full) ...<Widget>[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: WispColors.dangerOf(context).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '接收目录装不下这次的内容：还差 ${Format.bytes(shortfall)}。'
                  '先在设置 → 接收 → 保存位置换一个磁盘，再让对方重发。',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: WispColors.dangerOf(context),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      state.rejectIncoming();
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: WispColors.secondaryText(context),
                      side: BorderSide(color: WispColors.line(context)),
                    ),
                    child: const Text('拒绝'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: full
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            state.acceptIncoming();
                          },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(full ? '空间不足' : '接收'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
