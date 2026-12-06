import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/design/wisp_tokens.dart';
import '../../core/utils/format.dart';
import '../../models/contact.dart';
import '../../models/device.dart';
import '../../models/message.dart';
import '../../models/transfer.dart';
import '../../state/app_state.dart';
import '../responsive.dart';
import '../ant_metrics.dart';
import '../widgets/device_tile.dart';
import '../widgets/drop_target.dart';
import '../widgets/empty_state.dart';
import '../widgets/target_picker.dart';
import '../widgets/transfer_banner.dart';
import 'chat_page.dart';

/// 会话是否命中搜索词：别名、会话内任意消息正文、任意附件名都算。
///
/// [query] 必须已经 `trim().toLowerCase()`。
bool _matchesQuery(Conversation conversation, String query) {
  if (query.isEmpty) return true;
  if (conversation.peerAlias.toLowerCase().contains(query)) return true;
  for (final ChatMessage message in conversation.messages) {
    if (message.text.toLowerCase().contains(query)) return true;
    for (final ChatAttachment attachment in message.attachments) {
      if (attachment.name.toLowerCase().contains(query)) return true;
    }
  }
  return false;
}

/// 会话页。照对照稿 `Chat for desktop/mobile` 的两栏壳：
/// - 桌面 / ≥900：导航轨 54 + 会话列 337 + 聊天（资料走右侧浮层）；
/// - <900 手机单栏：列表与聊天二选一，底部导航仍在（不 push 全屏路由）。
///
/// 分组只读 `contact.state`：保留 / 未保留 / 已归档。行高 36（紧凑 32），
/// 头像 36，行距 16 且不画分隔线，菜单仍是 置顶 / 保留 / 归档 / 删除。
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key});

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  String? _selectedKey;
  bool _mobileChat = false;
  String _query = '';
  final TextEditingController _search = TextEditingController();

  /// 搜索框焦点：和聊天输入框同一套口径，焦点只压深底色、不画描边。
  final FocusNode _searchFocus = FocusNode();
  int _consumedOpenTick = -1;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _query = '');
  }

  void _consumeOpenRequest(AppState state) {
    final String? key = state.openConversationKey;
    if (key == null || _consumedOpenTick == state.openConversationTick) return;
    final Conversation? conversation = state.conversationOf(key);
    if (conversation == null) return;
    _consumedOpenTick = state.openConversationTick;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openChat(state, conversation);
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    _consumeOpenRequest(state);

    if (!isConversationSplitLayout(context) &&
        _mobileChat &&
        _selectedKey != null) {
      return ChatPage(
        key: ValueKey<String>('mobile-${_selectedKey!}'),
        peerKey: _selectedKey!,
        embedded: true,
        showBack: true,
        onClose: () => setState(() {
          _mobileChat = false;
          _selectedKey = null;
        }),
      );
    }

    if (isConversationSplitLayout(context)) return _splitView(context, state);
    // 本页在壳里、也在测试/独立页面里渲染，自己兜一层 Material 给搜索框。
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: _singleColumn(context, state),
    );
  }

  // ---------------------------------------------------------------- 三栏 / 两栏

  Widget _splitView(BuildContext context, AppState state) {
    final String query = _query.trim().toLowerCase();
    final List<Conversation> all = state.conversations
        .where((Conversation c) => _matchesQuery(c, query))
        .toList();
    final List<Conversation> kept = <Conversation>[];
    final List<Conversation> unkept = <Conversation>[];
    final List<Conversation> archived = <Conversation>[];
    for (final Conversation conversation in all) {
      final Contact? contact = state.contactOf(conversation.peerKey);
      if (contact != null && contact.isArchived) {
        archived.add(conversation);
      } else if (contact != null && (contact.pinned || contact.isKept)) {
        kept.add(conversation);
      } else {
        unkept.add(conversation);
      }
    }
    final List<Conversation> pinnedFirst = kept
        .where((Conversation c) => state.contactOf(c.peerKey)?.pinned ?? false)
        .toList();
    final List<Conversation> keptRest = kept
        .where(
            (Conversation c) => !(state.contactOf(c.peerKey)?.pinned ?? false))
        .toList();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          width: AntMetrics.chatList,
          child: _listPanel(
            context,
            state,
            kept: pinnedFirst + keptRest,
            unkept: unkept,
            archived: archived,
            query: _query.trim(),
          ),
        ),
        Expanded(child: _thread(context, state)),
      ],
    );
  }

  Widget _singleColumn(BuildContext context, AppState state) {
    final String query = _query.trim().toLowerCase();
    final List<Conversation> all = state.conversations
        .where((Conversation c) => _matchesQuery(c, query))
        .toList();
    final List<Conversation> kept = <Conversation>[];
    final List<Conversation> unkept = <Conversation>[];
    final List<Conversation> archived = <Conversation>[];
    for (final Conversation conversation in all) {
      final Contact? contact = state.contactOf(conversation.peerKey);
      if (contact != null && contact.isArchived) {
        archived.add(conversation);
      } else if (contact != null && (contact.pinned || contact.isKept)) {
        kept.add(conversation);
      } else {
        unkept.add(conversation);
      }
    }
    return _listPanel(
      context,
      state,
      kept: kept,
      unkept: unkept,
      archived: archived,
      query: _query.trim(),
      fullWidth: true,
    );
  }

  Widget _listPanel(
    BuildContext context,
    AppState state, {
    required List<Conversation> kept,
    required List<Conversation> unkept,
    required List<Conversation> archived,
    String query = '',
    bool fullWidth = false,
  }) {
    final int total = kept.length + unkept.length + archived.length;
    // 对照稿的会话行 36（紧凑档 32）：两行字 14+12 恰好压在 36 里，
    // 行距 16 由行与行之间的空隙给，不画分隔线。
    final double rowHeight = state.settings.rowHeight >= WispMetrics.row
        ? AntMetrics.listRow
        : AntMetrics.listRowCompact;

    return Container(
      key: const ValueKey<String>('messages-list'),
      decoration: BoxDecoration(
        color: WispColors.surface(context),
        border: fullWidth
            ? null
            : Border(
                right: BorderSide(
                  color: WispColors.line(context),
                ),
              ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              // 栏头 52，与导航轨品牌位、聊天头同高：三条顶边落在一条线上。
              // 标题 23/600 是对照稿唯一的「大号字」，一屏只此一处。
              height: isWideLayout(context) ? AntMetrics.listHead : 56,
              child: Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '会话',
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w600,
                          height: 30 / 23,
                          letterSpacing: -0.6,
                          color: WispColors.text(context),
                        ),
                      ),
                    ),
                    Tooltip(
                      message: '新消息',
                      child: IconButton(
                        onPressed: () => _pickDevice(context, state),
                        icon: const Icon(WispIcons.plus, size: 18),
                        color: WispColors.secondaryText(context),
                        hoverColor: WispColors.hover(context),
                        style: IconButton.styleFrom(
                          minimumSize: const Size(30, 30),
                          maximumSize: const Size(30, 30),
                          padding: EdgeInsets.zero,
                          backgroundColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: SizedBox(
                // 搜索框 36 高、圆角 12、无描边、填充底（对照稿 291×36 r12）。
                // 上一版是 32 高带 1px 描边的输入框，压在白色列上像一张表单；
                // 这里改成「一块底色」，重心交给 12 的圆角。
                height: AntMetrics.listSearch,
                child: TextField(
                  controller: _search,
                  focusNode: _searchFocus,
                  onChanged: (String value) => setState(() => _query = value),
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: InputDecoration(
                    hintText: '搜索会话、文件或内容',
                    hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: WispColors.secondaryText(context)
                              .withValues(alpha: 0.55),
                        ),
                    prefixIcon: Icon(
                      WispIcons.magnifyingGlass,
                      size: 16,
                      color: WispColors.tertiaryText(context),
                    ),
                    prefixIconConstraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                    isDense: true,
                    filled: true,
                    fillColor: _searchFocus.hasFocus
                        ? WispColors.sunken(context)
                        : WispColors.field(context),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(WispMetrics.radiusField),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(WispMetrics.radiusField),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(WispMetrics.radiusField),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: total == 0
                  ? (query.isEmpty
                      ? EmptyState(
                          compact: true,
                          tone: EmptyTone.brand,
                          icon: WispIcons.devices,
                          title: '还没有会话',
                          subtitle: '这台电脑会自动发现同一网络里的设备，选中一台就能开始。',
                          action: FilledButton.icon(
                            onPressed: () => _pickDevice(context, state),
                            icon: const Icon(WispIcons.plus, size: 16),
                            label: const Text('选择设备'),
                          ),
                          secondary: TextButton(
                            onPressed: () => state.rescan(),
                            child: const Text('重新扫描'),
                          ),
                        )
                      : EmptyState(
                          icon: WispIcons.magnifyingGlassMinus,
                          title: '没有匹配的会话',
                          subtitle: '没有找到包含“$query”的会话、消息或文件。',
                          action: TextButton.icon(
                            onPressed: _clearSearch,
                            icon: const Icon(WispIcons.close, size: 16),
                            label: const Text('清除搜索'),
                          ),
                        ))
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 16),
                      children: <Widget>[
                        if (kept.isNotEmpty) ...<Widget>[
                          _section(context, '保留', kept.length),
                          ..._rows(context, state, kept, rowHeight),
                        ],
                        if (unkept.isNotEmpty) ...<Widget>[
                          _section(context, '未保留', unkept.length),
                          ..._rows(context, state, unkept, rowHeight),
                        ],
                        if (archived.isNotEmpty) ...<Widget>[
                          _section(context, '已归档', archived.length),
                          ..._rows(context, state, archived, rowHeight,
                              faint: true),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // 分组头：只有一档更小的字，没有下划线。对照稿的列表是「一条连续的流」，
  // 任何横线都会把它切回表单；分区靠 12/500 的字和上面的空档读出来。
  Widget _section(BuildContext context, String title, int count) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  height: 18 / 12,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.2,
                  color: WispColors.secondaryText(context)
                      .withValues(alpha: 0.75),
                ),
              ),
            ),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                height: 18 / 12,
                color: WispColors.quaternaryText(context),
              ),
            ),
          ],
        ),
      );

  Widget _row(
    BuildContext context,
    AppState state,
    Conversation conversation,
    double rowHeight, {
    bool faint = false,
  }) {
    final WispDevice? device = state.deviceForConversation(conversation);
    final Contact? contact = state.contactOf(conversation.peerKey);
    final bool selected = _selectedKey == conversation.peerKey;
    return Opacity(
      opacity: faint ? 0.8 : 1,
      child: WispDropTarget(
        peerKey: conversation.peerKey,
        child: ConversationRow(
          conversation: conversation,
          kind: device?.kind ?? DeviceKind.unknown,
          online: device != null,
          selected: selected,
          height: rowHeight,
          live: state.liveSessionFor(conversation.peerKey),
          pinned: contact?.pinned ?? false,
          settled: contact?.isKept ?? false,
          onTap: () => _openChat(state, conversation),
          onMenu: (Offset global) =>
              _rowMenu(context, state, conversation, global),
        ),
      ),
    );
  }

  /// 行与行之间留 16 的空档：对照稿的列表没有分隔线，行距本身就是分隔。
  List<Widget> _rows(
    BuildContext context,
    AppState state,
    List<Conversation> items,
    double height, {
    bool faint = false,
  }) {
    final List<Widget> out = <Widget>[];
    for (int i = 0; i < items.length; i++) {
      out.add(_row(context, state, items[i], height, faint: faint));
      if (i != items.length - 1) {
        out.add(const SizedBox(height: AntMetrics.listRowGap));
      }
    }
    return out;
  }
  Widget _thread(BuildContext context, AppState state) {
    final String? key = _selectedKey;
    if (key == null || state.conversationOf(key) == null) {
      return EmptyState(
        icon: WispIcons.chat,
        tone: EmptyTone.brand,
        title: '选一台设备开始',
        subtitle: '同一网络里的设备会自动出现在左边。选一台，就能发文字、图片和文件。',
        action: FilledButton.icon(
          onPressed: () => _pickDevice(context, state),
          icon: const Icon(WispIcons.plus, size: 16),
          label: const Text('选择设备'),
        ),
        secondary: TextButton(
          onPressed: () => state.rescan(),
          child: const Text('重新扫描附近'),
        ),
      );
    }
    return ChatPage(
      key: ValueKey<String>(key),
      peerKey: key,
      embedded: true,
      onClose: () => setState(() => _selectedKey = null),
    );
  }

  void _openChat(AppState state, Conversation conversation) {
    final WispDevice? device = state.deviceForConversation(conversation);
    state.openChat(
      device ??
          WispDevice(
            alias: conversation.peerAlias,
            ip: conversation.peerIp,
            fingerprint: conversation.peerKey,
          ),
    );
    setState(() {
      _selectedKey = conversation.peerKey;
      _mobileChat = true;
    });
  }

  Future<void> _pickDevice(BuildContext context, AppState state) async {
    final WispDevice? picked = await showTargetPicker(
      context,
      state,
      title: '选择设备',
      confirmLabel: '开始会话',
    );
    if (picked == null || !context.mounted) return;
    state.openChat(picked);
    setState(() {
      _selectedKey = picked.key;
      _mobileChat = true;
    });
  }

  /// 行尾 ⋯ 的菜单：置顶 / 保留 / 归档 / 删除，全部可见。
  Future<void> _rowMenu(
    BuildContext context,
    AppState state,
    Conversation conversation,
    Offset globalPosition,
  ) async {
    final Contact? contact = state.contactOf(conversation.peerKey);
    final bool pinned = contact?.pinned ?? false;
    final bool kept = contact?.isKept ?? false;
    final bool archived = contact?.isArchived ?? false;

    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final String? action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(value: 'open', child: const Text('打开会话')),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'pin',
          child: Text(pinned ? '取消置顶' : '置顶'),
        ),
        PopupMenuItem<String>(
          value: 'keep',
          child: Text(kept ? '取消保留' : '保留为联系人'),
        ),
        PopupMenuItem<String>(
          value: 'archive',
          child: Text(archived ? '取消归档' : '归档'),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'delete',
          child: Text('删除会话', style: TextStyle(color: WispColors.danger)),
        ),
      ],
    );
    if (action == null || !context.mounted) return;
    final String id = contact?.id ?? conversation.peerKey;
    switch (action) {
      case 'open':
        _openChat(state, conversation);
      case 'pin':
        if (!pinned && !kept) await state.keepContact(id, keep: true);
        await state.pinContact(id, !pinned);
      case 'keep':
        await state.keepContact(id, keep: !kept);
      case 'archive':
        await state.archiveContact(id, archive: !archived);
      case 'delete':
        if (context.mounted) _confirmDelete(context, state, conversation);
    }
  }

  void _confirmDelete(
      BuildContext context, AppState state, Conversation conversation) {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text('删除与 ${conversation.peerAlias} 的会话'),
        content: const Text('会删掉这台设备上的聊天记录，不影响任何文件。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              state.deleteConversation(conversation.peerKey);
              Navigator.of(dialogContext).pop();
            },
            child: const Text('删除', style: TextStyle(color: WispColors.danger)),
          ),
        ],
      ),
    );
  }
}

/// 会话行。微信 PC 的 64 高整行：40 头像、名称 14、摘要 12、时间 11，
/// 选中是浅灰整行而不是圆角卡片；未读角标用微信红。
class ConversationRow extends StatefulWidget {
  const ConversationRow({
    super.key,
    required this.conversation,
    required this.kind,
    required this.online,
    required this.selected,
    required this.height,
    required this.onTap,
    required this.onMenu,
    this.live,
    this.pinned = false,
    this.settled = false,
  });

  final Conversation conversation;
  final DeviceKind kind;
  final bool online;
  final bool selected;
  final double height;
  final TransferSession? live;
  final bool pinned;
  final bool settled;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;

  @override
  State<ConversationRow> createState() => _ConversationRowState();
}

class _ConversationRowState extends State<ConversationRow> {
  bool _hover = false;
  final FocusNode _focus = FocusNode(debugLabel: 'conversation-row');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ChatMessage? last = widget.conversation.last;
    final bool failed = last?.failed ?? false;
    final TransferSession? live = widget.live;
    final bool active = widget.selected || _hover || _focus.hasFocus;

    return Focus(
      focusNode: _focus,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onSecondaryTapUp: (TapUpDetails details) =>
              widget.onMenu(details.globalPosition),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              // 选中 = 一整块淡青底（圆角 12，与气泡、输入框同族），
              // 名字同时转主色。对照稿没有色标也没有边框，一条竖线在 36 高
              // 的行里会变成一根「牙签」，所以这里只留这两条软线索。
              color: widget.selected
                  ? WispColors.selection(context)
                  : (_hover ? WispColors.hover(context) : Colors.transparent),
              borderRadius: BorderRadius.circular(WispMetrics.radiusField),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Row(
              children: <Widget>[
                Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    DeviceAvatar(
                      kind: widget.kind,
                      size: isWideLayout(context)
                          ? AntMetrics.listAvatar
                          : AntMetrics.mobileAvatar,
                    ),
                    if (widget.online)
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: WispColors.successOf(context),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: WispColors.surface(context), width: 2),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          if (widget.pinned) ...<Widget>[
                            Icon(WispIcons.pushPin,
                                size: 12,
                                color: WispColors.secondaryText(context)),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(
                              widget.conversation.peerAlias,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontSize: 14,
                                    // 行只有 36：名称 16 + 摘要 16 = 32，
                                    // 不能再带主题里 24 的行高，否则整列撑破。
                                    height: 16 / 14,
                                    fontWeight: FontWeight.w500,
                                    letterSpacing: -0.2,
                                    color: widget.selected
                                        ? WispColors.accent(context)
                                        : WispColors.text(context),
                                  ),
                            ),
                          ),
                          if (last != null) ...<Widget>[
                            const SizedBox(width: 6),
                            Text(
                              Format.relative(last.time),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(
                                    fontSize: 12,
                                    height: 18 / 12,
                                    fontWeight: FontWeight.w400,
                                    color: WispColors.secondaryText(context)
                                        .withValues(alpha: 0.75),
                                  ),
                            ),
                          ],
                        ],
                      ),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              live == null
                                  ? widget.conversation.preview
                                  : (transferProgressLine(live) ??
                                      widget.conversation.preview),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    // 对照稿列表第二行与第一行同为 14，
                                    // 靠 400/500 和颜色分层，不靠缩字号。
                                    fontSize: 14,
                                    height: 16 / 14,
                                    color: live != null
                                        ? WispColors.accent(context)
                                        : (failed
                                            ? WispColors.dangerOf(context)
                                            : WispColors.secondaryText(
                                                context)),
                                  ),
                            ),
                          ),
                          if (widget.conversation.unread > 0)
                            Container(
                              margin: const EdgeInsets.only(left: 6),
                              constraints: const BoxConstraints(minWidth: 18),
                              height: 18,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFA5151),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                widget.conversation.unread > 99
                                    ? '99+'
                                    : '${widget.conversation.unread}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  height: 1,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                _RowMenuButton(
                  dimmed: !active,
                  onTap: () {
                    final RenderBox box =
                        context.findRenderObject()! as RenderBox;
                    widget.onMenu(box.localToGlobal(
                      Offset(box.size.width - 20, box.size.height / 2),
                    ));
                  },
                ),
              ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RowMenuButton extends StatefulWidget {
  const _RowMenuButton({required this.onTap, required this.dimmed});

  final VoidCallback onTap;
  final bool dimmed;

  @override
  State<_RowMenuButton> createState() => _RowMenuButtonState();
}

class _RowMenuButtonState extends State<_RowMenuButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: SizedBox(
        // 行只有 36 高，⋯ 从 44 收到 24：44 会把整行撑开，也会顶到时间标上。
        width: 24,
        height: 24,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Center(
            child: Tooltip(
              message: '会话操作',
              waitDuration: const Duration(milliseconds: 500),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 120),
                opacity: widget.dimmed && !_hover ? 0 : 1,
                child: Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _hover
                        ? WispColors.surfaceAlt(context)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Icon(
                    WispIcons.dotsThree,
                    size: 16,
                    color: WispColors.secondaryText(context),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
