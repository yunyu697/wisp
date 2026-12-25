import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/ime_text.dart';
import '../../core/utils/contact_index.dart';
import '../../core/utils/format.dart';
import '../../models/contact.dart';
import '../../models/device.dart';
import '../../state/app_state.dart';
import '../responsive.dart';
import '../ant_metrics.dart';
import '../widgets/device_sheets.dart';
import '../widgets/device_tile.dart' show DeviceAvatar;
import '../widgets/drop_target.dart';

/// 联系人页，按微信通讯录两端结构：
///
/// - 桌面：280 联系人列表 + 右侧资料面板，列表行 64、头像 40、头部 52；
/// - 手机：单栏列表，头部 44，行 64，右侧字母索引。
///
/// 分组不是 Wisp 自造的“保留/未保留”卡片墙：置顶联系人进「★」，
/// 其余按拼音首字母 A–Z 归组，已归档单独收在底部。保留状态只作为行内标记，
/// 不再把同一个人拆到两个组里。
class ContactsPage extends StatefulWidget {
  const ContactsPage({super.key});

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  bool _archivedExpanded = false;
  bool _scanning = false;
  String _query = '';
  String? _selectedId;
  final TextEditingController _search = TextEditingController();
  final ScrollController _listController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = <String, GlobalKey>{};

  @override
  void dispose() {
    _search.dispose();
    _listController.dispose();
    super.dispose();
  }

  Future<void> _scanNow(AppState state) async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      await state.rescan();
      await Future<void>.delayed(const Duration(milliseconds: 900));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  GlobalKey _keyFor(String letter) =>
      _sectionKeys.putIfAbsent(letter, () => GlobalKey());

  void _jumpTo(String letter) {
    final BuildContext? target = _sectionKeys[letter]?.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: 0,
    );
  }

  bool _matches(Contact contact, String query) {
    if (query.isEmpty) return true;
    final String q = query.toLowerCase();
    return contact.alias.toLowerCase().contains(q) ||
        contact.knownIps.any((String ip) => ip.toLowerCase().contains(q)) ||
        contact.id.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final List<Contact> all = state.contacts;
    final List<WispDevice> nearby = state.devices
        .where((WispDevice device) => state.contactOf(device.key) == null)
        .toList()
      ..sort((WispDevice a, WispDevice b) => a.alias.compareTo(b.alias));

    final List<Contact> active =
        all.where((Contact c) => !c.isArchived && _matches(c, _query)).toList();
    final List<Contact> archived = all
        .where((Contact c) => c.isArchived && _matches(c, _query))
        .toList()
      ..sort((Contact a, Contact b) => compareContactNames(a.alias, b.alias));

    final List<Contact> pinned = active.where((Contact c) => c.pinned).toList()
      ..sort((Contact a, Contact b) => compareContactNames(a.alias, b.alias));
    final Map<String, List<Contact>> groups = <String, List<Contact>>{};
    for (final Contact contact in active.where((Contact c) => !c.pinned)) {
      groups
          .putIfAbsent(contactInitial(contact.alias), () => <Contact>[])
          .add(contact);
    }
    for (final List<Contact> group in groups.values) {
      group.sort(
          (Contact a, Contact b) => compareContactNames(a.alias, b.alias));
    }
    final List<String> letters = groups.keys.toList()
      ..sort((String a, String b) {
        if (a == '#') return 1;
        if (b == '#') return -1;
        return a.compareTo(b);
      });
    final List<String> indexLetters = <String>[
      if (pinned.isNotEmpty) kPinnedLetter,
      ...letters,
    ];

    final int online =
        all.where((Contact c) => deviceForContact(state, c.id) != null).length;

    final Widget list = _list(
      context,
      state: state,
      all: all,
      nearby: nearby,
      pinned: pinned,
      groups: groups,
      letters: letters,
      indexLetters: indexLetters,
      archived: archived,
      online: online,
    );

    if (!isWideLayout(context)) return list;

    Contact? selected;
    if (_selectedId != null) {
      for (final Contact contact in all) {
        if (contact.id == _selectedId) {
          selected = contact;
          break;
        }
      }
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          key: const ValueKey<String>('contacts-list'),
          width: AntMetrics.chatList,
          child: DecoratedBox(
            decoration: BoxDecoration(
              // 列表列是白色「面」，画布才是浅灰：会话页、联系人页必须同一套
              // 面/底关系，否则切页就像换了一个软件。
              color: WispColors.surface(context),
              border: Border(
                right: BorderSide(
                  color: WispColors.line(context),
                ),
              ),
            ),
            child: list,
          ),
        ),
        Expanded(
          child: _profile(
            context,
            state,
            selected,
            nearby: nearby,
          ),
        ),
      ],
    );
  }

  Widget _list(
    BuildContext context, {
    required AppState state,
    required List<Contact> all,
    required List<WispDevice> nearby,
    required List<Contact> pinned,
    required Map<String, List<Contact>> groups,
    required List<String> letters,
    required List<String> indexLetters,
    required List<Contact> archived,
    required int online,
  }) {
    final double head = isWideLayout(context)
        ? AntMetrics.listHead
        : AntMetrics.mobileHead;
    final double avatar = isWideLayout(context)
        ? AntMetrics.listAvatar
        : AntMetrics.mobileAvatar;
    final double rowHeight =
        isWideLayout(context) ? AntMetrics.listRow : AntMetrics.mobileRow;

    final bool empty = all.isEmpty && nearby.isEmpty;
    final bool noResult = _query.isNotEmpty &&
        pinned.isEmpty &&
        groups.isEmpty &&
        archived.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: head,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            child: Row(
              children: <Widget>[
                Text(
                  '设备',
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w600,
                    height: 30 / 23,
                    letterSpacing: -0.6,
                    color: WispColors.text(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    nearby.isNotEmpty
                        ? '$online 在线 · ${nearby.length} 台附近'
                        : '$online 在线',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: WispColors.secondaryText(context),
                    ),
                  ),
                ),
                SizedBox(
                  width: AntMetrics.smallControl,
                  height: AntMetrics.smallControl,
                  child: IconButton(
                    tooltip: '立即扫描网段',
                    padding: EdgeInsets.zero,
                    onPressed:
                        _scanning ? null : () => unawaited(_scanNow(state)),
                    icon: _scanning
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            WispIcons.broadcast,
                            size: 18,
                            color: WispColors.secondaryText(context),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: SizedBox(
            height: AntMetrics.listSearch,
            child: TextField(
              controller: _search,
              onChanged: (String value) {
                // 拼音还在拼的时候不要拿半截去筛：联系人列表会一路闪空。
                final String committed = committedText(_search.value);
                if (committed.trim() == _query) return;
                setState(() {
                  _query = committed.trim();
                  _selectedId = null;
                });
              },
              style: TextStyle(fontSize: 12, color: WispColors.text(context)),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: WispColors.surface(context),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                prefixIcon: Icon(
                  WispIcons.magnifyingGlass,
                  size: 16,
                  color: WispColors.secondaryText(context),
                ),
                prefixIconConstraints:
                    const BoxConstraints(minWidth: 34, minHeight: 34),
                hintText: '搜索设备',
                hintStyle: TextStyle(
                  fontSize: 12,
                  color: WispColors.secondaryText(context),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: WispColors.line(context)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: WispColors.line(context)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: WispColors.accent(context).withValues(alpha: 0.55),
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: empty
              ? _empty(context, state)
              : noResult
                  ? Center(
                      child: Text(
                        '没有匹配的设备',
                        style: TextStyle(
                          fontSize: 12,
                          color: WispColors.secondaryText(context),
                        ),
                      ),
                    )
                  : Stack(
                      children: <Widget>[
                        ListView(
                          controller: _listController,
                          padding: EdgeInsets.only(
                            bottom: 24,
                            right: indexLetters.isEmpty
                                ? 0
                                : AntMetrics.indexBar,
                          ),
                          children: <Widget>[
                            _nearbyEntry(context, state, nearby),
                            // 附近设备是一组：入口行与下列设备之间留 8（稿 sp-2，
                            // 组标题→首行同距），不再紧贴分隔线。
                            if (nearby.isNotEmpty) const SizedBox(height: 8),
                            for (final WispDevice device in nearby)
                              _nearbyRow(
                                context,
                                state,
                                device,
                                avatar: avatar,
                                height: rowHeight,
                              ),
                            if (pinned.isNotEmpty) ...<Widget>[
                              _sectionHeader(context, kPinnedLetter,
                                  key: _keyFor(kPinnedLetter)),
                              for (final Contact contact in pinned)
                                _contactRow(
                                  context,
                                  state,
                                  contact,
                                  avatar: avatar,
                                  height: rowHeight,
                                ),
                            ],
                            for (final String letter in letters) ...<Widget>[
                              _sectionHeader(context, letter,
                                  key: _keyFor(letter)),
                              for (final Contact contact in groups[letter]!)
                                _contactRow(
                                  context,
                                  state,
                                  contact,
                                  avatar: avatar,
                                  height: rowHeight,
                                ),
                            ],
                            if (archived.isNotEmpty) ...<Widget>[
                              _archivedHeader(context, archived.length),
                              if (_archivedExpanded)
                                for (final Contact contact in archived)
                                  _contactRow(
                                    context,
                                    state,
                                    contact,
                                    avatar: avatar,
                                    height: rowHeight,
                                    faint: true,
                                  ),
                            ],
                          ],
                        ),
                        if (indexLetters.isNotEmpty)
                          Positioned(
                            top: 8,
                            right: 0,
                            bottom: 8,
                            child: _indexBar(context, indexLetters),
                          ),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _nearbyEntry(
    BuildContext context,
    AppState state,
    List<WispDevice> nearby,
  ) {
    return InkWell(
      onTap: () => unawaited(_scanNow(state)),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: WispColors.line(context)),
          ),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: AntMetrics.iconBlock,
              height: AntMetrics.iconBlock,
              decoration: BoxDecoration(
                // 这是设备行里“新建/发现”的占位槽：和设备头像同尺寸、同圆角，
                // 但用中性底，避免整列出现第二块主色软底。
                color: WispColors.surfaceAlt(context),
                border: Border.all(color: WispColors.line(context)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                WispIcons.userPlus,
                size: 16,
                color: WispColors.secondaryText(context),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '附近设备',
                style: TextStyle(
                  fontSize: 14,
                  color: WispColors.text(context),
                ),
              ),
            ),
            Text(
              nearby.isEmpty ? '扫描' : '${nearby.length} 台',
              style: TextStyle(
                fontSize: 12,
                color: WispColors.secondaryText(context),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              WispIcons.caretRight,
              size: 18,
              color: WispColors.secondaryText(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _nearbyRow(
    BuildContext context,
    AppState state,
    WispDevice device, {
    required double avatar,
    required double height,
  }) {
    void open() {
      state.openChat(device);
      state.requestOpenConversation(device.key);
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: (LongPressStartDetails details) =>
          _nearbyActions(context, state, device, details.globalPosition),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: open,
          onSecondaryTapDown: (TapDownDetails details) =>
              _nearbyActions(context, state, device, details.globalPosition),
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: <Widget>[
                DeviceAvatar(kind: device.kind, size: avatar, name: device.alias),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        device.alias,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 18 / 14,
                          fontWeight: FontWeight.w500,
                          color: WispColors.text(context),
                        ),
                      ),
                      Text(
                        '在线 · ${device.ip}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: WispColors.secondaryText(context),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 28,
                  height: 28,
                  child: Builder(
                    builder: (BuildContext buttonContext) => IconButton(
                      tooltip: '附近设备操作',
                      padding: EdgeInsets.zero,
                      iconSize: 17,
                      onPressed: () {
                        final RenderBox? box =
                            buttonContext.findRenderObject() as RenderBox?;
                        final Offset position = box == null
                            ? Offset.zero
                            : box.localToGlobal(
                                Offset(box.size.width, box.size.height),
                              );
                        _nearbyActions(context, state, device, position);
                      },
                      icon: Icon(
                        WispIcons.dotsThree,
                        color: WispColors.secondaryText(context),
                      ),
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

  Future<void> _nearbyActions(
    BuildContext context,
    AppState state,
    WispDevice device,
    Offset globalPosition,
  ) async {
    final RenderBox? overlay = Overlay.of(context, rootOverlay: true)
        .context
        .findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final String? action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'open',
          child: Row(
            children: <Widget>[
              Icon(
                WispIcons.chat,
                size: 16,
                color: WispColors.secondaryText(context),
              ),
              const SizedBox(width: 10),
              const Text('打开会话'),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'details',
          child: Row(
            children: <Widget>[
              Icon(
                WispIcons.info,
                size: 16,
                color: WispColors.secondaryText(context),
              ),
              const SizedBox(width: 10),
              const Text('设备详情'),
            ],
          ),
        ),
      ],
    );
    if (!context.mounted) return;
    if (action == 'open') {
      state.openChat(device);
      state.requestOpenConversation(device.key);
    }
    if (action == 'details') showDeviceSheet(context, state, device);
  }

  Widget _sectionHeader(
    BuildContext context,
    String letter, {
    Key? key,
  }) {
    return Container(
      key: key,
      height: 28,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(
        letter == kPinnedLetter ? '置顶' : letter,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: WispColors.tertiaryText(context),
        ),
      ),
    );
  }

  Widget _archivedHeader(BuildContext context, int count) {
    return InkWell(
      onTap: () => setState(() => _archivedExpanded = !_archivedExpanded),
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: WispColors.line(context)),
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              WispIcons.archive,
              size: 16,
              color: WispColors.secondaryText(context),
            ),
            const SizedBox(width: 8),
            Text(
              '已归档',
              style: TextStyle(
                fontSize: 12,
                color: WispColors.secondaryText(context),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                color: WispColors.secondaryText(context),
              ),
            ),
            const Spacer(),
            Icon(
              _archivedExpanded
                  ? WispIcons.caretUp
                  : WispIcons.caretDown,
              size: 18,
              color: WispColors.secondaryText(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _indexBar(BuildContext context, List<String> letters) {
    // 格子的口径跟会话栏同一套常量：28 宽、[AntMetrics.indexBarRow] 高一格、
    // 字母 10.5。2.5.27 界面自查发现这里被改回 18 高 / 10px，等于把 WA-17
    // 当年修的尺寸又丢了一次——所以这次直接读常量，不再写字面量。
    //
    // 高度为什么不到触屏的 32：26 个字母 × 32 = 832，比窄手机的可用高度还高，
    // 索引条是「一条连续的字母带」，按列表语义接合，不按 26 个独立按钮算
    // （DPP §4.5 豁免口径：同族接合 + 命中区本身达标）。宽度在移动端放宽到 32。
    final bool touch = !isWideLayout(context);
    final double slot = touch ? 32 : AntMetrics.indexBar;
    return SizedBox(
      key: const ValueKey<String>('index-bar'),
      width: slot,
      // 26 个字母按固定 24 高排就是 624，比 900×600 窗口给索引条的可用高度
      // 还高 140px——联系人一多（26 个字母全出现）最后几个字母会被直接顶出
      // 可视区，Flutter 报 RenderFlex overflowed。2.5.32 超量态补采抓到。
      //
      // 索引条本来就按「一条连续的字母带」处理（见下方豁免口径），所以正解
      // 是让它按可用高度等分压缩，而不是砍字母或加滚动：字母少了（只有
      // 3 个联系人）时每格仍是 24，不会飘；字母满了就整体压到能放下。
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints c) {
          final double per = (!c.hasBoundedHeight || c.maxHeight.isInfinite)
              ? AntMetrics.indexBarRow
              : ((c.maxHeight - 2) / letters.length)
                  .clamp(8.0, AntMetrics.indexBarRow);
          return Column(
            // 顶部对齐：只有几个字母时居中会飘在列表中间，看着像漏画的装饰。
            mainAxisAlignment: MainAxisAlignment.start,
            children: <Widget>[
              const SizedBox(height: 2),
              for (final String letter in letters)
                InkWell(
                  onTap: () => _jumpTo(letter),
                  child: SizedBox(
                    height: per,
                    width: slot,
                    child: Center(
                      child: Text(
                        letter,
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 16 / 10.5,
                          fontWeight: FontWeight.w400,
                          color: WispColors.tertiaryText(context),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _contactRow(
    BuildContext context,
    AppState state,
    Contact contact, {
    required double avatar,
    required double height,
    bool faint = false,
  }) {
    final WispDevice? device = deviceForContact(state, contact.id);
    final bool online = device != null;
    final bool selected = _selectedId == contact.id;
    final String presence = online
        ? '在线 · ${device.ip}'
        : '最近活跃 ${Format.relative(contact.lastActive)}';

    void open() {
      if (isWideLayout(context)) {
        setState(() => _selectedId = contact.id);
      } else {
        _openConversation(state, contact);
      }
    }

    return Opacity(
      opacity: faint ? 0.7 : 1,
      child: WispDropTarget(
        peerKey: contact.id,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPressStart: (LongPressStartDetails details) =>
              _actions(context, state, contact, details.globalPosition),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: open,
              borderRadius: BorderRadius.circular(8),
              onSecondaryTapDown: (TapDownDetails details) =>
                  _actions(context, state, contact, details.globalPosition),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                height: height,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  // 与会话行同一套选中语言：一整块淡青底 + 圆角 12，
                  // 不再用「白卡 + 描边 + 投影」——那套是卡片语言，压在列表里
                  // 会让被选中的那一行看起来能拖走。
                  color: selected
                      ? WispColors.selection(context)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AntMetrics.listRowRadius),
                ),
                child: Row(
                  children: <Widget>[
                    Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        DeviceAvatar(kind: contact.kind, size: avatar, name: contact.alias),
                        if (online)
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
                                  color: WispColors.surface(context),
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              if (contact.pinned) ...<Widget>[
                                Icon(
                                  WispIcons.star,
                                  size: 12,
                                  color: WispColors.warningOf(context),
                                ),
                                const SizedBox(width: 3),
                              ],
                              Flexible(
                                child: Text(
                                  contact.alias,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 16 / 14,
                                    fontWeight: FontWeight.w500,
                                    color: selected
                                        ? WispColors.accent(context)
                                        : WispColors.text(context),
                                  ),
                                ),
                              ),
                              if (contact.isKept) ...<Widget>[
                                const SizedBox(width: 5),
                                Icon(
                                  WispIcons.checkCircle,
                                  size: 12,
                                  color: WispColors.accent(context),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            presence,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              height: 16 / 12,
                              color: WispColors.secondaryText(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    // 桌面联系人栏就是微信通讯录：行内不塞按钮，发消息走资料面板 / 右键菜单。
                    // 手机上单栏列表没有资料面板，才保留行内文字入口。
                    if (!isWideLayout(context)) ...<Widget>[
                      TextButton(
                        onPressed: () => _openConversation(state, contact),
                        style: TextButton.styleFrom(
                          foregroundColor: WispColors.accent(context),
                          // 28 → 32：手机上「发消息」是行内主入口，28 高按不准。
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          '发消息',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      // 两枚动作之间留 6：贴着 0 间距时「发消息」和「⋯」会连成
                      // 一片，误触代价是把人拉进会话（WA-29）。
                      const SizedBox(width: 6),
                    ],
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: Builder(
                        builder: (BuildContext buttonContext) => IconButton(
                          tooltip: '设备操作',
                          padding: EdgeInsets.zero,
                          iconSize: 17,
                          onPressed: () {
                            final RenderBox? box =
                                buttonContext.findRenderObject() as RenderBox?;
                            final Offset position = box == null
                                ? Offset.zero
                                : box.localToGlobal(
                                    Offset(box.size.width, box.size.height),
                                  );
                            _actions(context, state, contact, position);
                          },
                          icon: Icon(
                            WispIcons.dotsThree,
                            color: WispColors.secondaryText(context),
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
    );
  }

  Future<void> _actions(
    BuildContext context,
    AppState state,
    Contact contact,
    Offset globalPosition,
  ) async {
    final bool archived = contact.isArchived;
    final bool kept = contact.isKept;
    final WispDevice? device = deviceForContact(state, contact.id);
    final RenderBox? overlay = Overlay.of(context, rootOverlay: true)
        .context
        .findRenderObject() as RenderBox?;
    if (overlay == null) return;

    PopupMenuItem<String> item(String value, IconData icon, String label) {
      return PopupMenuItem<String>(
        value: value,
        child: Row(
          children: <Widget>[
            Icon(icon, size: 16, color: WispColors.secondaryText(context)),
            const SizedBox(width: 10),
            Text(label),
          ],
        ),
      );
    }

    final String? action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: <PopupMenuEntry<String>>[
        item('open', WispIcons.chat, '打开会话'),
        if (device != null) item('details', WispIcons.info, '设备详情'),
        item(
          'pin',
          contact.pinned ? WispIcons.pushPin : WispIcons.pushPin,
          contact.pinned ? '取消置顶' : '置顶',
        ),
        item(
          'keep',
          kept ? WispIcons.userMinus : WispIcons.userPlus,
          kept ? '取消保留' : '保留设备',
        ),
        item(
          'archive',
          archived ? WispIcons.archive : WispIcons.archive,
          archived ? '取消归档' : '归档',
        ),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case 'open':
        _openConversation(state, contact);
        break;
      case 'details':
        if (device != null) showDeviceSheet(context, state, device);
        break;
      case 'pin':
        state.pinContact(contact.id, !contact.pinned);
        break;
      case 'keep':
        state.keepContact(contact.id, keep: !kept);
        break;
      case 'archive':
        state.archiveContact(contact.id, archive: !archived);
        break;
    }
  }

  void _openConversation(AppState state, Contact contact) {
    if (state.conversationOf(contact.id) == null) {
      final WispDevice? device = deviceForContact(state, contact.id);
      if (device != null) {
        state.openChat(device);
      } else {
        state.openChatForContact(contact);
      }
    }
    state.requestOpenConversation(contact.id);
  }

  Widget _profile(
    BuildContext context,
    AppState state,
    Contact? contact, {
    required List<WispDevice> nearby,
  }) {
    if (contact == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              WispIcons.addressBook,
              size: 40,
              color: WispColors.secondaryText(context).withValues(alpha: 0.5),
            ),
            const SizedBox(height: 10),
            Text(
              '选择一台设备',
              style: TextStyle(
                fontSize: 14,
                color: WispColors.secondaryText(context),
              ),
            ),
          ],
        ),
      );
    }

    final WispDevice? device = deviceForContact(state, contact.id);
    final bool online = device != null;
    final bool kept = contact.isKept || contact.pinned;
    final String kind = switch (contact.kind) {
      DeviceKind.desktop => '电脑',
      DeviceKind.mobile => '手机',
      DeviceKind.web => '网页',
      DeviceKind.headless => '无界面设备',
      DeviceKind.server => '服务器',
      DeviceKind.unknown => '设备',
    };

    return ColoredBox(
      color: WispColors.bg(context),
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          SizedBox(
            height: AntMetrics.listHead,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kReadingContentWidth),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '设备资料',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                        color: WispColors.text(context),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kReadingContentWidth),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _profileCard(
                      context,
                      child: Column(
                        children: <Widget>[
                          DeviceAvatar(
                              kind: contact.kind,
                              size: 72,
                              name: contact.alias),
                          const SizedBox(height: 14),
                          Text(
                            contact.alias,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.3,
                              color: WispColors.text(context),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: online
                                      ? WispColors.successOf(context)
                                      : WispColors.secondaryText(context)
                                          .withValues(alpha: 0.45),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                online
                                    ? '在线 · ${device.ip}'
                                    : '最近活跃 ${Format.relative(contact.lastActive)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: WispColors.secondaryText(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              FilledButton.icon(
                                onPressed: () =>
                                    _openConversation(state, contact),
                                icon: const Icon(
                                    WispIcons.chat,
                                    size: 16),
                                label: const Text('打开会话'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => state.pinContact(
                                    contact.id, !contact.pinned),
                                icon: Icon(
                                  contact.pinned
                                      ? WispIcons.star
                                      : WispIcons.star,
                                  size: 16,
                                ),
                                label: Text(
                                    contact.pinned ? '取消置顶' : '置顶'),
                              ),
                              if (device != null)
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      showDeviceSheet(context, state, device),
                                  icon: const Icon(
                                      WispIcons.info,
                                      size: 16),
                                  label: const Text('设备详情'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _profileCard(
                      context,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '设备信息',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: WispColors.text(context),
                            ),
                          ),
                          const SizedBox(height: 6),
                          _profileRow(context, '设备类型', kind),
                          _profileRow(context, '身份标识', contact.id),
                          if (contact.knownIps.isNotEmpty)
                            _profileRow(
                                context, '历史地址', contact.knownIps.join('、')),
                          _profileRow(
                            context,
                            '保存状态',
                            kept
                                ? (contact.pinned ? '置顶设备' : '已保留')
                                : '未保留',
                          ),
                          _profileRow(context, '最近活跃',
                              Format.relative(contact.lastActive)),
                          if (nearby.any((WispDevice d) => d.key == contact.id))
                            _profileRow(context, '发现方式', '局域网扫描',
                                last: true),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _profileCard(BuildContext context, {required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: WispColors.surface(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WispColors.line(context)),
      ),
      child: child,
    );
  }

  Widget _profileRow(
    BuildContext context,
    String label,
    String value, {
    bool last = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(
                  color: WispColors.line(context),
                ),
              ),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: WispColors.secondaryText(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 14,
                height: 20 / 14,
                color: WispColors.text(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context, AppState state) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              WispIcons.users,
              size: 40,
              color: WispColors.secondaryText(context).withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text('附近没有设备', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              _discoveryHint(state),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 34,
              child: OutlinedButton.icon(
                onPressed: () => unawaited(state.rescan()),
                icon: const Icon(WispIcons.broadcast, size: 16),
                label: const Text('立即扫描网段'),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _discoveryHint(AppState state) {
    if (state.hiddenByUsername > 0) {
      return '有 ${state.hiddenByUsername} 台设备因识别用户名不一致被隐藏，\n'
          '请到 设置 → 网络 核对两端的用户名。';
    }
    final DateTime? sent = state.discoveryLastAnnounceAt;
    final String send = sent == null ? '广播尚未发出' : '最近广播 ${Format.clock(sent)}';
    if (!state.multicastAvailable) {
      return '$send。组播没加入，别人搜不到你（UDP 53317）；\n'
          '点下面的按钮扫描网段，或到 设置 → 网络 打开周期扫描。';
    }
    if (state.discoveryLastPeerAt == null) {
      return '$send。一个包都没收到——多半是路由器隔离了组播，\n'
          '或防火墙拦了 UDP 53317；可以先扫描网段。';
    }
    return '$send。已收到对端广播但还没有设备，\n'
        '点下面的按钮扫描一次，或检查防火墙是否放行 UDP 53317。';
  }
}
