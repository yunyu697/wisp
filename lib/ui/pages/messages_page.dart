import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/utils/format.dart';
import '../../models/contact.dart';
import '../../models/device.dart';
import '../../models/message.dart';
import '../../models/transfer.dart';
import '../../state/app_state.dart';
import '../responsive.dart';
import '../widgets/contact_inspector.dart';
import '../widgets/device_sheets.dart';
import '../widgets/device_tile.dart';
import '../widgets/drop_target.dart';
import '../widgets/empty_state.dart';
import '../widgets/gradient_button.dart';
import '../widgets/transfer_banner.dart';
import '../widgets/wisp_card.dart';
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

/// 消息页：会话列表。
///
/// 形态照着 IM 来——每行一台设备，右边是最后一条消息和时间，未读挂角标。
/// 和「记录」页的区别要一眼看出来：这里聊的是话，那里记的是文件。
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key});

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  /// 分栏主场里当前选中的会话。null = 中栏显示空态。
  /// 每次重新选中都用 ValueKey 重建 ChatPage，回到默认折叠。
  String? _selectedKey;
  String _query = '';

  /// 已消费过的 openConversationTick，避免同一请求重复选中。
  int _consumedOpenTick = -1;

  /// 联系人页请求打开某台设备的会话：切到对应会话（宽屏选中、窄屏 push）。
  void _consumeOpenRequest(AppState state) {
    final String? key = state.openConversationKey;
    if (key == null || _consumedOpenTick == state.openConversationTick) return;
    final Conversation? conversation = state.conversationOf(key);
    // 会话还没建好（对端刚上线、联系人簿刚补）时**不要**把 tick 标记成
    // 已消费：留到下一次 notify 再试，否则这个请求会被永久吞掉。
    if (conversation == null) return;
    _consumedOpenTick = state.openConversationTick;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openChat(context, state, conversation);
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    _consumeOpenRequest(state);
    // 桌面 / 横屏够宽：会话列表常驻，点会话只换右侧（微信式操作逻辑）。
    // 竖屏与窄窗口才走单栏列表 + push 全屏聊天页（设计稿 04）。
    if (isConversationSplitLayout(context)) return _splitView(context, state);
    final List<Conversation> conversations = state.conversations;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('会话', style: Theme.of(context).textTheme.displayLarge),
                      const SizedBox(height: 4),
                      Text(
                        conversations.isEmpty
                            ? '和附近的设备说句话'
                            : '共 ${conversations.length} 个会话',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _pickDevice(context, state),
                  icon: const Icon(Icons.add_comment_outlined, size: 16),
                  label: const Text('新消息', style: TextStyle(fontSize: 14)),
                  style: TextButton.styleFrom(
                    foregroundColor: WispColors.accent(context),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (conversations.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.chat_bubble_rounded,
              title: '还没有会话',
              subtitle: '点右上角「新消息」，选一台附近的设备，\n'
                  '把剪贴板里的一段话直接发过去——不用存成文件。',
              action: GradientTextAction(
                label: '选择设备',
                onTap: () => _pickDevice(context, state),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
            sliver: SliverList.builder(
              itemCount: conversations.length,
              itemBuilder: (BuildContext context, int index) {
                final Conversation conversation = conversations[index];
                final WispDevice? device = state.deviceForConversation(conversation);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: StaggeredItem(
                    index: index,
                    child: WispDropTarget(
                      peerKey: conversation.peerKey,
                      child: _ConversationTile(
                        conversation: conversation,
                        kind: device?.kind ?? DeviceKind.unknown,
                        online: device != null,
                        live: state.liveSessionFor(conversation.peerKey),
                        onTap: () => _openChat(context, state, conversation),
                        onLongPress: () =>
                            _confirmDelete(context, state, conversation),
                        onSecondaryTapDown: (TapDownDetails d) =>
                            _rowMenu(context, state, conversation, d.globalPosition),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  /// 分栏主场：左「会话列表」常驻 + 中「消息流」；够宽时右侧再挂身份卡栏。
  /// 点会话只改 [_selectedKey]，绝不 push 全屏路由——否则侧边导航和会话
  /// 列表会一起消失，就不是聊天软件的操作逻辑了。
  Widget _splitView(BuildContext context, AppState state) {
    final String query = _query.trim().toLowerCase();
    // 搜索框写着"联系人、文件或内容"，就得真的都搜：别名、会话里任意一条
    // 消息的正文、任意附件名。早期只匹配别名和最后一条预览，用户搜三天前
    // 说过的词永远搜不到。
    final List<Conversation> all = state.conversations
        .where((Conversation c) => _matchesQuery(c, query))
        .toList();

    final List<Conversation> kept = <Conversation>[];
    final List<Conversation> unkept = <Conversation>[];
    final List<Conversation> archived = <Conversation>[];
    for (final Conversation conversation in all) {
      final Contact? contact = state.contactOf(conversation.peerKey);
      // 分组只回答一个问题：用户有没有"保留"这台设备。
      // 「未保留」不等于「没有身份」：有过往来的设备都在联系人簿里，
      // 只是用户还没点「保留为联系人」。以前这里用 contact == null 判临时，
      // 而发现即入簿，于是「未保留」组恒空、临时设备被摆进「最近会话」，
      // 右栏却写「临时会话」——同一屏两处互否。
      if (contact != null && contact.isArchived) {
        archived.add(conversation);
      } else if (contact != null && (contact.pinned || contact.isKept)) {
        kept.add(conversation);
      } else {
        unkept.add(conversation);
      }
    }
    // 保留组里置顶的排前面；两组内部保持 conversations 的时间倒序
    //（all 已经按 lastTime 排好，这里只做稳定分组，不再排序）。
    final List<Conversation> pinnedFirst = kept
        .where((Conversation c) => state.contactOf(c.peerKey)?.pinned ?? false)
        .toList();
    final List<Conversation> keptRest = kept
        .where((Conversation c) => !(state.contactOf(c.peerKey)?.pinned ?? false))
        .toList();

    // 桌面窗口窄于 900 时列表收窄，但**不消失**：侧边导航 + 会话列表 +
    // 消息流三块始终在屏上，这才符合聊天软件的操作逻辑。
    final double availableWidth = MediaQuery.sizeOf(context).width;
    final double listWidth = availableWidth >= 900
        ? 300
        : (availableWidth >= 700 ? 250 : 190);

    return Row(
      // 右栏是 SingleChildScrollView，默认只按内容高度撑开，Row 会把这根
      // 短柱子垂直居中，导致身份卡底色上下各露一大截空白。整行拉伸后
      // 各栏都吃到同样的高度，左栏的 Expanded 列表也照样有界。
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          width: listWidth,
          child: Container(
            decoration: BoxDecoration(
              color: WispColors.surface(context),
              border: Border(right: BorderSide(color: WispColors.line(context))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text('会话',
                            style: Theme.of(context).textTheme.headlineSmall),
                      ),
                      TextButton.icon(
                        onPressed: () => _pickDevice(context, state),
                        icon: const Icon(Icons.add_comment_outlined, size: 15),
                        label: const Text('新消息', style: TextStyle(fontSize: 12)),
                        style: TextButton.styleFrom(
                          foregroundColor: WispColors.accent(context),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: TextField(
                    onChanged: (String value) => setState(() => _query = value),
                    style: const TextStyle(fontSize: 12),
                    decoration: InputDecoration(
                      hintText: '搜索联系人、文件或内容',
                      hintStyle: TextStyle(
                          fontSize: 12,
                          color: WispColors.secondaryText(context)),
                      prefixIcon: Icon(Icons.search_rounded,
                          size: 18, color: WispColors.secondaryText(context)),
                      isDense: true,
                      filled: true,
                      fillColor: WispColors.surfaceAlt(context),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: all.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Text(
                              '还没有会话。点「新消息」选一台附近的设备，文字、图片、文件都会留在这里。',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12,
                                  height: 1.5,
                                  color: WispColors.secondaryText(context)),
                            ),
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                          children: <Widget>[
                            if (kept.isNotEmpty) ...<Widget>[
                              _section(context, '保留', '${kept.length}'),
                              ...pinnedFirst
                                  .map((Conversation c) => _row(context, state, c)),
                              ...keptRest
                                  .map((Conversation c) => _row(context, state, c)),
                            ],
                            if (unkept.isNotEmpty) ...<Widget>[
                              _section(context, '未保留', '${unkept.length}'),
                              ...unkept.map((Conversation c) => _row(context, state, c)),
                            ],
                            if (archived.isNotEmpty) ...<Widget>[
                              _section(context, '已归档', '${archived.length}'),
                              ...archived.map((Conversation c) =>
                                  _row(context, state, c, faint: true)),
                            ],
                          ],
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                  child: Text(
                    '换一个局域网，这些聊天记录仍在。没保留的设备放在「未保留」，'
                    '归档只收起列表，记录一条不删。',
                    style: TextStyle(
                        fontSize: 10.5,
                        height: 1.5,
                        color: WispColors.secondaryText(context)),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: _thread(context, state)),
        // 身份卡栏只在真正的宽桌面窗口常驻；中等窗口先保证「列表 + 聊天」
        // 两栏够用，跟微信窄窗口收起详情面板是一个道理。
        if (_selectedKey != null && isThreeColumnLayout(context))
          SizedBox(
            width: 268,
            child: Container(
              decoration: BoxDecoration(
                color: WispColors.surfaceAlt(context).withValues(alpha: 0.35),
                border: Border(left: BorderSide(color: WispColors.line(context))),
              ),
              child: ContactInspector(peerKey: _selectedKey!),
            ),
          ),
      ],
    );
  }

  Widget _section(BuildContext context, String title, String trailing) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(title,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: WispColors.secondaryText(context))),
            ),
            Text(trailing,
                style: TextStyle(
                    fontSize: 10.5,
                    color: WispColors.secondaryText(context).withValues(alpha: 0.8))),
          ],
        ),
      );

  Widget _row(BuildContext context, AppState state, Conversation conversation,
      {bool faint = false}) {
    final WispDevice? device = state.deviceForConversation(conversation);
    final bool selected = _selectedKey == conversation.peerKey;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: selected
            ? WispColors.accent(context).withValues(alpha: 0.10)
            : null,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Opacity(
        opacity: faint ? 0.82 : 1,
        child: WispDropTarget(
          peerKey: conversation.peerKey,
          child: _ConversationTile(
            conversation: conversation,
            kind: device?.kind ?? DeviceKind.unknown,
            online: device != null,
            live: state.liveSessionFor(conversation.peerKey),
            onTap: () => _openChat(context, state, conversation),
            onLongPress: () => _confirmDelete(context, state, conversation),
            onSecondaryTapDown: (TapDownDetails d) =>
                _rowMenu(context, state, conversation, d.globalPosition),
          ),
        ),
      ),
    );
  }

  Widget _thread(BuildContext context, AppState state) {
    final String? key = _selectedKey;
    if (key == null || state.conversationOf(key) == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.forum_outlined,
                size: 38,
                color: WispColors.secondaryText(context).withValues(alpha: 0.5)),
            const SizedBox(height: 12),
            Text('选一个会话开始',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text('文字、图片、文件都在同一条会话里',
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );
    }
    return ChatPage(
      // peerKey 变化时强制重建 State：展开态、输入框都不串场。
      key: ValueKey<String>(key),
      peerKey: key,
      embedded: true,
      onClose: () => setState(() => _selectedKey = null),
    );
  }

  void _openChat(BuildContext context, AppState state, Conversation conversation) {
    final WispDevice? device = state.deviceForConversation(conversation);
    // 设备不在线也允许进去看历史，只是发不出去——这比"点不动"更好理解。
    state.openChat(
      device ??
          WispDevice(
            alias: conversation.peerAlias,
            ip: conversation.peerIp,
            fingerprint: conversation.peerKey,
          ),
    );
    // 分栏主场：只换右侧聊天区，会话列表与侧边导航保持原位。
    // 手机 / 窄窗口才 push 全屏聊天页，靠顶部返回键回列表。
    if (isConversationSplitLayout(context)) {
      setState(() => _selectedKey = conversation.peerKey);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext _) => ChatPage(peerKey: conversation.peerKey),
      ),
    );
  }

  Future<void> _pickDevice(BuildContext context, AppState state) async {
    final AppState current = state;
    final WispDevice? picked = await showModalBottomSheet<WispDevice>(
      context: context,
      backgroundColor: WispColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) => _DevicePicker(state: current),
    );
    if (picked == null || !context.mounted) return;
    current.openChat(picked);
    if (isConversationSplitLayout(context)) {
      setState(() => _selectedKey = picked.key);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext _) => ChatPage(peerKey: picked.key),
      ),
    );
  }

  /// 桌面右键菜单。以前会话行的次级动作只有长按，鼠标用户根本发现不了；
  /// 右键是桌面聊天软件的通用约定，菜单里放"打开 / 删除"两件事。
  Future<void> _rowMenu(
    BuildContext context,
    AppState state,
    Conversation conversation,
    Offset globalPosition,
  ) async {
    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final String? action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: const <PopupMenuEntry<String>>[
        PopupMenuItem<String>(value: 'open', child: Text('打开会话')),
        PopupMenuItem<String>(value: 'delete', child: Text('删除会话')),
      ],
    );
    if (action == null || !context.mounted) return;
    if (action == 'open') {
      _openChat(context, state, conversation);
    } else {
      _confirmDelete(context, state, conversation);
    }
  }

  void _confirmDelete(BuildContext context, AppState state, Conversation conversation) {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: WispColors.surface(dialogContext),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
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

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.kind,
    required this.online,
    this.live,
    required this.onTap,
    required this.onLongPress,
    this.onSecondaryTapDown,
  });

  final Conversation conversation;
  final DeviceKind kind;
  final bool online;

  /// 这台对端身上正在跑的传输；非空时副标题换成进度。
  final TransferSession? live;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  /// 桌面右键：拿到落点，菜单就开在指针处。
  final ValueChanged<TapDownDetails>? onSecondaryTapDown;

  @override
  Widget build(BuildContext context) {
    final ChatMessage? last = conversation.last;
    final bool failed = last?.failed ?? false;
    // 字段不能做类型提升，先取到本地变量。
    final TransferSession? liveSession = live;
    return GestureDetector(
      onLongPress: onLongPress,
      onSecondaryTapDown: onSecondaryTapDown,
      child: WispCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        radius: 20,
        onTap: onTap,
        child: Row(
          children: <Widget>[
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                DeviceAvatar(kind: kind, size: 44),
                if (online)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: WispColors.success,
                        shape: BoxShape.circle,
                        border: Border.all(color: WispColors.surface(context), width: 2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    conversation.peerAlias,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    liveSession == null
                        ? conversation.preview
                        : (transferProgressLine(liveSession) ?? conversation.preview),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: liveSession != null
                              ? (liveSession.direction == TransferDirection.outgoing
                                  ? WispColors.teal
                                  : WispColors.success)
                              : (failed
                                  ? WispColors.danger
                                  : WispColors.secondaryText(context)),
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  last == null ? '' : Format.relative(last.time),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 5),
                if (conversation.unread > 0)
                  Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: WispColors.danger,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      conversation.unread > 99 ? '99+' : '${conversation.unread}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        height: 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 18),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 选一台设备开始新会话。
///
/// 文字/剪贴板消息走官方 LocalSend 的 preview 通道，对所有设备都可用——
/// 不再按 messageCapable 置灰或隐藏任何一台设备。
class _DevicePicker extends StatelessWidget {
  const _DevicePicker({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final List<WispDevice> devices = state.devices;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: WispColors.line(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text('选择设备', style: Theme.of(context).textTheme.titleMedium),
                  ),
                  Text(
                    devices.isEmpty ? '附近没有设备' : '${devices.length} 台在线',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Flexible(
              child: devices.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Text(
                            '附近暂时没有设备。\n确认双方在同一网络、都开着 Wisp，\n'
                            '或者直接输入对方 IP 连接。',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13),
                          ),
                          const SizedBox(height: 14),
                          GhostButton(
                            label: '手动输入 IP 连接',
                            icon: Icons.link_rounded,
                            onPressed: () => showManualConnect(context, state),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: devices.length,
                      itemBuilder: (BuildContext context, int index) {
                        final WispDevice device = devices[index];
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          leading: DeviceAvatar(kind: device.kind, size: 38),
                          title: Text(device.alias),
                          subtitle: Text(
                            '${device.modelLabel} · ${device.ip}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          onLongPress: () => showDeviceSheet(context, state, device),
                          onTap: () => Navigator.of(context).pop(device),
                        );
                      },
                    ),
            ),
            if (devices.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: GhostButton(
                        label: '手动输入 IP 连接',
                        icon: Icons.link_rounded,
                        onPressed: () => showManualConnect(context, state),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 空态里的文字按钮（避免为了一个按钮引入整套 GradientButton 的高度）。
class GradientTextAction extends StatelessWidget {
  const GradientTextAction({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: WispColors.accent(context),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}
