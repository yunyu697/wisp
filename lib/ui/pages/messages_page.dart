import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_theme.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/design/wisp_tokens.dart';
import '../../core/hotkeys.dart';
import '../../core/ime_text.dart';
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

/// 会话是否命中搜索词：别名、未发出的草稿、会话内任意消息正文、任意附件名都算。
///
/// 草稿也算，是因为草稿在列表上已经显示成摘要——搜得到的东西必须能搜到，
/// 否则用户眼看着行里写着这段字，搜它却「没有匹配的会话」。
///
/// [query] 必须已经 `trim().toLowerCase()`。
bool _matchesQuery(Conversation conversation, String query, String draft) {
  if (query.isEmpty) return true;
  if (conversation.peerAlias.toLowerCase().contains(query)) return true;
  if (draft.toLowerCase().contains(query)) return true;
  for (final ChatMessage message in conversation.messages) {
    if (message.text.toLowerCase().contains(query)) return true;
    for (final ChatAttachment attachment in message.attachments) {
      if (attachment.name.toLowerCase().contains(query)) return true;
    }
  }
  return false;
}

/// 一次搜索在某个会话里命中了什么：命中几条、最近那条命中的摘录。
///
/// 列表上只显示摘录，不显示「命中了 3 条第 2 条」之类的索引——用户点进来
/// 是想看那句话，不是想先读一份清单。
class _SearchHit {
  const _SearchHit({required this.count, required this.snippet});

  final int count;
  final String snippet;
}

/// 统计 [conversation] 里命中的消息（正文与附件名），取时间上最后一条做摘录。
///
/// 只有别名/草稿命中、消息一条都没命中时返回 null——这时列表照旧显示摘要，
/// 点进去也不会带搜索词（带进去只会看到「没有找到」的空态）。
_SearchHit? _searchHit(Conversation conversation, String query) {
  if (query.isEmpty) return null;
  ChatMessage? latest;
  int count = 0;
  for (final ChatMessage message in conversation.messages) {
    final bool hit = message.text.toLowerCase().contains(query) ||
        message.attachments.any(
          (ChatAttachment attachment) =>
              attachment.name.toLowerCase().contains(query),
        );
    if (!hit) continue;
    count++;
    if (latest == null || message.time.isAfter(latest.time)) latest = message;
  }
  if (latest == null) return null;
  return _SearchHit(count: count, snippet: _hitSnippet(latest, query));
}

/// 把一条消息压成一行能放的摘录：折掉换行、以命中词为中心切前后各一段。
///
/// 前后各截一段而不是从头截，是因为命中词可能在长消息的尾巴上——
/// 从头截出来的那一行里根本没有用户搜的字。
String _hitSnippet(ChatMessage message, String query) {
  final String flat = message.text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final String base = flat.isNotEmpty
      ? flat
      : (message.attachments.isEmpty ? '' : message.attachments.first.name);
  if (base.isEmpty) return '';
  final int at = base.toLowerCase().indexOf(query);
  if (at < 0) return base.length <= 24 ? base : '${base.substring(0, 24)}…';
  const int before = 6;
  final int start = at - before < 0 ? 0 : at - before;
  final int end = (at + query.length + 14).clamp(0, base.length);
  return '${start > 0 ? '…' : ''}'
      '${base.substring(start, end)}'
      '${end < base.length ? '…' : ''}';
}

/// 会话列的排序口径。稿里只有一行 `Sort by / Newest`，这里把它做成真控件。
enum _ListSort {
  newest('最新'),
  oldest('最早'),
  unread('未读优先');

  const _ListSort(this.label);
  final String label;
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
  /// 从搜索命中点进会话时带过去的搜索词；空串表示正常进入、显示全部消息。
  String _chatQuery = '';

  /// 带着搜索词进会话的次数，只用来让聊天页在同词再点一次时也重新灌词。
  int _chatQueryToken = 0;
  _ListSort _sort = _ListSort.newest;
  final TextEditingController _search = TextEditingController();

  /// 搜索框焦点：和聊天输入框同一套口径，焦点只压深底色、不画描边。
  final FocusNode _searchFocus = FocusNode(debugLabel: 'list-search');

  /// 最近搜索里某一行拿到了键盘焦点。
  ///
  /// 历史块原本只看 `_searchFocus.hasFocus`：焦点一落到词行上，块就消失，
  /// 键盘用户按 Tab 过去的那一刻目标当场蒸发。所以要单独记一笔。
  bool _historyWordFocused = false;

  /// 结果列表自己的滚动位置。搜索框每改一个字都要把它拉回顶部：
  /// 换了词却停在上一轮的滚动位置上，用户看到的是"结果中间某一段"。
  final ScrollController _listScroll = ScrollController();

  /// 行自己的焦点节点由这一层持有：会话页里按 Esc 退出来时，要能把焦点
  /// 精确还给「刚才那一行」，而行自己建的节点外面摸不到。
  final Map<String, FocusNode> _rowFocus = <String, FocusNode>{};

  FocusNode _rowNodeFor(String peerKey) => _rowFocus.putIfAbsent(
        peerKey,
        () => FocusNode(debugLabel: 'conversation-row'),
      );

  /// 从会话退回来：焦点回到当前选中的那行（行没建出来时静默失败）。
  void _focusSelectedRow() {
    final String? key = _selectedKey;
    if (key == null) return;
    _rowNodeFor(key).requestFocus();
  }
  int _consumedOpenTick = -1;

  /// 当前屏幕上按顺序排列的结果行（回车打开第一条用）。
  List<Conversation> _visibleRows = <Conversation>[];

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onFocusChanged);
  }

  /// 本页是否已把 `Ctrl/Cmd+F` 的落点登记给 [WispFind]。
  bool _findRegistered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 只有真的在屏上才接这个快捷键：被壳 Offstage 的页还拿着落点的话，
    // 用户在别的标签页按 Ctrl+F，焦点会被塞进看不见的列表搜索框。
    final bool onScreen = TickerMode.valuesOf(context).enabled;
    if (onScreen == _findRegistered) return;
    _findRegistered = onScreen;
    if (onScreen) {
      WispFind.register(this, _focusListSearch, priority: 10);
    } else {
      WispFind.unregister(this);
    }
  }

  /// 列表上的 `Ctrl/Cmd+F`：光标直接落到搜索框。
  ///
  /// 列表的搜索框一直摊在顶上，没有「展开/收起」这一步，所以这里只做一件事——
  /// 把光标送进去，用户接着敲字就是搜索。
  void _focusListSearch() {
    if (!mounted) return;
    _searchFocus.requestFocus();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WispFind.unregister(this);
    _search.dispose();
    _searchFocus.dispose();
    _listScroll.dispose();
    for (final FocusNode node in _rowFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// 换词：同时把列表拉回顶部。放在帧后跳，避免在 build 期间动滚动位置。
  ///
  /// 搜索词只取"已上屏"的部分：拼音还在拼的时候整串是 `baobiao` 这种中间态，
  /// 拿它去筛等于每敲一个字母都换一次词，列表会一路闪「没有匹配的会话」。
  void _setQuery(String value) {
    final String committed = committedText(_search.value);
    if (committed == _query) return;
    setState(() => _query = committed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_listScroll.hasClients) _listScroll.jumpTo(0);
    });
  }

  void _clearSearch() {
    _search.clear();
    _setQuery('');
  }

  /// 搜索框里的按键：Esc 先清词、词已空则退出搜索。
  ///
  /// 两种"退出"刻意分开：清词之后大多还想换个词接着搜，
  /// 所以焦点不跟着走；词本来就是空的，Esc 的意思才是"不搜了"。
  KeyEventResult _onSearchFieldKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (_query.trim().isNotEmpty || _search.text.isNotEmpty) {
      _clearSearch();
    } else {
      _searchFocus.unfocus();
    }
    return KeyEventResult.handled;
  }

  /// 搜索框回车：记进「最近搜索」，并直接打开第一条结果。
  void _submitSearch(AppState state) {
    final String word = _query.trim();
    if (word.isEmpty) return;
    state.rememberSearch(word);
    if (_visibleRows.isEmpty) return;
    _openChat(state, _visibleRows.first, initialQuery: word);
  }

  /// 最近搜索：只在搜索框聚焦、还没敲字、且有历史时出现。
  ///
  /// 做成内联块而不是浮层：这一栏本来就窄（337），浮层要点外部才收、
  /// 还要处理滚动裁切；内联只在"用户正准备搜"的那一下占位，风险最低。
  Widget _searchHistoryBlock(BuildContext context, AppState state) {
    final List<String> words = state.searchHistory.take(5).toList();
    final TextStyle label = TextStyle(
      fontSize: 12,
      height: 16 / 12,
      color: WispColors.tertiaryText(context),
    );
    return Padding(
      padding: const EdgeInsets.only(left: 21, right: 25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text('最近搜索', style: label),
              const Spacer(),
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: state.clearSearchHistory,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text('清除', style: label),
                ),
              ),
            ],
          ),
          for (final String word in words)
            _RecentWord(
              key: ValueKey<String>('history-word-$word'),
              word: word,
              onTap: () {
                _search.text = word;
                _search.selection =
                    TextSelection.collapsed(offset: word.length);
                _setQuery(word);
              },
              // 删完把焦点还给搜索框：块要靠这里有焦点才站得住，
              // 而且刚删完通常还想接着搜下一个词。
              onRemove: () {
                state.removeSearch(word);
                _searchFocus.requestFocus();
              },
              onEscape: _searchFocus.requestFocus,
              onFocusChange: (bool value) {
                if (value != _historyWordFocused) {
                  setState(() => _historyWordFocused = value);
                }
              },
            ),
        ],
      ),
    );
  }

  /// 排序行（稿：`Sort by` 12px 65% 在 x=33、`Newest` 14px #2D9CDB 在 x=77）。
  /// 稿里它是静态的，这里做成可选的真控件——一个不能点的「Newest」就是假 UI。
  ///
  /// 行高就是命中区：稿的 16 只够放字，点起来细如发丝（实测 43.5×16）。
  /// 桌面提到 24、触屏 32（DPP §7.4 命中区下限），字仍居中，视觉上不多一块。
  Widget _sortRow(BuildContext context) {
    final Color link = WispColors.link(context);
    final double rowHeight = isWideLayout(context) ? 24 : 32;
    return Padding(
      padding: const EdgeInsets.only(left: 33, right: 25),
      child: SizedBox(
        height: rowHeight,
        child: Row(
          children: <Widget>[
            Text(
              '排序',
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                color: WispColors.secondaryText(context),
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<_ListSort>(
              tooltip: '排序方式',
              position: PopupMenuPosition.under,
              padding: EdgeInsets.zero,
              color: WispColors.surface(context),
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              onSelected: (_ListSort value) => setState(() => _sort = value),
              itemBuilder: (BuildContext _) => <PopupMenuEntry<_ListSort>>[
                for (final _ListSort option in _ListSort.values)
                  PopupMenuItem<_ListSort>(
                    value: option,
                    child: Text(option.label),
                  ),
              ],
              child: SizedBox(
                height: rowHeight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      _sort.label,
                      style: TextStyle(
                        fontSize: 14,
                        height: 16 / 14,
                        color: link,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Icon(WispIcons.caretDown, size: 8, color: link),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Conversation> _sorted(List<Conversation> list) {
    final List<Conversation> out = List<Conversation>.of(list);
    DateTime at(Conversation c) => c.last?.time ?? DateTime.fromMillisecondsSinceEpoch(0);
    out.sort((Conversation a, Conversation b) {
      switch (_sort) {
        case _ListSort.newest:
          return at(b).compareTo(at(a));
        case _ListSort.oldest:
          return at(a).compareTo(at(b));
        case _ListSort.unread:
          final int byUnread = b.unread.compareTo(a.unread);
          return byUnread != 0 ? byUnread : at(b).compareTo(at(a));
      }
    });
    return out;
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
        initialQuery: _chatQuery,
        queryToken: _chatQueryToken,
        onClose: _leaveMobileChat,
        // 单栏窄窗口没有「列表那一行」可回，Esc 就是返回列表。
        onEscape: _leaveMobileChat,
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
        .where((Conversation c) =>
            _matchesQuery(c, query, state.draftOf(c.peerKey)))
        .toList();
    final List<Conversation> kept = <Conversation>[];
    final List<Conversation> unkept = <Conversation>[];
    final List<Conversation> archived = <Conversation>[];
    for (final Conversation conversation in _sorted(all)) {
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
        .where((Conversation c) =>
            _matchesQuery(c, query, state.draftOf(c.peerKey)))
        .toList();
    final List<Conversation> kept = <Conversation>[];
    final List<Conversation> unkept = <Conversation>[];
    final List<Conversation> archived = <Conversation>[];
    for (final Conversation conversation in _sorted(all)) {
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
    // 记住屏幕上这一批（显示顺序）：搜索框回车要能打开第一条。
    _visibleRows = <Conversation>[...kept, ...unkept, ...archived];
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
        // Tab 的先后由这里说了算：新增(0) → 搜索框(1) → 行(2,3,…)。
        // 不排序的话，键盘用户从搜索框按一下 Tab 会先落到标题行那个「+」，
        // 第二下才进列表——列表才是他要去的地方。
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // 稿：列内上边 27，标题 23 Bold（`Messages` 116×16，左 19），
            // 标题下 18 是搜索框 291×36，再下 11 是排序行 16，再下 18 是首行。
            SizedBox(
              height: isWideLayout(context) ? AntMetrics.listPadTop : 18,
            ),
            SizedBox(
              height: 16,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Positioned(
                    left: isWideLayout(context) ? 19 : 16,
                    right: 60,
                    child: Text(
                      '会话',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                        height: 16 / 23,
                        letterSpacing: 0,
                        color: WispColors.text(context),
                      ),
                    ),
                  ),
                  // 稿里没有「新会话」钮；入口不能丢，收到标题行右端、
                  // 静止只留 65% 的字形（见 design/DEVIATIONS.md D7）。
                  Positioned(
                    right: isWideLayout(context) ? 17 : 8,
                    top: -4,
                    child: Tooltip(
                      message: '新消息',
                      child: FocusTraversalOrder(
                        // 排 0：Tab 从搜索框往前退才轮到它，往后直接进列表。
                        order: const NumericFocusOrder(0),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => _pickDevice(context, state),
                          child: SizedBox(
                            // 桌面 24 够用；触屏 24 是「手指点不准」的典型尺寸，
                            // 单独抬到 32（WA-25），图标本身不变。
                            width: isWideLayout(context) ? 24 : 32,
                            height: isWideLayout(context) ? 24 : 32,
                            child: Icon(
                              WispIcons.plus,
                              size: 16,
                              color: WispColors.secondaryText(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AntMetrics.listTitleToSearch),
            Padding(
              padding: const EdgeInsets.only(left: 21, right: 25),
              child: SizedBox(
                // 稿 `Frame 2`：291×36、r12、填 #EEEEEE、无描边；
                // 图标 10 在 +12/+13（#676767），占位文字 14 在 +38。
                height: AntMetrics.listSearch,
                child: Focus(
                  // 搜索框自己不处理 Esc，按键会冒到这一层。
                  // 这层只为冒泡存在：能拿焦点的话，Tab 会在搜索框后面多停
                  // 一格看不见的空位。
                  canRequestFocus: false,
                  skipTraversal: true,
                  onKeyEvent: _onSearchFieldKey,
                  child: FocusTraversalOrder(
                    order: const NumericFocusOrder(1),
                    child: DecoratedBox(
                    key: const ValueKey<String>('list-search-box'),
                    decoration: BoxDecoration(
                      color: _searchFocus.hasFocus
                          ? WispColors.fieldFocused(context)
                          : WispColors.field(context),
                      borderRadius: BorderRadius.circular(AntMetrics.radius),
                    ),
                    child: Stack(
                      children: <Widget>[
                        const Positioned(
                          left: 12,
                          top: 13,
                          child: Icon(
                            WispIcons.magnifyingGlass,
                            size: 10,
                            color: Color(0xFF676767),
                          ),
                        ),
                        Positioned.fill(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 38, right: 12),
                            child: Center(
                              child: TextField(
                                controller: _search,
                                focusNode: _searchFocus,
                                onChanged: _setQuery,
                                // 回车 = 记进「最近搜索」并直接打开第一条结果：
                                // 键盘用户不该还得放下手去点那一行。
                                onSubmitted: (String _) => _submitSearch(state),
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 17 / 14,
                                  color: WispColors.text(context),
                                ),
                                decoration: wispBorderlessInput(InputDecoration(
                                  isCollapsed: true,
                                  // 主题里 filled=true 会把这一格刷成白底，
                                  // 盖掉稿 `Frame 2` 的 #EEEEEE 圆角框；这里必须关掉。
                                  filled: false,
                                  border: InputBorder.none,
                                  hintText: '搜索会话、文件或内容',
                                  hintStyle: TextStyle(
                                    fontSize: 14,
                                    height: 17 / 14,
                                    color: WispColors.tertiaryText(context),
                                  ),
                                )),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                ),
              ),
            ),
            const SizedBox(height: AntMetrics.listSearchToSort),
            if ((_searchFocus.hasFocus || _historyWordFocused) &&
                _query.trim().isEmpty &&
                state.searchHistory.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              _searchHistoryBlock(context, state),
              const SizedBox(height: 4),
            ],
            _sortRow(context),
            const SizedBox(height: 18),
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
                      controller: _listScroll,
                      // 稿里列表是一条连续的流：`Frame 9` 直接从 y=142 起排，
                      // 没有任何分组标题。分组只体现在行的明暗上，不再插标题行。
                      padding: const EdgeInsets.only(bottom: 16),
                      children: <Widget>[
                        ..._rows(context, state, kept, rowHeight, startOrder: 2),
                        ..._rows(context, state, unkept, rowHeight,
                            startOrder: 2 + kept.length),
                        ..._rows(context, state, archived, rowHeight,
                            startOrder: 2 + kept.length + unkept.length,
                            faint: true),
                      ],
                    ),
            ),
          ],
          ),
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    AppState state,
    Conversation conversation,
    double rowHeight, {
    bool faint = false,
    int order = 2,
  }) {
    final WispDevice? device = state.deviceForConversation(conversation);
    final Contact? contact = state.contactOf(conversation.peerKey);
    final bool selected = _selectedKey == conversation.peerKey;
    final _SearchHit? hit = _searchHit(conversation, _query.trim().toLowerCase());
    return FocusTraversalOrder(
      order: NumericFocusOrder(order.toDouble()),
      child: Opacity(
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
          draft: state.draftOf(conversation.peerKey),
          hitSnippet: hit?.snippet ?? '',
          hitCount: hit?.count ?? 0,
          focusNode: _rowNodeFor(conversation.peerKey),
          onTap: () => _openChat(
            state,
            conversation,
            initialQuery: hit == null ? '' : _query.trim(),
          ),
          onMenu: (Offset global) =>
              _rowMenu(context, state, conversation, global),
          onKey: (FocusNode node, KeyEvent event) =>
              _rowKey(node, event, () => _openChat(
                    state,
                    conversation,
                    initialQuery: hit == null ? '' : _query.trim(),
                  )),
        ),
        ),
      ),
    );
  }

  /// 行上的按键：↑/↓ 在结果间走、Enter 打开、Esc 回搜索框。
  ///
  /// 只用 `nextFocus/previousFocus`，不自造索引：行的上下顺序就是构建
  /// 顺序（置顶 → 保留 → 未保留 → 已归档），焦点遍历链和眼睛看到的顺序
  /// 一致，另存一份索引只会多一个不同步的地方。
  KeyEventResult _rowKey(
    FocusNode node,
    KeyEvent event,
    VoidCallback open,
  ) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final LogicalKeyboardKey key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      open();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      node.nextFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      node.previousFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _searchFocus.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// 行与行之间留 16 的空档：对照稿的列表没有分隔线，行距本身就是分隔。
  List<Widget> _rows(
    BuildContext context,
    AppState state,
    List<Conversation> items,
    double height, {
    bool faint = false,
    int startOrder = 2,
  }) {
    final List<Widget> out = <Widget>[];
    for (int i = 0; i < items.length; i++) {
      out.add(_row(context, state, items[i], height,
          faint: faint, order: startOrder + i));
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
      initialQuery: _chatQuery,
      queryToken: _chatQueryToken,
      onClose: () => setState(() {
        _selectedKey = null;
        _chatQuery = '';
      }),
      onEscape: _focusSelectedRow,
    );
  }

  /// 打开会话。[initialQuery] 非空时聊天页会带着这个词进入搜索态，
  /// 只显示命中的那几条——点搜索结果进来第一眼就该看见搜到的那句话。
  void _openChat(
    AppState state,
    Conversation conversation, {
    String initialQuery = '',
  }) {
    // 点搜索结果进会话 = 这个词真的用上了，记进「最近搜索」。
    if (initialQuery.trim().isNotEmpty) state.rememberSearch(initialQuery);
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
      _chatQuery = initialQuery;
      _chatQueryToken++;
    });
    // 点行进入会话时把列表搜索框的焦点收掉：光标留在搜索框里，
    // 用户随后敲的字会继续往搜索词里加，而不是进聊天输入框。
    _searchFocus.unfocus();
  }

  /// 从单栏会话退回列表：清掉选中态，把焦点还给刚才那一行。
  ///
  /// 不给回去的话焦点落在根 scope 上——键盘用户和读屏用户回到列表里等于
  /// 从零开始找，而三栏那边（Esc 退出会话）早就回原行了，两边手感不该不一样。
  /// 行的 FocusNode 由本页持有、按 peerKey 复用，所以这里能精确点名。
  void _leaveMobileChat() {
    final String? last = _selectedKey;
    setState(() {
      _mobileChat = false;
      _selectedKey = null;
      _chatQuery = '';
    });
    if (last == null) return;
    // 列表这一帧才铺出来，焦点得等下一帧再要；行已滚出屏幕时这个节点
    // 没挂在树上，requestFocus 静默无效，正好不用另外处理。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _rowNodeFor(last).requestFocus();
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
      _chatQuery = '';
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
        PopupMenuItem<String>(
          value: 'delete',
          child: Text('删除会话', style: TextStyle(color: WispColors.dangerOf(context))),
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
            child: Text('删除',
                                style: TextStyle(color: WispColors.dangerOf(context))),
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
    this.onKey,
    this.focusNode,
    this.live,
    this.pinned = false,
    this.settled = false,
    this.draft = '',
    this.hitSnippet = '',
    this.hitCount = 0,
  });

  final Conversation conversation;
  final DeviceKind kind;
  final bool online;
  final bool selected;
  final double height;
  final TransferSession? live;
  final bool pinned;
  final bool settled;

  /// 这个会话里还没发出去的输入内容。有草稿时摘要行显示「[草稿] …」，
  /// 让「刚刚写了一半就切走」这件事在列表上看得见，找得回来。
  final String draft;

  /// 搜索命中时该会话里那一句命中的话（已折行、已按命中词截断）。
  /// 非空时摘要行改显示它——行出现在结果里是因为这句话，
  /// 这时再显示「最新一条消息」等于把搜索结果的理由藏起来了。
  final String hitSnippet;

  /// 命中的消息条数，只在无障碍语义里播报，不占行内位置。
  final int hitCount;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;

  /// 行上的键盘：↑/↓ 换行、Enter 打开、Esc 回搜索框。
  final KeyEventResult Function(FocusNode node, KeyEvent event)? onKey;

  /// 外面给的焦点节点：会话页要能把焦点精确还给某一行。
  /// 传了就由外面负责 dispose，这层不再自己建。
  final FocusNode? focusNode;

  @override
  State<ConversationRow> createState() => _ConversationRowState();
}

class _ConversationRowState extends State<ConversationRow> {
  bool _hover = false;
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode(debugLabel: 'conversation-row'));

  @override
  void initState() {
    super.initState();
    // 键盘走到哪一行得有反馈：hasFocus 只在 build 里读，不监听就永远停在初始态。
    _focus.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _ownFocus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ChatMessage? last = widget.conversation.last;
    final bool failed = last?.failed ?? false;
    final TransferSession? live = widget.live;
    final String draft = widget.draft.trim();
    final bool hasDraft = draft.isNotEmpty;
    final String hit = widget.hitSnippet.trim();
    // 摘要行的优先级：传输进度 > 搜索命中 > 草稿 > 最新消息。
    // 命中排在草稿前面，是因为这几行此刻是「搜索结果的解释」，
    // 一行写着草稿却因为消息里有这个词被搜出来，用户会怀疑搜错了。
    final String summary = live != null
        ? (transferProgressLine(live) ?? widget.conversation.preview)
        : (hit.isNotEmpty
            ? hit
            : (hasDraft
                ? '[草稿] $draft'
                : widget.conversation.preview));
    // 失败不能只靠颜色（WA-34 / 探针 J12）：红字与黑字对色觉障碍用户只差
    // 明度，摘要是整行唯一的状态位。沿用草稿行的「[草稿] 」句式，前缀放在
    // 最前面——窄窗里先截消息正文，状态得留住。
    final bool failedRow = failed && live == null && hit.isEmpty && !hasDraft;
    final String summaryText =
        failedRow ? '[发送失败] $summary' : summary;
    final bool active = widget.selected || _hover || _focus.hasFocus;
    // 选中带比行高 18：稿 `Rectangle 11` 337×54 盖住 36 的行，上下各留 9。
    final double bleed = (AntMetrics.listRowSelected - widget.height) / 2;

    final Widget row = Focus(
      focusNode: _focus,
      onKeyEvent: widget.onKey,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onSecondaryTapUp: (TapUpDetails details) =>
              widget.onMenu(details.globalPosition),
          onLongPressStart: (LongPressStartDetails details) =>
              widget.onMenu(details.globalPosition),
          child: SizedBox(
            height: widget.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                // 平带：整列宽（337）、无圆角、无竖标，压在行**背后**，
                // 上下各溢出 9——这正是稿里 337×54 与 36 行高的关系。
                // Stack 的宽度就是整列（行内距在下面的 Padding 里），
                // 所以这里只能是 0/0；写成 ±21/25 会让带子溢进导航轨。
                if (active)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: -bleed,
                    bottom: -bleed,
                    child: ColoredBox(
                      color: widget.selected
                          ? WispColors.selection(context)
                          : WispColors.hover(context),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(
                    left: AntMetrics.listPadLeft,
                    right: 25,
                  ),
                  child: Row(
                    children: <Widget>[
                      Stack(
                        clipBehavior: Clip.none,
                        children: <Widget>[
                          DeviceAvatar(
                            kind: widget.kind,
                            size: AntMetrics.listAvatar,
                            name: widget.conversation.peerAlias,
                          ),
                          // 在线点 9，压在圆内右下并带 1.5 白环——压在牌角上、
                          // 和牌同色时几乎看不见（旧版就是绿点压绿牌）。
                          if (widget.online)
                            Positioned(
                              right: 3,
                              bottom: 3,
                              child: Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: WispColors.accent(context),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: WispColors.surface(context),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          // 稿 `Frame 4` 在行内 +1：名字 143、摘要 161。
                          padding: const EdgeInsets.only(top: 1),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  if (widget.pinned) ...<Widget>[
                                    Icon(
                                      WispIcons.pushPin,
                                      size: 10,
                                      color: WispColors.tertiaryText(context),
                                    ),
                                    const SizedBox(width: 3),
                                  ],
                                  Flexible(
                                    child: Text(
                                      widget.conversation.peerAlias,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      // 稿：名字 14 Medium 85%，选中不改色。
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 16 / 14,
                                        fontWeight: FontWeight.w500,
                                        color: WispColors.text(context),
                                      ),
                                    ),
                                  ),
                                  // 类型后缀：跟名字同一行、紧跟其后，但单独一块。
                                  // 用 Flexible（不是 Expanded）名字：后缀永远留在
                                  // 名字后面，不会被推到行尾去贴着时间；名字太长时
                                  // 只截名字，类型照样看得见。
                                  // height 写死 1.0，否则 12 号的行盒把 36 顶到 37。
                                  Text(
                                    ' · ${widget.kind.label}',
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1,
                                      fontWeight: FontWeight.w400,
                                      color: WispColors.tertiaryText(context),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                summaryText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                // 稿：摘要 14 Regular 45%，与名字同字号，靠字重分。
                                // 草稿比普通摘要重一档：它是"待办"，不是"历史"。
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 16 / 14,
                                  color: live != null
                                      ? WispColors.accent(context)
                                      : (hit.isNotEmpty || hasDraft
                                          ? WispColors.secondaryText(context)
                                          : (failed
                                              ? WispColors.dangerOf(context)
                                              : WispColors
                                                  .tertiaryText(context))),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // 右块：时间 12/16 在顶，勾或未读徽标在其下。
                      //
                      // 不再写死 30 宽——稿里那一格 30 只够放两三个字，
                      // 真实日期「1月1日」在 12 号字下墨迹 44px（实测），
                      // 多出来的部分向左压到名字上。改成按内容自适应、
                      // 最小 30，并在名字与时间之间固定留 12。
                      const SizedBox(width: AntMetrics.listTimeGap),
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: AntMetrics.listTimeColumn,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            if (last != null)
                              Text(
                                Format.listTime(last.time),
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 16 / 12,
                                  color: WispColors.secondaryText(context),
                                ),
                              ),
                            if (widget.conversation.unread > 0)
                              Padding(
                                // 稿 `Frame 18`：14×14，压在第 21 行（时间 16 后 5）。
                                padding: const EdgeInsets.only(top: 5),
                                child: _UnreadDot(
                                  count: widget.conversation.unread,
                                ),
                              )
                            else if (last != null && last.isOutgoing)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Icon(
                                  WispIcons.check,
                                  size: 12,
                                  color: WispColors.accent(context),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (widget.hitCount > 1) {
      // 命中多条时行里只放得下一句，条数交给悬停提示，不挤摘要。
      return Tooltip(
        message: '共命中 ${widget.hitCount} 条消息',
        waitDuration: const Duration(milliseconds: 400),
        child: row,
      );
    }
    return row;
  }
}

/// 未读徽标（稿 `Frame 18`）：至少 14×14、r91 的绿圆、白字 10 Medium。
///
/// 位数两位以上时横向撑成胶囊：14 的圆只装得下一个字，
/// 「12」会被压成两行或溢出；封顶也按聊天软件惯例放到 99+。
class _UnreadDot extends StatelessWidget {
  const _UnreadDot({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 14,
      constraints: const BoxConstraints(minWidth: 14),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: WispColors.accent(context),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          color: WispColors.onAccent(context),
          fontSize: 10,
          height: 1,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// 「最近搜索」里的一行。
///
/// 平时就是一行字，鼠标停上来或者键盘落上来才露出右侧的 ×：
/// 常驻的 × 会把这一栏变成一排图标，视觉噪音比它能省下的点击更贵。
/// 键盘也能删（Delete / Backspace），否则这条只有鼠标用户用得上。
class _RecentWord extends StatefulWidget {
  const _RecentWord({
    super.key,
    required this.word,
    required this.onTap,
    required this.onRemove,
    required this.onEscape,
    required this.onFocusChange,
  });

  final String word;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final VoidCallback onEscape;
  final ValueChanged<bool> onFocusChange;

  @override
  State<_RecentWord> createState() => _RecentWordState();
}

class _RecentWordState extends State<_RecentWord> {
  bool _hover = false;
  bool _focused = false;

  /// 自己持节点：一行对外只该有一个 Tab 落点，也要能被外部点名（测试与 Esc 归位）。
  final FocusNode _node = FocusNode(debugLabel: 'history-word');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final LogicalKeyboardKey key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      widget.onEscape();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      widget.onTap();
      return KeyEventResult.handled;
    }
    if (key != LogicalKeyboardKey.delete && key != LogicalKeyboardKey.backspace) {
      return KeyEventResult.ignored;
    }
    widget.onRemove();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final bool showRemove = _hover || _focused;
    return Focus(
      focusNode: _node,
      debugLabel: 'history-word',
      onFocusChange: (bool value) {
        if (value != _focused) setState(() => _focused = value);
        widget.onFocusChange(value);
      },
      onKeyEvent: _onKey,
      child: MouseRegion(
        onEnter: (_) {
          if (!_hover) setState(() => _hover = true);
        },
        onExit: (_) {
          if (_hover) setState(() => _hover = false);
        },
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          // 键盘焦点由外层 Focus 持着（Delete/Esc/Enter 都在那里判），
          // InkWell 自己也争焦点的话，一行会变成两个 Tab 落点、第一次进去还没反馈。
          canRequestFocus: false,
          onTap: widget.onTap,
          child: SizedBox(
            height: 30,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      widget.word,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        color: WispColors.secondaryText(context),
                      ),
                    ),
                  ),
                ),
                if (showRemove)
                  _removeButton(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _removeButton(BuildContext context) {
    return Semantics(
      button: true,
      label: '删除「${widget.word}」',
      child: Tooltip(
        message: '删除这条搜索',
        waitDuration: const Duration(milliseconds: 600),
        child: InkWell(
          key: ValueKey<String>('history-remove-${widget.word}'),
          borderRadius: BorderRadius.circular(4),
          canRequestFocus: false,
          onTap: widget.onRemove,
          child: SizedBox(
            width: 22,
            height: 22,
            child: Center(
              child: Icon(
                WispIcons.close,
                size: 12,
                color: WispColors.tertiaryText(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}