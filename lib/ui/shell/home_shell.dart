import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';
import '../../core/utils/format.dart';
import '../../models/transfer.dart';
import '../../services/receiver_service.dart';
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
    }
  }

  @override
  void dispose() {
    _state?.removeListener(_onStateChanged);
    super.dispose();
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
    // 一般页面限宽居中（kMaxContentWidth）避免被拉伸；但会话页一旦进入
    // 分栏主场就要铺满，才放得下「会话栏 / 消息流（/ 身份卡）」。
    // 只认三栏会让 900~1100 的窗口被限宽居中，两栏挤在 980 里留白。
    final bool fullBleed = _index == 0 && isConversationSplitLayout(context);
    return Scaffold(
      body: Row(
        children: <Widget>[
          WispNavRail(
            index: _index,
            onChanged: _select,
            unread: _unread,
            onProfile: () => _select(3),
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
                    maxWidth: fullBleed ? double.infinity : kMaxContentWidth,
                  ),
                  child: pages,
                ),
              ),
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
    final AppState state = context.read<AppState>();
    final int total =
        request.files.fold(0, (int sum, TransferFile f) => sum + f.size);
    final String summary = request.isMessage
        ? '一条文字消息'
        : '${request.files.length} 个文件 · ${Format.bytes(total)}';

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
                    onPressed: () {
                      Navigator.of(context).pop();
                      state.acceptIncoming();
                    },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('接收'),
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
