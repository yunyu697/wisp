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
import '../widgets/contact_inspector.dart';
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

/// 会话页。按微信两端：
/// - ≥1200 三栏：280 列表 + 聊天 + 280 资料；
/// - 900–1199 两栏：列表 + 聊天，资料浮层；
/// - <900 手机单栏：列表与聊天二选一，底部导航仍在（不 push 全屏路由）。
///
/// 分组只读 `contact.state`：保留 / 未保留 / 已归档。行高 64（紧凑 52），
/// 头像 40，整行无卡片圆角，悬停才露出 ⋯，菜单仍是 置顶 / 保留 / 归档 / 删除。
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
        if (_selectedKey != null && isThreeColumnLayout(context))
          SizedBox(
            width: WispMetrics.inspector,
            child: DecoratedBox(
              // 资料栏不再压在画布那档灰上：之前它和聊天区完全同色，左分栏线
              // #E8E8E8 只差 1 个 RGB 值，等于没有边界——右栏于是不读作
              // 「一栏」，读作「聊天底上贴了几张卡」。浅色抬到导航档，四栏
              // 成 247 | 255 | 233 | 247；深色落到底，让卡浮起来。
              decoration: BoxDecoration(
                color: WispColors.panel(context),
                border: Border(
                  left: BorderSide(color: WispColors.line(context)),
                ),
              ),
              child: ContactInspector(
                key: ValueKey<String>('insp-${_selectedKey!}'),
                peerKey: _selectedKey!,
                showHeader: true,
              ),
            ),
          ),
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
    // 微信的会话行固定 64；设置里的紧凑档只在这个基准上减 12。
    final double rowHeight = state.settings.rowHeight >= WispMetrics.row
        ? AntMetrics.listRow
        : 52;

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
              // 页面标题是全屏唯一的 20 级：一屏只有一处，才撑得起层级。
              height: isWideLayout(context) ? 64 : 56,
              child: Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '会话',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          height: 28 / 20,
                          letterSpacing: -0.4,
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
                          minimumSize: const Size(32, 32),
                          maximumSize: const Size(32, 32),
                          padding: EdgeInsets.zero,
                          backgroundColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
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
                // Ant Input：高 32、圆角 6、1px 描边；聚焦时描边转主色。
                height: 32,
                child: TextField(
                  controller: _search,
                  focusNode: _searchFocus,
                  onChanged: (String value) => setState(() => _query = value),
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: InputDecoration(
                    hintText: '搜索会话、文件或内容',
                    hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: WispColors.quaternaryText(context),
                        ),
                    prefixIcon: Icon(
                      WispIcons.magnifyingGlass,
                      size: 16,
                      color: WispColors.tertiaryText(context),
                    ),
                    prefixIconConstraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    isDense: true,
                    filled: true,
                    fillColor: WispColors.surface(context),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: WispColors.border(context)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: WispColors.border(context)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: WispColors.accent(context)),
                    ),
                  ),
                ),
              ),
            ),
            // 标题 + 搜索合成一条「栏头带」，下面压一条发丝线：
            // 这是列表唯一的横向基准，行才不是浮在无边界的白面上。
            Container(height: 1, color: WispColors.line(context)),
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
                      padding: EdgeInsets.only(bottom: fullWidth ? 16 : 12),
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

  // 分组头 = 一条横向基准线 + 一档更重的字。它是列表里唯一的水平结构，
  // 12/500/45% 那种半透明小字会被读成禁用态，撑不住分区。
  Widget _section(BuildContext context, String title, int count) => Container(
        margin: const EdgeInsets.only(top: 12, left: 8, right: 8),
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: WispColors.line(context).withValues(alpha: 0.9),
            ),
          ),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  height: 18 / 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                  color: WispColors.secondaryText(context),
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

  /// 行与行之间留 1px 发丝线：Ant 的 List 用分隔线读行，光靠留白
  /// 会让 56 高的行在白色列里连成一片。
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
        out.add(Divider(
          height: 1,
          thickness: 1,
          color: WispColors.line(context).withValues(alpha: 0.7),
        ));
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
            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: widget.selected
                  ? WispColors.selection(context)
                  : (_hover ? WispColors.hover(context) : Colors.transparent),
              borderRadius: BorderRadius.circular(6),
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
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -0.2,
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
                                    fontWeight: FontWeight.w400,
                                    color: WispColors.secondaryText(context)
                                        .withValues(alpha: 0.65),
                                  ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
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
                // 选中态的 2px 竖向色标：淡底 + 主色字在浅灰列里对比不够，
                // 一条硬边是整列唯一的竖直线索。必须画在内容之后、并挪到
                // 内距里（left: -8）——画在内容之前会被头像方块盖住中间一段，
                // 只剩上下两截，看着像像素错位而不是选中标记。
                if (widget.selected)
                  Positioned(
                    left: -8,
                    top: 12,
                    bottom: 12,
                    child: Container(
                      width: 2,
                      decoration: BoxDecoration(
                        color: WispColors.accent(context),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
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
        width: 44,
        height: 44,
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
