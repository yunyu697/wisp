import 'dart:async' show unawaited;
import 'dart:io' show File;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_theme.dart';
import '../../core/design/t1_icons.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/design/wisp_tokens.dart';
import '../../core/hotkeys.dart';
import '../../core/ime_text.dart';
import '../../core/utils/format.dart';
import '../../core/utils/open_file.dart';
import '../../core/utils/pickers.dart';
import '../../models/contact.dart';
import '../../models/device.dart';
import '../../models/message.dart';
import '../../models/transfer.dart';
import '../../state/app_state.dart';
import '../flows/send_flow.dart';
import '../responsive.dart';
import '../ant_metrics.dart';
import '../widgets/attachment_bundle.dart';
import '../widgets/contact_inspector.dart';
import '../widgets/device_sheets.dart';
import '../widgets/device_tile.dart';
import '../widgets/empty_state.dart';
import '../widgets/transfer_banner.dart';
import '../widgets/wisp_motion.dart';
import 'transfer_page.dart';

/// 消息右键/长按菜单里的一条操作。桌面右键菜单与手机长按弹层共用它，
/// 保证两端功能一致。
class _MsgAction {
  const _MsgAction({
    required this.icon,
    required this.label,
    this.subtitle,
    this.danger = false,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final String? subtitle;
  final bool danger;
  final VoidCallback onTap;
}

/// 聊天页：气泡 + 输入框 + 一键发送剪贴板。
///
/// 这是整个"发剪贴板"需求的落点：内容以消息的形式直接送到对端，
/// **不写临时文件、不走文件传输、不进传输记录**。
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.peerKey,
    this.embedded = false,
    this.showBack = false,
    this.onClose,
    this.initialQuery = '',
    this.queryToken = 0,
    this.onEscape,
  });

  final String peerKey;

  /// true = 嵌在分栏主场的消息流里：不包 Scaffold。
  final bool embedded;

  /// <900 单栏里聊天占满宽度，头部左侧给一个返回键回到列表；
  /// ≥900 两栏时不显示（列表一直在）。
  final bool showBack;

  /// 三栏里点「关闭会话」：清空选中态，下次进来默认折叠。
  final VoidCallback? onClose;

  /// 从会话列表的搜索结果点进来时带过来的搜索词。
  ///
  /// 非空时这一页一打开就处在搜索态、只列命中的消息——用户在外面搜的
  /// 是这段话，进来还让他自己在几百条里翻一遍，等于白搜。清掉搜索
  /// （右上的「取消」）就回到完整消息流，没有任何状态被写死。
  final String initialQuery;

  /// 每次「从搜索结果进入」自增一次，配合 [initialQuery] 使用。
  ///
  /// 只比字符串不够：同一个会话同一个词点第二次时字符串没变，
  /// didUpdateWidget 就不会再灌一次，用户刚取消的搜索不会重新打开。
  final int queryToken;

  /// 在会话里按 Esc（且没在搜索、输入框也没内容要留）时往外退：
  /// 嵌在三栏里时由会话列接手，把焦点还给刚进来的那一行
  /// ——键盘用户不该退回去以后还得再摸一次方向键。
  final VoidCallback? onEscape;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();

  /// 输入框焦点：焦点态只把软底压深一档，不再叠一圈绿描边——
  /// 「底色变 + 描边亮」是两套线索说同一件事，也是上一代最显旧的信号之一。
  final FocusNode _inputFocus = FocusNode(debugLabel: 'chat-input');
  /// 会话内搜索框的焦点：`Ctrl/Cmd+F` 要能把光标送进去，
  /// 不能靠 autofocus——那时搜索框还没建出来。
  final FocusNode _searchFocus = FocusNode(debugLabel: 'chat-search');
  /// 整页这一层的焦点：Esc 第一下把焦点从输入框收到这里，第二下才往外退。
  final FocusNode _pageFocus = FocusNode(debugLabel: 'chat-page', skipTraversal: true);
  AppState? _state;
  bool _sending = false;

  /// 会话内搜索：头部换成一个搜索框，消息列按关键词过滤。
  /// 退出会话（didUpdateWidget / dispose）时必须复位，否则 A 会话的搜索词
  /// 会带进 B 会话，用户看到一片「没有找到」。
  bool _searching = false;

  /// 每条消息独立的「多文件卡已展开」状态，只由点击增删。
  /// 切换会话（didUpdateWidget）或退出重进（父层用 ValueKey 重建）时清空，
  /// 新消息、滚动、rebuild 都不会动它。
  final Set<String> _expandedBundles = <String>{};

  /// 已经为哪个会话铺过草稿。避免每次依赖变化都覆盖用户正在打的字。
  String? _draftPeer;

  /// 列表是否停在底部（reverse 列表 offset 0 就是最底部）。
  /// 离底时新到的消息不抢滚动位置，只在下方浮一条"N 条新消息"。
  bool _atBottom = true;

  /// 在底部时已经看到的条数；离底后「当前条数 − 它」就是没看过的条数。
  int _seenCount = 0;

  /// 搜索态下每条命中的稳定 key：非懒列表里全部条目都会构建，
  /// 有 context 才能 `Scrollable.ensureVisible` 精确落到某一条。
  final Map<String, GlobalKey> _hitKeys = <String, GlobalKey>{};

  /// 当前停在第几条命中（按时间正序的序号）。-1 = 还没跳过。
  int _hitCursor = -1;

  /// 进搜索之前列表停在哪儿（reverse 列表里 offset 越大越靠上）。
  /// 搜索态换成另一套滚动内容，退出时不还原，用户回来就被扔在命中的位置——
  /// 「搜一下、发现不是这句、退出来继续读」是最常见的动作，位置得还给人家。
  double? _readOffset;

  /// 本页是否已把 `Ctrl/Cmd+F` 的落点登记给 [WispFind]。
  /// 被壳 Offstage 藏起来时撤销登记，免得焦点被扔进看不见的搜索框。
  bool _findRegistered = false;

  /// 在第 [delta] 条上移动命中：-1 往上（更早）、+1 往下（更晚）。
  ///
  /// 第一次点不给方向也给个落点：直接落到**最新的一条**命中——
  /// 用户搜一个词，多半想先看「最近一次说到它」。
  void _stepHit(List<ChatMessage> hits, int delta) {
    if (hits.isEmpty) return;
    final int next = _hitCursor < 0
        ? hits.length - 1
        : (_hitCursor + delta).clamp(0, hits.length - 1);
    final BuildContext? target = _hitKeys[hits[next].id]?.currentContext;
    setState(() => _hitCursor = next);
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: 0.35,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
  }

  @override
  void initState() {
    super.initState();
    _inputFocus.addListener(_onInputFocus);
    // 会话内搜索框原来一点聚焦反馈都没有（见 _searchBar），要靠这颗监听
    // 才能在焦点进出时重画那层底；两个输入框共用同一个回调，行为一致。
    _searchFocus.addListener(_onInputFocus);
    _applyInitialQuery(widget.initialQuery);
    // 进来就把手接住：焦点直接落在输入框，用户不用先点一下才能打字。
    // 带着搜索词进来的例外——那时他是来看命中的，光标塞进输入框只会挡路。
    //
    // 抢不抢焦点按**布局**判，不按窗口宽度的数字判：原来写的是
    // `width < 900`，桌面上把窗口拉窄到 900 以下也走进这条分支，于是
    // 「本来就并排显示着聊天区」的桌面窄窗反而要先手点一下输入框。
    // 而那条规则的由来是「一进来就弹软键盘挡住半屏」——软键盘只有移动端有。
    // `isWideLayout` 里桌面端恒为 true、移动端才看宽度，正好是这条口径。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_searching) return;
      if (!isWideLayout(context)) return;
      _inputFocus.requestFocus();
    });
  }

  /// 把外面带进来的搜索词灌进搜索框并进入搜索态；空串表示退出搜索。
  void _applyInitialQuery(String query) {
    final String q = query.trim();
    if (q.isEmpty) {
      if (!_searching) return;
      _search.clear();
      _searching = false;
      _hitCursor = -1;
      return;
    }
    _search.value = TextEditingValue(
      text: q,
      selection: TextSelection.collapsed(offset: q.length),
    );
    _searching = true;
    _hitCursor = -1;
  }

  void _onInputFocus() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Ctrl/Cmd+F 的落点：只有这页真的在屏上（没有被 Offstage 的壳藏起来）才登记。
    // 藏起来的页还拿着这个落点，用户在设置页按 Ctrl+F 会把焦点扔进看不见的
    // 搜索框，接着敲的字全进了搜索词。
    final bool onScreen = TickerMode.valuesOf(context).enabled;
    if (onScreen != _findRegistered) {
      _findRegistered = onScreen;
      if (onScreen) {
        // 带 mounted 判断：登记表是静态的，万一某个 State 在 dispose 前
        // 还没来得及撤销（热重载、异常路径），也不能对着已卸载的页 setState。
        WispFind.register(this, () {
          if (mounted) _startSearch();
        }, priority: 20);
      } else {
        WispFind.unregister(this);
      }
    }
    final AppState state = context.read<AppState>();
    if (identical(state, _state)) return;
    _state = state;
    // 换了状态实例但会话没换时不要重铺：那会把用户刚打的字覆盖回旧的草稿。
    if (_draftPeer != widget.peerKey) _restoreDraft(state, widget.peerKey);
    // enterChat 会 notifyListeners，直接在依赖变更期间调用等于在构建期
    // 触发重建；放到下一帧最稳。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _state?.enterChat(widget.peerKey);
    });
  }

  /// 把这台设备的草稿铺回输入框，并把光标放到末尾。
  ///
  /// 只在该会话第一次显示时调用：每次 rebuild 都铺一遍会把用户刚删掉的字
  /// 又塞回去。
  void _restoreDraft(AppState state, String peerKey) {
    _draftPeer = peerKey;
    final String saved = state.draftOf(peerKey);
    if (saved.isEmpty) {
      _input.clear();
      return;
    }
    _input.value = TextEditingValue(
      text: saved,
      selection: TextSelection.collapsed(offset: saved.length),
    );
  }

  @override
  void didUpdateWidget(ChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peerKey != widget.peerKey) {
      // 切换会话必须清空展开态，否则 A 会话展开的卡会串到 B 会话里。
      _expandedBundles.clear();
      _search.clear();
      _searching = false;
      _hitCursor = -1;
      _hitKeys.clear();
      _readOffset = null;
      // 换进来时如果带着搜索词，收起上面那步，直接把词灌进去。
      _applyInitialQuery(widget.initialQuery);
      // 新会话回到"停在底部"，别把上一个会话的离底状态带过来。
      _atBottom = true;
      _seenCount = 0;
      final AppState? state = _state;
      if (state == null) {
        _input.clear();
      } else {
        _restoreDraft(state, widget.peerKey);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _state?.enterChat(widget.peerKey);
      });
    } else if (oldWidget.queryToken != widget.queryToken ||
        oldWidget.initialQuery != widget.initialQuery) {
      // 同一个会话里又从搜索结果点了一次：重新灌词、重新进搜索态。
      _applyInitialQuery(widget.initialQuery);
    }
  }

  @override
  void dispose() {
    WispFind.unregister(this);
    // 离开就取消"正在看"，之后到达的消息重新计未读。
    _state?.leaveChat();
    _input.dispose();
    _search.dispose();
    _inputFocus.dispose();
    _searchFocus.dispose();
    _pageFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  WispDevice? _device(AppState state) {
    final Conversation? conversation = state.conversationOf(widget.peerKey);
    if (conversation == null) return null;
    return state.deviceForConversation(conversation);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _scrollToBottom() {
    if (!_scroll.hasClients) return;
    // 列表是 reverse 的，offset 0 就是最底部。
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Future<void> _send() async {
    final AppState? state = _state;
    if (state == null || _sending) return;
    final String text = committedText(_input.value);
    if (text.trim().isEmpty) return;
    final WispDevice? device = _device(state);
    if (device == null) {
      _toast('对方不在线，消息发不出去');
      return;
    }
    setState(() => _sending = true);
    _input.clear();
    // 发出去了，草稿就该消失；否则列表会一直挂着「[草稿]」。
    state.setMessageDraft(widget.peerKey, '');
    final String? error = await state.sendText(device, text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (error != null) _toast(error);
_settleAfterSend();
  }

  /// 一键发送剪贴板。
  ///
  /// 长文本（超过 2000 字）先给一眼预览再发：剪贴板里躺着一整份日志时，
  /// 直接甩过去对方会很难受，而用户自己也未必知道复制的是什么。
  Future<void> _sendClipboard() async {
    final AppState? state = _state;
    if (state == null || _sending) return;
    final WispDevice? device = _device(state);
    if (device == null) {
      _toast('对方不在线，消息发不出去');
      return;
    }
    final String? text = await state.clipboardText();
    if (!mounted) return;
    if (text == null) {
      _toast('剪贴板里没有文字');
      return;
    }
    if (text.length > 2000) {
      final bool confirmed = await _confirmLongText(text) ?? false;
      if (!mounted || !confirmed) return;
    }
    setState(() => _sending = true);
    final String? error = await state.sendClipboard(device);
    if (!mounted) return;
    setState(() => _sending = false);
    if (error != null) {
      _toast(error);
    } else {
      _toast('已发送剪贴板内容（${text.length} 字）');
    }
_settleAfterSend();
  }

  /// composer 附件发送（设计稿 03 的「+」）：文件选择器挑文件，
  /// 走标准文件通道直发给当前会话对端，不动待发清单。
  /// 传输完成后统一账本会把文件追加成本会话的附件消息。
  Future<void> _attachAndSend() async {
    final AppState? state = _state;
    if (state == null || _sending) return;
    final WispDevice? device = _device(state);
    if (device == null) {
      _toast('对方不在线，文件发不出去');
      return;
    }
    final List<TransferFile> picked = await Pickers.pickFiles();
    if (picked.isEmpty || !mounted) return;
    setState(() => _sending = true);
    final String? error = await state.sendTo(device, files: picked);
    if (!mounted) return;
    setState(() => _sending = false);
    if (error != null) {
      _toast(error);
    } else {
      _toast('已发送 ${picked.length} 个文件');
    }
_settleAfterSend();
  }

  Future<bool?> _confirmLongText(String text) {
    return showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: WispColors.surface(dialogContext),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: const Text('发送剪贴板内容？'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('剪贴板里有 ${text.length} 个字符，确认要发出去吗？',
                style: Theme.of(dialogContext).textTheme.bodyMedium),
            const SizedBox(height: 12),
            Container(
              width: double.maxFinite,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: WispColors.surfaceAlt(dialogContext),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                text.length <= 240 ? text : '${text.substring(0, 240)}…',
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('发送'),
          ),
        ],
      ),
    );
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    _toast('已复制');
  }

  Future<void> _resend(AppState state, ChatMessage message) async {
    final WispDevice? device = _device(state);
    if (device == null) {
      _toast('对方不在线，消息发不出去');
      return;
    }
    final String? error = await state.resendMessage(device, message);
    if (!mounted) return;
    if (error != null) _toast(error);
  }

  void _confirmDelete(AppState state) {
    final Conversation? conversation = state.conversationOf(widget.peerKey);
    if (conversation == null) return;
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: WispColors.surface(dialogContext),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: const Text('删除这段对话'),
        content: Text('会删掉和 ${conversation.peerAlias} 的全部聊天记录，不影响任何文件。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              state.deleteConversation(widget.peerKey);
              // 嵌在分栏主场里时没有可 pop 的会话路由：直接清空选中态。
              // 以前无条件 maybePop 会一路弹到根路由（黑屏的老坑）。
              if (widget.embedded) {
                widget.onClose?.call();
              } else {
                Navigator.of(context).maybePop();
              }
            },
            child: Text(
              '删除',
              style: TextStyle(color: WispColors.dangerOf(context)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final Conversation? conversation = state.conversationOf(widget.peerKey);
    final WispDevice? device = _device(state);
    final TransferSession? live = state.liveSessionFor(widget.peerKey);

    // 停在底部时"看见的"就是全部；一旦离底，这个数不再跟着涨，
    // 差出来的就是要提示的新条数。
    final int messageCount = conversation?.messages.length ?? 0;
    final int unseen =
        messageCount > _seenCount ? messageCount - _seenCount : 0;
    if (_atBottom) _seenCount = messageCount;

    final Widget body = Column(
      children: <Widget>[
        _header(context, state, conversation, device),
        // 收发同一条进度：接收方以前在应用里完全看不到进度，只有桌面通知卡。
        if (live != null)
          TransferBanner(
            session: live,
            onCancel: live.direction == TransferDirection.outgoing
                ? () => unawaited(state.cancelSession(live))
                : null,
            onTap: live.direction == TransferDirection.outgoing
                ? () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (BuildContext _) =>
                            TransferPage(session: live),
                      ),
                    )
                : null,
          ),
        Expanded(
          child: Stack(
            children: <Widget>[
              _messageList(context, state, conversation, device),
              // 只在自己滚上去、且真的来了新消息时出现。
              // 搜索态不叠：那时列表是被筛过的，条数对不上，提示会撒谎。
              if (!_searching && !_atBottom && unseen > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 12,
                  child: Center(
                    child: _UnseenPill(
                      count: unseen,
                      onTap: () {
                        setState(() {
                          _atBottom = true;
                          _seenCount = messageCount;
                        });
                        _scrollToBottom();
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
        _composer(context, state, device),
      ],
    );
    // 嵌进壳里时外面不再有 Scaffold，补一层 Material，否则输入框拿不到墨水层。
    // 画布用对照稿的 #FAFAFA：气泡比画布更暗（#F4F4F7），层次是「亮底暗块」。
    final Color chatBg = WispColors.chatCanvas(context);
    // 只接按键、不占 Tab：占一格的话 Tab 会在整页前面多停一下。
    // 但 Esc 第一步要把焦点从输入框接到这层——直接 unfocus 会把焦点
    // 退给外层 scope，那层在它上面，第二下 Esc 就再也轮不到这里了。
    final Widget keyed = Focus(
      focusNode: _pageFocus,
      canRequestFocus: true,
      skipTraversal: true,
      onKeyEvent: _onPageKey,
      child: body,
    );
    if (widget.embedded) {
      return Material(color: chatBg, child: keyed);
    }
    return Scaffold(backgroundColor: chatBg, body: keyed);
  }

  /// 头部照对照稿：52 高、白底、只压一条 1px 底线，不投影。
  /// 三条顶边（轨道品牌位 / 会话栏头 / 聊天头）同高，窗口上沿才是一条直线。
  ///
  /// 搜索时整行换成搜索框——不叠在标题上，避免窄窗口里标题被挤成两个字。
  Widget _header(
    BuildContext context,
    AppState state,
    Conversation? conversation,
    WispDevice? device,
  ) {
    return Container(
      key: const ValueKey<String>('chat-head'),
      decoration: BoxDecoration(
        color: WispColors.surface(context),
        border: Border(bottom: BorderSide(color: WispColors.line(context))),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: isWideLayout(context)
              ? AntMetrics.chatHead
              : AntMetrics.mobileHead,
          // 稿：头内 `Frame 889` 700×42 在 +12/+9，右侧两枚 42 方块到边 9。
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              isWideLayout(context) ? 12 : 6,
              0,
              isWideLayout(context) ? 9 : 8,
              0,
            ),
            child: _searching
                ? _searchBar(context, conversation)
                : _titleRow(context, state, conversation, device),
          ),
        ),
      ),
    );
  }

  Widget _titleRow(
    BuildContext context,
    AppState state,
    Conversation? conversation,
    WispDevice? device,
  ) {
    final Contact? contact = state.contactOf(widget.peerKey);
    final String fingerprint = contact?.id ?? device?.fingerprint ?? '';
    final bool trusted = fingerprint.trim().isNotEmpty &&
        state.settings.trustedFingerprints.contains(fingerprint);
    // 稿里的状态行只有一个词（`Online` 14/#27AE60），没有附加字段；
    // IP 这类排障信息移进名字的 tooltip，不占状态行。
    final String status = device == null ? '离线' : '在线';

    return Row(
      children: <Widget>[
        if (widget.showBack || !widget.embedded)
          IconButton(
            tooltip: '返回会话列表',
            onPressed: () {
              if (widget.onClose != null) {
                widget.onClose!.call();
              } else {
                Navigator.of(context).maybePop();
              }
            },
            icon: const Icon(WispIcons.arrowLeft, size: 18),
            color: WispColors.secondaryText(context),
            constraints: const BoxConstraints.tightFor(
              width: AntMetrics.smallControl,
              height: AntMetrics.smallControl,
            ),
            padding: EdgeInsets.zero,
          ),
        // 稿：头内头像 42×42（`Group 1`），名字 16 Medium 在其右 12、上 3。
        DeviceAvatar(
          kind: device?.kind ?? contact?.kind ?? DeviceKind.unknown,
          name: device?.alias ?? contact?.alias,
          size: isWideLayout(context)
              ? AntMetrics.chatAvatar
              : AntMetrics.mobileAvatar,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Flexible(
                    child: Tooltip(
                      message: device == null ? '' : '${device.alias} · ${device.ip}',
                      waitDuration: const Duration(milliseconds: 600),
                      child: Text(
                        conversation?.peerAlias ?? '未知设备',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          height: 16 / 16,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0,
                          color: WispColors.text(context),
                        ),
                      ),
                    ),
                  ),
                  if (trusted) ...<Widget>[
                    const SizedBox(width: 8),
                    const _TrustPill(),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  height: 16 / 14,
                  fontWeight: FontWeight.w400,
                  color: device == null
                      ? WispColors.tertiaryText(context)
                      : WispColors.accent(context),
                ),
              ),
            ],
          ),
        ),
        _HeaderAction(
          icon: WispIcons.magnifyingGlass,
          tooltip: '搜索这段对话',
          onTap: _startSearch,
        ),
        _HeaderAction(
          icon: WispIcons.users,
          tooltip: '联系人资料',
          onTap: () => _showInspector(state),
        ),
        _moreMenu(context, state, device),
      ],
    );
  }

  /// 「⋯」：危险动作收进菜单，不再在头部占一个孤立图标。
  Widget _moreMenu(BuildContext context, AppState state, WispDevice? device) {
    return PopupMenuButton<String>(
      tooltip: '更多',
      position: PopupMenuPosition.under,
      padding: EdgeInsets.zero,
      color: WispColors.surface(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      itemBuilder: (BuildContext menuContext) => <PopupMenuEntry<String>>[
        if (device != null)
          const PopupMenuItem<String>(
            value: 'device',
            child: Text('设备详情'),
          ),
        const PopupMenuItem<String>(
          value: 'delete',
          child: Text('删除这段对话'),
        ),
        if (widget.embedded)
          const PopupMenuItem<String>(
            value: 'close',
            child: Text('关闭会话'),
          ),
      ],
      onSelected: (String value) {
        if (value == 'device' && device != null) {
          showDeviceSheet(context, state, device);
        } else if (value == 'delete') {
          _confirmDelete(state);
        } else if (value == 'close') {
          widget.onClose?.call();
        }
      },
      child: const _HeaderActionBox(icon: WispIcons.dotsThree),
    );
  }

  void _startSearch() {
    final double? keep = _scroll.hasClients ? _scroll.offset : null;
    setState(() {
      // 已经搜着的时候再按一次 Ctrl/Cmd+F 就是「换个词重搜」，
      // 原位置要留住，不然退出搜索会退回上一次搜索前的位置。
      if (!_searching) _readOffset = keep;
      _searching = true;
      _search.clear();
      _hitCursor = -1;
    });
    // 搜索框这一帧才建出来，焦点得等下一帧再要。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  /// 退出搜索：清词、放开命中的 key、把列表还给原来的阅读位置、
  /// 焦点送回输入框。三个入口（「取消」、Esc、发送后自动退）共用这一条。
  ///
  /// [toBottom] 给「发完消息」用：这时不该回原位，而是回到最新那条——
  /// 刚发出去的话在筛过的视图里根本不在，用户会以为没发出去。
  void _stopSearch({bool toBottom = false}) {
    final double? back = toBottom ? null : _readOffset;
    _readOffset = null;
    setState(() {
      _searching = false;
      _search.clear();
      _hitCursor = -1;
      // 退出搜索就把 key 收掉：key 表跟着一次搜索的生命周期走，
      // 否则每搜一轮都会多攒一批再也不会用的 GlobalKey。
      _hitKeys.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // 换回完整消息流之后位置才有意义：等这一帧铺完再跳，
      // 超过当前可滚范围就贴到边界（消息被删过、或原来就在很靠上）。
      if (back != null && _scroll.hasClients) {
        _scroll.jumpTo(back.clamp(0.0, _scroll.position.maxScrollExtent));
      }
      if (toBottom) _scrollToBottom();
      _inputFocus.requestFocus();
    });
  }

  /// 发完一条之后的收尾：搜索态里发消息就退出搜索并回到底部，
  /// 平时照旧滚到最新。
  void _settleAfterSend() {
    if (_searching) {
      _stopSearch(toBottom: true);
      return;
    }
    _scrollToBottom();
  }

  /// 整页的键盘出口：`Ctrl/Cmd+F` 搜索、Esc 两级退出。
  ///
  /// Esc 的分级和会话列表那边对齐——先松手（输入框失焦），再按一次才
  /// 退出会话。草稿本来就按会话存着，退出去不会丢字。
  KeyEventResult _onPageKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final LogicalKeyboardKey key = event.logicalKey;
    final bool mod = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (mod && key == LogicalKeyboardKey.keyF) {
      // 交给 [WispFind] 统一派发：应用根部那条路也会收到同一次按键，
      // 靠 timeStamp 去重，这里直接调 _startSearch 会让它被叫两遍。
      WispFind.send(event);
      return KeyEventResult.handled;
    }
    if (key != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    if (_searching) {
      _stopSearch();
      return KeyEventResult.handled;
    }
    if (_inputFocus.hasFocus) {
      _pageFocus.requestFocus();
      return KeyEventResult.handled;
    }
    widget.onEscape?.call();
    return KeyEventResult.handled;
  }

  Widget _searchBar(BuildContext context, Conversation? conversation) {
    final List<ChatMessage> all = conversation?.messages ?? <ChatMessage>[];
    final String query = _search.text.trim();
    final List<ChatMessage> allHits = _filter(all);
    final List<ChatMessage> hitList = _renderHits(allHits);
    final int hits = allHits.length;
    // 少于两条命中就没有「上一条 / 下一条」可言，箭头不占位置。
    final bool steppable = hitList.length > 1;

    // 会话内搜索框原先没有任何聚焦反馈：字在闪、框没变，用户分不清
    // 字是打进这里还是下面那个输入框。补一层底，口径和另外两个输入框一致
    // （比自己的底更显眼）；不聚焦时整条透明，顶栏不会凭空多一个色块。
    return Container(
      key: const ValueKey<String>('chat-search-bar'),
      decoration: BoxDecoration(
        // 头栏底是 surface，在它上面压一档正好是 sunken，也就是聊天输入框
        // 聚焦时的同一个色——两个"正在输入的框"看起来一样。
        color: _searchFocus.hasFocus
            ? WispColors.sunken(context)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AntMetrics.radius),
      ),
      child: Row(
        children: <Widget>[
          const SizedBox(width: 8),
          Icon(
            WispIcons.magnifyingGlass,
            size: 18,
          color: WispColors.secondaryText(context),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: _search,
            focusNode: _searchFocus,
            // 带着搜索词进来时不抢焦点：这时用户是「来看结果的」，
            // 一进来就弹键盘/把光标塞进搜索框，反而挡住了结果。
            autofocus: _search.text.isEmpty,
            // 换词就重新开始数：停留在旧位置会让「第 3 / 5 条」指的是另一件事。
            onChanged: (String _) => setState(() => _hitCursor = -1),
            // 回车 = 往上翻一条（更早的命中），连按就是逐条往前找。
            onSubmitted: (String _) {
              if (steppable) _stepHit(hitList, -1);
            },
            style: Theme.of(context).textTheme.bodyMedium,
            decoration: wispBorderlessInput(InputDecoration(
              isDense: true,
              // 主题里 filled=true、fillColor=surface，会把输入区这块刷成
              // 头栏同色——正好盖掉上面那层聚焦底色，用户聚焦了也看不见变化。
              // 底色归外层 Container 管，这里必须关掉。
              filled: false,
              border: InputBorder.none,
              hintText: '搜索这段对话',
              hintStyle: Theme.of(context).textTheme.bodySmall,
            )),
          ),
        ),
        if (query.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(right: steppable ? 2 : 4),
            child: Text(
              // 没跳过时是「命中几条」；跳了之后变成位置「第 2 / 5 条」——
              // 这时它才是序号，写法也就不再歧义。命中太多被截断时，
              // 序号的分母是"屏幕上这批"，总数仍由左侧文案说真话。
              _hitCursor < 0
                  ? (hits == all.length ? '全部命中' : '命中 $hits 条')
                  : '第 ${_hitCursor + 1} / ${hitList.length} 条',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (query.isNotEmpty && steppable) ...<Widget>[
          _hitStepButton(
            context,
            icon: WispIcons.caretUp,
            tooltip: '上一条命中',
            onTap: () => _stepHit(hitList, -1),
          ),
          _hitStepButton(
            context,
            icon: WispIcons.caretDown,
            tooltip: '下一条命中',
            onTap: () => _stepHit(hitList, 1),
          ),
        ],
        TextButton(
          onPressed: _stopSearch,
          child: const Text('取消', style: TextStyle(fontSize: 12)),
        ),
        ],
      ),
    );
  }

  Widget _hitStepButton(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: Icon(icon, size: 16),
      color: WispColors.secondaryText(context),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 24, height: 24),
    );
  }

  /// 会话内搜索：正文和附件名都算命中；没在搜索或查询为空时原样返回。
  ///
  /// 查询词取已上屏的部分：拼音还在拼时整串是中间态，拿去筛会让命中的条数
  /// 随着每个字母乱跳，用户还没选字就已经看到「命中 0 条」了。
  List<ChatMessage> _filter(List<ChatMessage> messages) {
    final String query = committedText(_search.value).trim().toLowerCase();
    if (!_searching || query.isEmpty) return messages;
    return messages.where((ChatMessage message) {
      if (message.text.toLowerCase().contains(query)) return true;
      for (final ChatAttachment attachment in message.attachments) {
        if (attachment.name.toLowerCase().contains(query)) return true;
      }
      return false;
    }).toList();
  }

  /// 搜索态一次全建的上限。
  ///
  /// 搜索态为了让 `ensureVisible` 能跳到屏外那条命中，改成了真全建
  /// （见 [_messageList]）。实测（debug JIT、1440×900、双行气泡）每条命中
  /// 约 0.8ms：600 条一次性重建 472ms，敲一个字就卡半秒。200 条是 35ms
  /// 量级，仍是"跟手"的范围，而真实会话里搜出 200 条以上命中极罕见。
  static const int _hitRenderCap = 200;

  /// 命中太多时只留最近的一批：越老的命中越不可能是在找的东西，
  /// 而且用户从最新那条往上翻，正好覆盖最常走的方向。
  List<ChatMessage> _renderHits(List<ChatMessage> hits) {
    if (hits.length <= _hitRenderCap) return hits;
    return hits.sublist(hits.length - _hitRenderCap);
  }

  /// 资料：全应用唯一入口。≥1200 由会话页常驻，这里在窄窗口用右侧
  /// 浮层（900–1199 宽 320）或右侧抽屉（<900 宽 min(340, 92vw)）呈现
  /// 同一份 [ContactInspector]，不再是底部弹层。
  Future<void> _showInspector(AppState state) {
    final double viewport = MediaQuery.sizeOf(context).width;
    final bool drawer = viewport < WispMetrics.breakpointTwoColumn;
    final double width = drawer ? math.min(340, viewport * 0.92) : 320;
    final Conversation fallback =
        Conversation(peerKey: widget.peerKey, peerAlias: '', peerIp: '');
    final WispDevice? device = state.deviceForConversation(
      state.conversationOf(widget.peerKey) ?? fallback,
    );
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭联系人资料',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (BuildContext dialogContext, _, __) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: WispColors.surface(dialogContext),
          elevation: 20,
          shadowColor: Colors.black.withValues(alpha: 0.22),
          child: SizedBox(
            width: width,
            height: double.infinity,
            child: SafeArea(
              left: false,
              child: CallbackShortcuts(
                bindings: <ShortcutActivator, VoidCallback>{
                  const SingleActivator(LogicalKeyboardKey.escape): () =>
                      Navigator.of(dialogContext).pop(),
                },
                child: Focus(
                  autofocus: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SizedBox(
                        height: WispMetrics.head,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 16, right: 6),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  '联系人资料',
                                  style: Theme.of(dialogContext)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                              IconButton(
                                tooltip: '关闭资料',
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                icon: const Icon(WispIcons.close, size: 18),
                                constraints: const BoxConstraints.tightFor(
                                  width: 44,
                                  height: 44,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Divider(height: 1, color: WispColors.line(dialogContext)),
                      Expanded(
                        child: ContactInspector(
                          peerKey: widget.peerKey,
                          // 离线只读历史，不给发送入口。
                          onSendFiles: device == null
                              ? null
                              : () async {
                                  Navigator.of(dialogContext).pop();
                                  await startSendFlow(context, state, device);
                                },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (
        BuildContext _,
        Animation<double> animation,
        Animation<double> secondaryAnimation,
        Widget child,
      ) {
        final Animation<double> curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
  }

  Widget _messageList(
    BuildContext context,
    AppState state,
    Conversation? conversation,
    WispDevice? device,
  ) {
    final List<ChatMessage> all = conversation?.messages ?? <ChatMessage>[];
    final List<ChatMessage> allHits = _filter(all);
    final List<ChatMessage> messages = _renderHits(allHits);
    if (messages.isEmpty && all.isNotEmpty) {
      return EmptyState(
        compact: true,
        icon: WispIcons.magnifyingGlassMinus,
        title: '没有找到「${_search.text.trim()}」',
        subtitle: '换个词试试，消息正文和文件名都能搜。',
      );
    }
    if (messages.isEmpty) {
      return EmptyState(
        icon: WispIcons.chat,
        tone: EmptyTone.brand,
        title: '对话还没开始',
        subtitle: '${conversation?.peerAlias ?? '这台设备'} 就在附近。'
            '发一条消息或一个文件，这段对话会留在这里。',
        action: FilledButton.icon(
          onPressed: device == null ? null : _sendClipboard,
          icon: const Icon(WispIcons.clipboardText, size: 16),
          label: const Text('发送剪贴板'),
        ),
        secondary: TextButton.icon(
          onPressed: device == null ? null : _attachAndSend,
          icon: const Icon(WispIcons.paperclip, size: 16),
          label: const Text('发文件'),
        ),
      );
    }

    final List<Object> items = _buildItems(messages);
    // 搜索态换成「一次全铺开」的滚动视图：命中条目就那么几条，全部真正
    // 建成 element 之后，GlobalKey 才有 context，ensureVisible 才能精确
    // 落到「第几条命中」。ListView(children:) 不够——它只是提前造好
    // widget，element 照样按视口懒建，屏幕外那条依旧没有 context。
    final bool searching = _searching && _search.text.trim().isNotEmpty;
    final Widget list;
    if (searching) {
      final List<Widget> children = <Widget>[];
      // 命中被截断时，在最老那一端（列表顶部）说清楚少的是哪一段，
      // 免得用户以为往上翻到底就是全部。
      if (allHits.length > messages.length) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Center(
              child: Text(
                '只显示最近 ${messages.length} 条命中（共 ${allHits.length} 条）',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        );
      }
      for (int i = items.length - 1; i >= 0; i--) {
        children.add(_item(context, state, items, i, device, conversation));
      }
      list = LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) =>
            SingleChildScrollView(
          controller: _scroll,
          reverse: true,
          physics: const BouncingScrollPhysics(),
          padding: _listPadding,
          // 内容不满一屏时贴底：聊天的"重力"在底部，命中少的时候
          // 气泡悬在顶上会像是加载失败留下的空位。
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(
                0,
                constraints.maxHeight - _listPadding.vertical,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      );
    } else {
      list = ListView.builder(
        controller: _scroll,
        reverse: true,
        physics: const BouncingScrollPhysics(),
        padding: _listPadding,
        itemCount: items.length,
        itemBuilder: (BuildContext context, int index) =>
            _item(context, state, items, index, device, conversation),
      );
    }
    // 滚动位置决定「是否停在底部」：reverse 列表里 pixels≈0 就是最新那条。
    // 用 ListView 自己的通知，比包一层 ScrollController 监听少一处生命周期。
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification notification) {
        final bool atBottom = notification.metrics.pixels <= 8;
        if (atBottom != _atBottom) {
          setState(() => _atBottom = atBottom);
        }
        if (atBottom) _seenCount = messages.length;
        return false;
      },
      child: list,
    );
  }

  /// 稿：`Frame 886` 从 x=412 起（画布 391 + 21），出站气泡右缘 1094 = 右边距 18。
  static const EdgeInsets _listPadding = EdgeInsets.fromLTRB(21, 16, 18, 16);

  /// 列表里的第 [index] 项（[index] 从底部数，reverse 列表的约定）。
  ///
  /// 懒列表与非懒列表共用这一个入口，避免两条渲染路径悄悄分叉。
  Widget _item(
    BuildContext context,
    AppState state,
    List<Object> items,
    int index,
    WispDevice? device,
    Conversation? conversation,
  ) {
    final Object item = items[items.length - 1 - index];
    if (item is String) return _dayLabel(context, item);
    final ChatMessage message = item as ChatMessage;
    // 气泡间距：同向连续 4（稿 `Frame 888` gap=4），换人/换向 12，日期后 16。
    final Object? above = items.length - 2 - index >= 0
        ? items[items.length - 2 - index]
        : null;
    final double gap = above is String
        ? 16
        : (above is ChatMessage && above.isOutgoing == message.isOutgoing
            ? 4
            : 12);
    final Widget bubble =
        _bubble(context, state, message, device, conversation, gap: gap);
    // 新消息浮上来：只在这一条首次构建时跑，滚动复用不重放。
    final Widget risen = WispRise(
      key: ValueKey<String>('rise-${message.id}'),
      child: bubble,
    );
    // 搜索态给每条命中挂一个稳定 key，供「上一条 / 下一条」精确滚动。
    if (_searching && _search.text.trim().isNotEmpty) {
      return KeyedSubtree(
        key: _hitKeys.putIfAbsent(message.id, () => GlobalKey()),
        child: risen,
      );
    }
    return risen;
  }

  /// 摊平成「日期标题 + 气泡」的混合列表（时间正序）。
  List<Object> _buildItems(List<ChatMessage> messages) {
    final List<Object> items = <Object>[];
    String? currentDay;
    for (final ChatMessage message in messages) {
      final String day = Format.dayLabel(message.time);
      if (day != currentDay) {
        currentDay = day;
        items.add(day);
      }
      items.add(message);
    }
    return items;
  }

  /// 日期分隔：一条线 + 居中的日期 + 一条线（对照稿 301+24+301 的三段式）。
  ///
  /// 上一版是一枚白底圆角「贴纸」，压在灰画布上像一颗按钮；现在是三条横排，
  /// 只占一行高度，也不再有可点的错觉。
  Widget _dayLabel(BuildContext context, String label) {
    final Color lineColor = WispColors.line(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: <Widget>[
          Expanded(child: Container(height: 1, color: lineColor)),
          Padding(
            // 稿 `Date divider` gap=24：线 301 + 24 + Today 32 + 24 + 线 301。
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                height: 14 / 12,
                fontWeight: FontWeight.w500,
                color: WispColors.tertiaryText(context),
              ),
            ),
          ),
          Expanded(child: Container(height: 1, color: lineColor)),
        ],
      ),
    );
  }

  Widget _bubble(
    BuildContext context,
    AppState state,
    ChatMessage message,
    WispDevice? peer,
    Conversation? conversation, {
    double gap = 4,
  }) {
    final bool outgoing = message.isOutgoing;
    // 稿：气泡最宽 397（最长那条），这里给 420 的上限，长句在 420 处折行。
    final double room = MediaQuery.sizeOf(context).width * 0.78;
    final double maxWidth = room > 420 ? 420 : room;
    final bool hasText = message.text.trim().isNotEmpty;
    final bool expanded = _expandedBundles.contains(message.id);
    // 稿里**收发同色**：两侧气泡都是 #F4F4F7，方向只靠左右、头像和时间行区分。
    // 上一版自己一侧是主色实底，那是「我=品牌色」的旧语言，稿子里没有。
    final Color bubbleColor = WispColors.bubbleIn(context);
    final Color textColor = WispColors.text(context);

    // 左右方向 + 头像 + 时间行：只看颜色在深色主题/色弱下不够。
    // 稿里**只有入站带头像**（`Frame 886` 头像 24 + gap 9），出站气泡直接贴右、
    // 右边距 18；出站自己一侧不摆头像，靠右对齐与时间行的绿勾区分。
    final Widget avatar = Padding(
      padding: EdgeInsets.zero,
      child: DeviceAvatar(
        kind: outgoing ? DeviceKind.mobile : (peer?.kind ?? DeviceKind.unknown),
        name: peer?.alias,
        size: 24,
      ),
    );

    // 时间行：稿 `15:42` 12px Light、45% 黑，压正文下 4；出站前面带一枚 12 的绿勾。
    final Color metaColor = WispColors.tertiaryText(context);
    final Widget meta = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (outgoing) ...<Widget>[
          if (message.failed)
            GestureDetector(
              onTap: () => _resend(state, message),
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  '发送失败，点这里重试',
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    color: WispColors.dangerOf(context),
                  ),
                ),
              ),
            )
          else if (message.status == MessageStatus.sending)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                '发送中…',
                style: TextStyle(
                  fontSize: 12,
                  height: 16 / 12,
                  color: metaColor,
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(
                WispIcons.check,
                size: 12,
                color: WispColors.accent(context),
              ),
            ),
        ],
        Text(
          Format.clock(message.time),
          style: TextStyle(
            fontSize: 12,
            height: 16 / 12,
            fontWeight: FontWeight.w300,
            color: metaColor,
          ),
        ),
        // 入站失败以前什么都不显示：一条没传下来的文件看起来和正常收到的一模一样。
        if (!outgoing && message.failed)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text(
              '没有收下来',
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                color: WispColors.dangerOf(context),
              ),
            ),
          ),
      ],
    );

    return Padding(
      // 稿 `Frame 888` 的气泡间距是 4；换人时由调用方给更大的空隙。
      padding: EdgeInsets.only(bottom: gap),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment:
            outgoing ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: <Widget>[
          if (!outgoing) avatar,
          if (!outgoing) const SizedBox(width: 9),
          Flexible(
            child: Column(
              crossAxisAlignment:
                  outgoing ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: <Widget>[
                if (hasText)
                  GestureDetector(
                    onLongPress: () => _showMessageActions(state, message),
                    onSecondaryTapDown: (TapDownDetails d) =>
                        _showMessageActions(state, message,
                            position: d.globalPosition),
                    child: Container(
                      constraints: BoxConstraints(maxWidth: maxWidth),
                      // 稿：r16、无描边无投影；内距 左18 上12 右18，有时间的下 6。
                      padding: EdgeInsets.fromLTRB(18, 12, 18, hasText ? 6 : 12),
                      decoration: BoxDecoration(
                        color: bubbleColor,
                        borderRadius:
                            BorderRadius.circular(AntMetrics.bubbleRadius),
                      ),
                      child: Column(
                        crossAxisAlignment: outgoing
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: <Widget>[
                          _bubbleText(
                            message.text,
                            TextStyle(
                              fontSize: 14,
                              height: 17 / 14,
                              color: textColor,
                            ),
                            align:
                                outgoing ? TextAlign.right : TextAlign.left,
                          ),
                          const SizedBox(height: 4),
                          meta,
                        ],
                      ),
                    ),
                  ),
                if (message.hasAttachments) ...<Widget>[
                  if (hasText) const SizedBox(height: 6),
                  // 附件区必须与气泡一样有长按入口：纯附件消息（正文为空）
                  // 根本没有气泡，触屏上又只有长按这一条路，缺了它这一整类
                  // 消息在手机上就只剩「点附件」，复制文件名 / 打开所在文件夹
                  // / 删除这条消息全部不可达（2.6.5 前的实际状态）。
                  GestureDetector(
                    onLongPress: () => _showMessageActions(state, message),
                    onSecondaryTapDown: (TapDownDetails d) =>
                        _showMessageActions(state, message,
                            position: d.globalPosition),
                    child: AttachmentBundle(
                      attachments: message.attachments,
                      expanded: expanded,
                      outgoing: outgoing,
                      onToggle: () => setState(() {
                        // 只由点击改变：新消息 / 滚动 / rebuild 都不动这个 Set。
                        if (expanded) {
                          _expandedBundles.remove(message.id);
                        } else {
                          _expandedBundles.add(message.id);
                        }
                      }),
                    ),
                  ),
                ],
                // 纯附件消息没有气泡可装时间，时间仍挂在卡片下方。
                if (!hasText) ...<Widget>[
                  const SizedBox(height: 3),
                  meta,
                ],
                // 失败到底为什么失败：不写出来，用户只能猜，或者来问。
                if (message.failed &&
                    (message.error ?? '').trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    message.error!.trim(),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontSize: 12,
                          height: 1.35,
                          color: WispColors.dangerOf(context),
                        ),
                  ),
                ],
              ],
            ),
          ),
          if (outgoing) const SizedBox(width: 18),
        ],
      ),
    );
  }

  /// 气泡正文。搜索态下把命中的每一段就地标出来：中性标记底 + 加粗，
  /// 字色字号行高都不动——标记的是"这里"，不是"更重要的内容"。
  ///
  /// 只在搜索态生效：平时把每条消息都切成富文本，等于给整屏加成本，
  /// 而且命中词本来就只该在"正在找它"的时候亮着。
  Widget _bubbleText(String text, TextStyle style, {TextAlign? align}) {
    final String query = _searching ? _search.text.trim() : '';
    if (query.isEmpty || text.isEmpty) {
      return Text(text, textAlign: align, style: style);
    }
    final String haystack = text.toLowerCase();
    final String needle = query.toLowerCase();
    final Color mark = WispColors.marker(context);
    final List<TextSpan> spans = <TextSpan>[];
    int from = 0;
    while (true) {
      final int at = haystack.indexOf(needle, from);
      if (at < 0) break;
      if (at > from) spans.add(TextSpan(text: text.substring(from, at)));
      spans.add(TextSpan(
        text: text.substring(at, at + needle.length),
        style: TextStyle(
          backgroundColor: mark,
          fontWeight: FontWeight.w600,
        ),
      ));
      from = at + needle.length;
    }
    // 只命中了附件名（正文里没有这个词）：原样显示，不要给空 span 列表。
    if (spans.isEmpty) return Text(text, textAlign: align, style: style);
    if (from < text.length) spans.add(TextSpan(text: text.substring(from)));
    return Text.rich(
      TextSpan(children: spans),
      textAlign: align,
      style: style,
    );
  }

  /// 按消息内容生成可用动作：文字可复制；附件可打开、定位到文件、复制文件名；
  /// 失败消息可重发；任何消息都能删自己这一条。
  List<_MsgAction> _messageActions(AppState state, ChatMessage message) {
    final List<_MsgAction> actions = <_MsgAction>[];

    if (message.text.trim().isNotEmpty) {
      actions.add(_MsgAction(
        icon: const Icon(WispIcons.copy),
        label: '复制文字',
        onTap: () => unawaited(_copy(message.text)),
      ));
    }

    final List<ChatAttachment> attachments = message.attachments;
    if (attachments.length == 1) {
      final ChatAttachment a = attachments.first;
      final bool exists = a.hasPath && File(a.path).existsSync();
      actions.add(_MsgAction(
        icon: const Icon(WispIcons.copy),
        label: '复制文件名',
        subtitle: a.name,
        onTap: () => unawaited(_copy(a.name)),
      ));
      if (exists) {
        actions.add(_MsgAction(
          icon: const Icon(WispIcons.arrowSquareOut),
          label: '打开文件',
          subtitle: a.name,
          onTap: () async {
            final OpenFileResult r = await openLocalFile(a.path);
            if (!r.opened) _toast(r.message ?? '没能打开这个文件');
          },
        ));
        actions.add(_MsgAction(
          icon: const Icon(WispIcons.folderOpen),
          label: '打开所在文件夹',
          subtitle: a.name,
          onTap: () async {
            final OpenFileResult r = await revealInFolder(a.path);
            if (!r.opened) _toast(r.message ?? '没能打开文件所在文件夹');
          },
        ));
      }
    } else if (attachments.length > 1) {
      // 多附件不再按文件平铺三倍动作：一个入口进去逐条处理，
      // 否则 5 个附件就会把右键菜单撑成 16 行。
      actions.add(_MsgAction(
        icon: const Icon(WispIcons.paperclip),
        label: '附件操作',
        subtitle: '${attachments.length} 个文件',
        onTap: () => _showAttachmentActions(attachments),
      ));
    }

    if (message.failed) {
      actions.add(_MsgAction(
        icon: const WispT1Icon(T1Glyph.send, size: 22),
        label: '重新发送',
        onTap: () => unawaited(_resend(state, message)),
      ));
    }

    actions.add(_MsgAction(
      icon: const Icon(WispIcons.trash),
      label: '删除这条消息',
      subtitle: '只删本地这一条，不影响对方',
      danger: true,
      onTap: () {
        state.deleteMessage(widget.peerKey, message.id);
        _toast('已删除');
      },
    ));
    return actions;
  }

  /// 消息操作入口。桌面（有鼠标右键位置）就地弹出 MenuAnchor 风格的菜单；
  /// 手机/触屏没有右键，走原来的底部弹层。position 为空即触屏长按。
  void _showMessageActions(
    AppState state,
    ChatMessage message, {
    Offset? position,
  }) {
    final List<_MsgAction> actions = _messageActions(state, message);
    if (actions.isEmpty) return;

    final bool desktop = position != null &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.linux);
    if (desktop) {
      _showDesktopMenu(position, actions);
    } else {
      _showActionsSheet(actions);
    }
  }

  /// 桌面右键菜单：用 showMenu 在鼠标位置弹出，样式跟随系统主题。
  Future<void> _showDesktopMenu(
      Offset position, List<_MsgAction> actions) async {
    final ThemeData theme = Theme.of(context);
    final List<PopupMenuEntry<_MsgAction>> items =
        <PopupMenuEntry<_MsgAction>>[];
    for (final _MsgAction a in actions) {
      items.add(PopupMenuItem<_MsgAction>(
        value: a,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: a.icon,
          title: Text(
            a.label,
            style: a.danger ? TextStyle(color: theme.colorScheme.error) : null,
          ),
          subtitle: a.subtitle == null
              ? null
              : Text(
                  a.subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
        ),
      ));
    }
    final _MsgAction? picked = await showMenu<_MsgAction>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: items,
      color: WispColors.surface(context),
    );
    if (picked != null) picked.onTap();
  }

  /// 触屏长按弹层：与桌面右键共用动作列表。
  void _showActionsSheet(List<_MsgAction> actions) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: WispColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: WispColors.line(sheetContext),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 6),
            for (final _MsgAction a in actions)
              ListTile(
                leading: a.icon,
                title: Text(
                  a.label,
                  style: a.danger
                      ? TextStyle(
                          color: Theme.of(sheetContext).colorScheme.error)
                      : null,
                ),
                subtitle: a.subtitle == null
                    ? null
                    : Text(
                        a.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  a.onTap();
                },
              ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  /// 多附件消息的第二级：先选文件，再复制文件名 / 打开 / 定位。
  void _showAttachmentActions(List<ChatAttachment> attachments) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: WispColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (BuildContext sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                child: Text(
                  '附件（${attachments.length}）',
                  style: Theme.of(sheetContext)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: attachments.length,
                  itemBuilder: (BuildContext context, int i) {
                    final ChatAttachment a = attachments[i];
                    final bool exists = a.hasPath && File(a.path).existsSync();
                    return ListTile(
                      leading: const Icon(WispIcons.file),
                      title: Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        exists ? '本机可打开' : '文件已不在本机',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            tooltip: '复制文件名',
                            icon: const Icon(
                              WispIcons.copy,
                              size: 18,
                            ),
                            onPressed: () {
                              Navigator.of(sheetContext).pop();
                              unawaited(_copy(a.name));
                              _toast('已复制文件名');
                            },
                          ),
                          if (exists)
                            IconButton(
                              tooltip: '打开文件',
                              icon: const Icon(
                                WispIcons.arrowSquareOut,
                                size: 18,
                              ),
                              onPressed: () async {
                                Navigator.of(sheetContext).pop();
                                final OpenFileResult r =
                                    await openLocalFile(a.path);
                                if (!r.opened) {
                                  _toast(r.message ?? '没能打开这个文件');
                                }
                              },
                            ),
                          if (exists)
                            IconButton(
                              tooltip: '打开所在文件夹',
                              icon: const Icon(
                                WispIcons.folderOpen,
                                size: 18,
                              ),
                              onPressed: () async {
                                Navigator.of(sheetContext).pop();
                                final OpenFileResult r =
                                    await revealInFolder(a.path);
                                if (!r.opened) {
                                  _toast(r.message ?? '没能打开文件所在文件夹');
                                }
                              },
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _composer(BuildContext context, AppState state, WispDevice? device) {
    // 文字/剪贴板入口对所有 LocalSend 设备可用：不再有 messageCapable 门控。
    final bool online = device != null;
    final bool canSend = online && !_sending;

    return Container(
      key: const ValueKey<String>('composer'),
      // 稿 `Group 5`：白底 720×48，画布与它之间没有分割线（线只在聊天头下面）。
      color: WispColors.surface(context),
      child: SafeArea(
        top: false,
        child: Padding(
          // 内容 `Frame 890` 42 高，四周 3；右侧留 18 给 `Send message`。
          padding: const EdgeInsets.fromLTRB(3, 3, 18, 3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!online)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: <Widget>[
                      Icon(WispIcons.cloudSlash,
                          size: 16, color: WispColors.warningOf(context)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '对方不在附近，消息发不出去',
                          style: TextStyle(
                            fontSize: 12,
                            color: WispColors.secondaryText(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  // 稿：纸夹 42 方块（图标 13×15、45% 黑），距输入框 11。
                  // 文件与剪贴板两个入口收进这一枚，输入条上只留一个动作。
                  _ComposerMenu(
                    onFile: canSend ? _attachAndSend : null,
                    onClipboard: canSend ? _sendClipboard : null,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: CallbackShortcuts(
                      bindings: <ShortcutActivator, VoidCallback>{
                        // Enter 留给换行，Ctrl/Cmd + Enter 才发送：
                        // 粘贴进来的代码片段经常是多行的，Enter 直接发出去会很烦。
                        const SingleActivator(LogicalKeyboardKey.enter,
                            control: true): _send,
                        const SingleActivator(LogicalKeyboardKey.enter,
                            meta: true): _send,
                      },
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(minHeight: AntMetrics.inputHeight),
                        child: TextField(
                          controller: _input,
                          focusNode: _inputFocus,
                          enabled: online,
                          minLines: 1,
                          maxLines: 5,
                          onChanged: (String value) {
                            setState(() {});
                            // 每次按键都交给状态层，落盘由它防抖 500ms。
                            // 存的是"已上屏"的部分：拼音还没选字就关掉应用，
                            // 草稿里不该留下一串 `baobiao`。
                            _state?.setMessageDraft(
                              widget.peerKey,
                              committedText(_input.value),
                            );
                          },
                          style: TextStyle(
                            fontSize: 14,
                            height: 17 / 14,
                            color: WispColors.text(context),
                          ),
                          decoration: InputDecoration(
                            hintText: online ? '输入消息…' : '对方不在线',
                            hintStyle: TextStyle(
                              fontSize: 14,
                              height: 17 / 14,
                              color: WispColors.tertiaryText(context),
                            ),
                            isDense: true,
                            filled: true,
                            // 稿 `Rectangle 13`：#FAFAFA，比搜索框（#EEEEEE）浅一档。
                            fillColor: _inputFocus.hasFocus
                                ? WispColors.sunken(context)
                                : WispColors.inputField(context),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 9),
                            border: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(WispMetrics.radiusField),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(WispMetrics.radiusField),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(WispMetrics.radiusField),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  _sendText(context, canSend),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 稿：发送是**文字** `Send message`（14 Medium、#27AE60、90×17、右边距 18），
  /// 不是圆钮——一屏里已经有一个绿方块（导航选中项），再放一个会把重心拉散。
  Widget _sendText(BuildContext context, bool enabled) {
    return GestureDetector(
      key: const ValueKey<String>('send-button'),
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? _send : null,
      child: SizedBox(
        height: AntMetrics.inputHeight,
        // 「发送」两个字的宽度只有 28.5，触屏上小于 32 的命中区点着发飘；
        // 撑到 32 只是左右各松 2，字的位置不动（WA-25）。
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 32),
          child: Center(
            child: Tooltip(
              message: '发送',
              child: Text(
                '发送',
                style: TextStyle(
                  fontSize: 14,
                  height: 17 / 14,
                  fontWeight: FontWeight.w500,
                  color: enabled
                      ? WispColors.accent(context)
                      : WispColors.quaternaryText(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 输入条左侧的纸夹（稿 `Frame 22` 42×42，图标 13×15、45% 黑）。
/// 文件和剪贴板两个动作收在它的菜单里。
class _ComposerMenu extends StatefulWidget {
  const _ComposerMenu({required this.onFile, required this.onClipboard});

  final VoidCallback? onFile;
  final VoidCallback? onClipboard;

  @override
  State<_ComposerMenu> createState() => _ComposerMenuState();
}

class _ComposerMenuState extends State<_ComposerMenu> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onFile != null || widget.onClipboard != null;
    return SizedBox(
      width: AntMetrics.composerClip,
      height: AntMetrics.composerClip,
      child: PopupMenuButton<String>(
        tooltip: '发送文件或剪贴板',
        enabled: enabled,
        position: PopupMenuPosition.under,
        padding: EdgeInsets.zero,
        color: WispColors.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        itemBuilder: (BuildContext _) => <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: 'file',
            enabled: widget.onFile != null,
            child: const Text('发送文件'),
          ),
          PopupMenuItem<String>(
            value: 'clipboard',
            enabled: widget.onClipboard != null,
            child: const Text('发送剪贴板'),
          ),
        ],
        onSelected: (String value) {
          if (value == 'file') widget.onFile?.call();
          if (value == 'clipboard') widget.onClipboard?.call();
        },
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: Container(
            width: AntMetrics.composerClip,
            height: AntMetrics.composerClip,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hover
                  ? WispColors.hover(context)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AntMetrics.composerClip / 2),
            ),
            child: Icon(
              WispIcons.paperclip,
              size: 16,
              color: enabled
                  ? WispColors.tertiaryText(context)
                  : WispColors.quaternaryText(context),
            ),
          ),
        ),
      ),
    );
  }
}

/// 聊天头右侧的方块（稿：`Frame 21/27` 各 42×42，图标 18 在 +12/+12）。
class _HeaderActionBox extends StatelessWidget {
  const _HeaderActionBox({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final double size =
        isWideLayout(context) ? AntMetrics.chatHeadIcon : AntMetrics.smallControl;
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Icon(
          icon,
          size: isWideLayout(context)
              ? AntMetrics.chatHeadGlyph
              : 18,
          color: WispColors.tertiaryText(context),
        ),
      ),
    );
  }
}

class _HeaderAction extends StatefulWidget {
  const _HeaderAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_HeaderAction> createState() => _HeaderActionState();
}

class _HeaderActionState extends State<_HeaderAction> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            decoration: BoxDecoration(
              color: _hover
                  ? WispColors.surfaceAlt(context)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: _HeaderActionBox(icon: widget.icon),
          ),
        ),
      ),
    );
  }
}

/// 「免确认接收」小徽标：这是白名单状态，不是身份认证。
class _TrustPill extends StatelessWidget {
  const _TrustPill();

  @override
  Widget build(BuildContext context) {
    final Color accent = WispColors.accent(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(WispIcons.shieldCheck, size: 12, color: accent),
          const SizedBox(width: 3),
          Text(
            '免确认接收',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

/// 「免确认接收」开关。
///
/// 语义是白名单（按对端**自报**的 fingerprint），不是身份认证——PIN、用户名
/// 范围、证书校验照旧生效。打开时 [AppState.toggleTrusted] 会顺手把接收策略
/// 从「每次询问」切到「仅白名单设备」，否则开关打开却不生效，等于骗人。
///
/// 没有稳定标识的设备不允许打开：白名单只认 fingerprint，拿 IP 当键换个
/// 网络就失效，还可能误放行同 IP 的另一台设备。
class _TrustToggle extends StatefulWidget {
  const _TrustToggle({required this.fingerprint, required this.initial});

  final String fingerprint;
  final bool initial;

  @override
  State<_TrustToggle> createState() => _TrustToggleState();
}

class _TrustToggleState extends State<_TrustToggle> {
  late bool _on = widget.initial;
  bool _busy = false;

  Future<void> _toggle(bool value) async {
    final AppState state = context.read<AppState>();
    setState(() {
      _busy = true;
      _on = value;
    });
    await state.toggleTrusted(widget.fingerprint);
    if (!mounted) return;
    setState(() {
      _busy = false;
      // 以状态机里的最终结果为准：写盘失败时开关要退回去，不能停在假的开。
      _on = state.settings.trustedFingerprints
          .contains(widget.fingerprint.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool canToggle = widget.fingerprint.trim().isNotEmpty;
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('免确认接收', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 2),
              Text(
                canToggle ? '开着就直接收下，不再问一次' : '这台设备没有稳定标识，不能加入白名单',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(fontSize: 12),
              ),
            ],
          ),
        ),
        Switch.adaptive(
          value: _on,
          onChanged: canToggle && !_busy ? _toggle : null,
        ),
      ],
    );
  }
}

/// 离底时新到消息的浮条：「N 条新消息 ↓」，点一下回到底部。
///
/// 不抢滚动位置是这里的全部目的——用户正在往回翻历史，新消息把视口踹走
/// 是最让人恼火的一种"体贴"。
class _UnseenPill extends StatelessWidget {
  const _UnseenPill({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color accent = WispColors.accent(context);
    return Material(
      color: WispColors.surface(context),
      // 胶囊而不是方牌：它是个"顺手的开关"，不是一个信息块。
      borderRadius: BorderRadius.circular(91),
      child: InkWell(
        borderRadius: BorderRadius.circular(91),
        onTap: onTap,
        child: Container(
          key: const ValueKey<String>('unseen-pill'),
          padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(91),
            border: Border.all(color: WispColors.line(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '$count 条新消息',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.0,
                  color: accent,
                ),
              ),
              const SizedBox(width: 4),
              Icon(WispIcons.caretDown, size: 10, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}
