import 'dart:async' show unawaited;
import 'dart:io' show File;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/t1_icons.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/design/wisp_tokens.dart';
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
import '../widgets/soft_icon_button.dart';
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
  });

  final String peerKey;

  /// true = 嵌在分栏主场的消息流里：不包 Scaffold。
  final bool embedded;

  /// <900 单栏里聊天占满宽度，头部左侧给一个返回键回到列表；
  /// ≥900 两栏时不显示（列表一直在）。
  final bool showBack;

  /// 三栏里点「关闭会话」：清空选中态，下次进来默认折叠。
  final VoidCallback? onClose;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();

  /// 输入框焦点：焦点态只把软底压深一档，不再叠一圈绿描边——
  /// 「底色变 + 描边亮」是两套线索说同一件事，也是上一代最显旧的信号之一。
  final FocusNode _inputFocus = FocusNode();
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

  @override
  void initState() {
    super.initState();
    _inputFocus.addListener(_onInputFocus);
  }

  void _onInputFocus() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppState state = context.read<AppState>();
    if (identical(state, _state)) return;
    _state = state;
    // enterChat 会 notifyListeners，直接在依赖变更期间调用等于在构建期
    // 触发重建；放到下一帧最稳。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _state?.enterChat(widget.peerKey);
    });
  }

  @override
  void didUpdateWidget(ChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peerKey != widget.peerKey) {
      // 切换会话必须清空展开态，否则 A 会话展开的卡会串到 B 会话里。
      _expandedBundles.clear();
      _input.clear();
      _search.clear();
      _searching = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _state?.enterChat(widget.peerKey);
      });
    }
  }

  @override
  void dispose() {
    // 离开就取消"正在看"，之后到达的消息重新计未读。
    _state?.leaveChat();
    _input.dispose();
    _search.dispose();
    _inputFocus.dispose();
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
    final String text = _input.text;
    if (text.trim().isEmpty) return;
    final WispDevice? device = _device(state);
    if (device == null) {
      _toast('对方不在线，消息发不出去');
      return;
    }
    setState(() => _sending = true);
    _input.clear();
    final String? error = await state.sendText(device, text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (error != null) _toast(error);
    _scrollToBottom();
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
    _scrollToBottom();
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
    _scrollToBottom();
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
            child: const Text('删除', style: TextStyle(color: WispColors.danger)),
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
          child: _messageList(context, state, conversation, device),
        ),
        _composer(context, state, device),
      ],
    );
    // 嵌进壳里时外面不再有 Scaffold，补一层 Material，否则输入框拿不到墨水层。
    // 画布用 Ant 的 colorBgLayout（#f5f5f5），让白色消息块真的“浮”在灰底上。
    final Color chatBg = WispColors.bg(context);
    if (widget.embedded) {
      return Material(color: chatBg, child: body);
    }
    return Scaffold(backgroundColor: chatBg, body: body);
  }

  /// 头部照微信：50 高，头像 30，名称一行 + 11px 状态；
  /// 右侧三个 32 的图标按钮（搜索 / 资料 / 更多），不再用 44 的大方块。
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
        // 头是「抬起」的：一条向下的浅投影落在画布上，灰底才有被切开的感觉。
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x10000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: isWideLayout(context)
              ? AntMetrics.chatHead
              : AntMetrics.mobileHead,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 8, 0),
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
    final String status = device == null
        ? '不在线 · 等它重新出现在附近'
        : '在线 · ${device.ip}';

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
          )
        else
          const SizedBox(width: 6),
        DeviceAvatar(
          kind: device?.kind ?? contact?.kind ?? DeviceKind.unknown,
          size: 30,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      conversation?.peerAlias ?? '未知设备',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                    ),
                  ),
                  if (trusted) ...<Widget>[
                    const SizedBox(width: 8),
                    const _TrustPill(),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      height: 1.25,
                      color: WispColors.secondaryText(context)
                          .withValues(alpha: 0.9),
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
        const SizedBox(width: 2),
        _HeaderAction(
          icon: WispIcons.users,
          tooltip: '联系人资料',
          onTap: () => _showInspector(state),
        ),
        const SizedBox(width: 2),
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
    setState(() {
      _searching = true;
      _search.clear();
    });
  }

  void _stopSearch() {
    setState(() {
      _searching = false;
      _search.clear();
    });
  }

  Widget _searchBar(BuildContext context, Conversation? conversation) {
    final List<ChatMessage> all = conversation?.messages ?? <ChatMessage>[];
    final String query = _search.text.trim();
    final int hits = _filter(all).length;

    return Row(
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
            autofocus: true,
            onChanged: (String _) => setState(() {}),
            style: Theme.of(context).textTheme.bodyMedium,
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: '搜索这段对话',
              hintStyle: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        if (query.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Text(
              '$hits / ${all.length}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        TextButton(
          onPressed: _stopSearch,
          child: const Text('取消', style: TextStyle(fontSize: 12)),
        ),
      ],
    );
  }

  /// 会话内搜索：正文和附件名都算命中；没在搜索或查询为空时原样返回。
  List<ChatMessage> _filter(List<ChatMessage> messages) {
    final String query = _search.text.trim().toLowerCase();
    if (!_searching || query.isEmpty) return messages;
    return messages.where((ChatMessage message) {
      if (message.text.toLowerCase().contains(query)) return true;
      for (final ChatAttachment attachment in message.attachments) {
        if (attachment.name.toLowerCase().contains(query)) return true;
      }
      return false;
    }).toList();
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
    final List<ChatMessage> messages = _filter(all);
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
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final Object item = items[items.length - 1 - index];
        if (item is String) return _dayLabel(context, item);
        final ChatMessage message = item as ChatMessage;
        // 新消息浮上来：只在这一条首次构建时跑，滚动复用不重放。
        return WispRise(
          key: ValueKey<String>('rise-${message.id}'),
          child: _bubble(context, state, message, device, conversation),
        );
      },
    );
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

  Widget _dayLabel(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            // 画布变深后不需要再靠半透明「融进去」，实底反而更像一枚贴纸。
            color: WispColors.surface(context),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: WispColors.line(context)),
            boxShadow: const <BoxShadow>[
              BoxShadow(color: Color(0x0A000000), blurRadius: 6, offset: Offset(0, 1)),
            ],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: WispColors.secondaryText(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bubble(
    BuildContext context,
    AppState state,
    ChatMessage message,
    WispDevice? peer,
    Conversation? conversation,
  ) {
    final bool outgoing = message.isOutgoing;
    // 合同：气泡最大 min(520, 78%)，连续文件合并为单卡多行。
    final double room = MediaQuery.sizeOf(context).width * 0.78;
    final double maxWidth = room > 520 ? 520 : room;
    final bool hasText = message.text.trim().isNotEmpty;
    final bool expanded = _expandedBundles.contains(message.id);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    // 深色下的自己气泡也用主色的深档（#0B5A63），不要 2.4.0 遗留的绿。
    final Color bubbleColor = outgoing
        ? (isDark ? const Color(0xFF0B5A63) : WispColors.teal)
        : (isDark ? WispColors.darkSurfaceAlt : Colors.white);
    final Color textColor = outgoing
        ? Colors.white
        : (isDark ? WispColors.darkText : WispColors.lightText);

    // 左右方向 + 头像 + 配色三重区分：只看颜色在深色主题/色弱下不够。
    final Widget avatar = Padding(
      padding: const EdgeInsets.only(top: 2),
      child: DeviceAvatar(
        kind: outgoing ? DeviceKind.mobile : (peer?.kind ?? DeviceKind.unknown),
        size: 32,
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment:
            outgoing ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: <Widget>[
          if (!outgoing) avatar,
          if (!outgoing) const SizedBox(width: 8),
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
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 10),
                      decoration: BoxDecoration(
                        color: bubbleColor,
                        borderRadius: BorderRadius.circular(8),
                        // 消息块压在 #EDEDED 画布上，只靠描边还是贴着的；
                        // 对方一枚中性投影、自己一枚主色投影，气泡才「离地」。
                        border: outgoing
                            ? null
                            : Border.all(color: WispColors.line(context)),
                        boxShadow: outgoing
                            ? <BoxShadow>[
                                BoxShadow(
                                  color: WispColors.accent(context)
                                      .withValues(alpha: 0.28),
                                  blurRadius: 12,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : <BoxShadow>[
                                const BoxShadow(
                                    color: Color(0x12000000),
                                    blurRadius: 8,
                                    offset: Offset(0, 2)),
                              ],
                      ),
                      child: Text(
                        message.text,
                        style: TextStyle(
                            fontSize: 14,
                            height: 22 / 15,
                            color: textColor),
                      ),
                    ),
                  ),
                if (message.hasAttachments) ...<Widget>[
                  if (hasText) const SizedBox(height: 6),
                  GestureDetector(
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
                const SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      Format.clock(message.time),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: WispColors.secondaryText(context)
                                .withValues(alpha: 0.7),
                          ),
                    ),
                    if (outgoing) ...<Widget>[
                      const SizedBox(width: 6),
                      if (message.status == MessageStatus.sending)
                        Text(
                          '发送中…',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(fontSize: 12),
                        )
                      else if (message.failed)
                        GestureDetector(
                          onTap: () => _resend(state, message),
                          child: Text(
                            '发送失败，点这里重试',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  fontSize: 12,
                                  color: WispColors.danger,
                                ),
                          ),
                        )
                      // 成功送达不再逐条写「已送达」：每条消息挂一个确认词，
                      // 是上一代 IM 的噪音；失败与发送中仍然明说。
                      else
                        const SizedBox.shrink(),
                    ]
                    // 入站失败以前什么都不显示：一条没传下来的文件看起来和
                    // 正常收到的一模一样，用户会去下载目录里白找一遍。
                    else if (message.failed)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text(
                          '没有收下来',
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    fontSize: 12,
                                    color: WispColors.danger,
                                  ),
                        ),
                      ),
                    const SizedBox(width: 2),
                    _MessageActionDot(
                      onTap: () => _showMessageActions(state, message),
                    ),
                  ],
                ),
                // 失败到底为什么失败：不写出来，用户只能猜，或者来问。
                if (message.failed &&
                    (message.error ?? '').trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    message.error!.trim(),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontSize: 12,
                          height: 1.35,
                          color: WispColors.danger,
                        ),
                  ),
                ],
              ],
            ),
          ),
          if (outgoing) const SizedBox(width: 8),
          if (outgoing) avatar,
        ],
      ),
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
      // 输入条也是抬起的一层：一条 1px 顶边 + 向上的浅影，
      // 与头部的下投影成对，中央画布才被夹成「下沉的井」。
      decoration: BoxDecoration(
        color: WispColors.surface(context),
        border: Border(top: BorderSide(color: WispColors.line(context))),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x0D000000), blurRadius: 8, offset: Offset(0, -2)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!online)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: <Widget>[
                      Icon(WispIcons.cloudSlash,
                          size: 16, color: WispColors.warning),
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
                  // 「＋」= 附件（文件选择器，走文件通道直发）；设计稿 03 的输入区。
                  // 常驻方底已去掉，只留字形 + 悬停反馈。
                  SoftIconButton(
                    icon: WispIcons.plus,
                    tooltip: '发送文件',
                    onPressed: canSend ? _attachAndSend : null,
                  ),
                  const SizedBox(width: 2),
                  SoftIconButton(
                    icon: WispIcons.clipboardText,
                    tooltip: '发送剪贴板内容',
                    color: WispColors.accent(context),
                    onPressed: canSend ? _sendClipboard : null,
                  ),
                  const SizedBox(width: 8),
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
                      child: TextField(
                        controller: _input,
                        focusNode: _inputFocus,
                        enabled: online,
                        minLines: 1,
                        maxLines: 5,
                        onChanged: (_) => setState(() {}),
                        style: Theme.of(context).textTheme.bodyMedium,
                        decoration: InputDecoration(
                          hintText: online ? '发消息' : '对方不在线',
                          isDense: true,
                          filled: true,
                          fillColor: _inputFocus.hasFocus
                              ? WispColors.sunken(context)
                              : WispColors.surfaceAlt(context),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 11),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _sendButton(context, canSend),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sendButton(BuildContext context, bool enabled) {
    return Tooltip(
      message: '发送',
      child: Material(
        color: enabled ? WispColors.accent(context) : WispColors.hover(context),
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: enabled ? _send : null,
          child: SizedBox(
            key: const ValueKey<String>('send-button'),
            // Ant 主按钮是 32 高的方角块（r6），不是圆形悬浮球。
            width: AntMetrics.smallControl,
            height: AntMetrics.smallControl,
            child: Icon(
              WispIcons.paperPlaneTilt,
              size: 16,
              color: enabled
                  ? WispColors.onAccent(context)
                  : WispColors.quaternaryText(context),
            ),
          ),
        ),
      ),
    );
  }
}

/// 聊天头右侧的圆角方按钮外观（34×34 · r10 · hover 软底）。
class _HeaderActionBox extends StatelessWidget {
  const _HeaderActionBox({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AntMetrics.smallControl,
      height: AntMetrics.smallControl,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 18, color: WispColors.secondaryText(context)),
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
              borderRadius: BorderRadius.circular(8),
            ),
            child: _HeaderActionBox(icon: widget.icon),
          ),
        ),
      ),
    );
  }
}

/// 消息尾部的动作点：静止压到 45% 不透明度，指针进入才提亮。
///
/// 上一版每条消息都挂一个满不透明度的「⋯」，一屏六七条就是六七个
/// 同样的点，把气泡的时间行挤成一条工具栏；功能不变，只是退到背景里。
class _MessageActionDot extends StatefulWidget {
  const _MessageActionDot({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_MessageActionDot> createState() => _MessageActionDotState();
}

class _MessageActionDotState extends State<_MessageActionDot> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final Color base = WispColors.secondaryText(context);
    return Tooltip(
      message: '消息操作',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 22,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hover ? WispColors.hover(context) : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(
              WispIcons.dotsThree,
              size: 16,
              color: base.withValues(alpha: _hover ? 1 : 0.45),
            ),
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
