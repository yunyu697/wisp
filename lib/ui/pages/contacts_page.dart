import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/wisp_tokens.dart';
import '../../core/utils/format.dart';
import '../../models/contact.dart';
import '../../models/device.dart';
import '../../state/app_state.dart';
import '../widgets/device_sheets.dart';
import '../widgets/device_tile.dart' show DeviceAvatar;
import '../widgets/drop_target.dart';

/// 联系人页（合同 contacts）：不是通讯录字母表，而是「谁和我传过东西」。
///
/// 分组固定四段：附近设备（发现到、未入簿，虚线卡）/ 保留 / 未保留 / 已归档。
/// 行高 56、整行可点、右侧「发消息」chip + ⋯；没有字母索引，排序按置顶优先，
/// 其余按最近互动。
class ContactsPage extends StatefulWidget {
  const ContactsPage({super.key});

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  bool _archivedExpanded = false;
  bool _scanning = false;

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

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final List<Contact> all = state.contacts;

    final List<WispDevice> nearby = state.devices
        .where((WispDevice device) => state.contactOf(device.key) == null)
        .toList()
      ..sort((WispDevice a, WispDevice b) => a.alias.compareTo(b.alias));

    final List<Contact> kept = <Contact>[];
    final List<Contact> unkept = <Contact>[];
    final List<Contact> archived = <Contact>[];
    for (final Contact contact in all) {
      if (contact.isArchived) {
        archived.add(contact);
      } else if (contact.isKept || contact.pinned) {
        kept.add(contact);
      } else {
        unkept.add(contact);
      }
    }
    kept.sort(_byPinnedThenRecent);
    unkept.sort(_byPinnedThenRecent);
    archived.sort(_byPinnedThenRecent);

    final int online = all
        .where((Contact c) => deviceForContact(state, c.id) != null)
        .length;

    return Column(
      children: <Widget>[
        _header(context, state, all.length, online, nearby.length),
        Expanded(
          child: all.isEmpty && nearby.isEmpty
              ? _empty(context, state)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
                  children: <Widget>[
                    if (nearby.isNotEmpty) ...<Widget>[
                      _section('附近设备', nearby.length,
                          color: WispColors.successOf(context)),
                      for (final WispDevice device in nearby)
                        _NearbyRow(device: device, state: state),
                    ],
                    if (kept.isNotEmpty) ...<Widget>[
                      _section('保留', kept.length),
                      for (final Contact contact in kept)
                        _ContactRow(contact: contact, state: state),
                    ],
                    if (unkept.isNotEmpty) ...<Widget>[
                      _section('未保留', unkept.length),
                      for (final Contact contact in unkept)
                        _ContactRow(contact: contact, state: state),
                    ],
                    if (archived.isNotEmpty) ...<Widget>[
                      _archivedHeader(context, archived.length),
                      if (_archivedExpanded)
                        for (final Contact contact in archived)
                          _ContactRow(
                            contact: contact,
                            state: state,
                            faint: true,
                          ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  static int _byPinnedThenRecent(Contact a, Contact b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    return b.lastActive.compareTo(a.lastActive);
  }

  Widget _header(
    BuildContext context,
    AppState state,
    int total,
    int online,
    int nearby,
  ) {
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('联系人', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 2),
                  Text(
                    nearby > 0
                        ? '$nearby 台附近设备 · $total 位联系人 · $online 台在线'
                        : '$total 位联系人 · $online 台在线',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                tooltip: '立即扫描网段',
                onPressed: _scanning ? null : () => unawaited(_scanNow(state)),
                icon: _scanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.radar_rounded, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String label, int count, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
              color: color ?? WispColors.secondaryText(context),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 11,
              color: WispColors.secondaryText(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _archivedHeader(BuildContext context, int count) {
    return InkWell(
      onTap: () => setState(() => _archivedExpanded = !_archivedExpanded),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
        child: Row(
          children: <Widget>[
            Text(
              '已归档',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: WispColors.secondaryText(context),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                color: WispColors.secondaryText(context),
              ),
            ),
            const Spacer(),
            Icon(
              _archivedExpanded
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded,
              size: 18,
              color: WispColors.secondaryText(context),
            ),
          ],
        ),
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
              Icons.people_alt_rounded,
              size: 38,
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
              height: 36,
              child: OutlinedButton.icon(
                onPressed: () => unawaited(state.rescan()),
                icon: const Icon(Icons.radar_rounded, size: 16),
                label: const Text('立即扫描网段'),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(WispMetrics.radiusControl),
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

/// 未入簿的附近设备：虚线卡，点整行直接开会话。
class _NearbyRow extends StatelessWidget {
  const _NearbyRow({required this.device, required this.state});

  final WispDevice device;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return WispDropTarget(
      peerKey: device.key,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(WispMetrics.radiusCard),
            onTap: () {
              state.openChat(device);
              state.requestOpenConversation(device.key);
            },
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(WispMetrics.radiusCard),
                border: Border.all(
                  color: WispColors.successOf(context).withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: <Widget>[
                  DeviceAvatar(kind: device.kind, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          device.alias,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '在线 · ${device.ip}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _MessageChip(
                    onTap: () {
                      state.openChat(device);
                      state.requestOpenConversation(device.key);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 已入簿联系人：56 行、整行可点、右侧「发消息」chip + ⋯。
class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.contact,
    required this.state,
    this.faint = false,
  });

  final Contact contact;
  final AppState state;
  final bool faint;

  void _openConversation() {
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

  @override
  Widget build(BuildContext context) {
    final WispDevice? device = deviceForContact(state, contact.id);
    final bool online = device != null;
    final String presence = online
        ? '在线 · ${device.ip}'
        : '最近活跃 ${Format.relative(contact.lastActive)}';

    return Opacity(
      opacity: faint ? 0.78 : 1,
      child: WispDropTarget(
        peerKey: contact.id,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(WispMetrics.radiusCard),
              onTap: _openConversation,
              onLongPress: () => _actions(context),
              onSecondaryTap: () => _actions(context),
              child: Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: <Widget>[
                    Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        DeviceAvatar(kind: contact.kind, size: 36),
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
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              if (contact.pinned) ...<Widget>[
                                Icon(
                                  Icons.push_pin_rounded,
                                  size: 12,
                                  color: WispColors.secondaryText(context),
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Text(
                                  contact.alias,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            presence,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _MessageChip(onTap: _openConversation),
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: IconButton(
                        tooltip: '联系人操作',
                        padding: EdgeInsets.zero,
                        iconSize: 16,
                        onPressed: () => _actions(context),
                        icon: Icon(
                          Icons.more_horiz_rounded,
                          color: WispColors.secondaryText(context),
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

  Future<void> _actions(BuildContext context) async {
    final bool archived = contact.isArchived;
    final bool kept = contact.isKept || contact.pinned;
    final WispDevice? device = deviceForContact(state, contact.id);
    await showModalBottomSheet<void>(
      context: context,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (BuildContext sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.chat_bubble_rounded),
                title: const Text('打开会话'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _openConversation();
                },
              ),
              if (device != null)
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('设备详情'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    showDeviceSheet(context, state, device);
                  },
                ),
              ListTile(
                leading: Icon(
                  kept
                      ? Icons.person_remove_rounded
                      : Icons.person_add_rounded,
                ),
                title: Text(kept ? '取消保留' : '保留为联系人'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  state.keepContact(contact.id, keep: !kept);
                },
              ),
              ListTile(
                leading: Icon(
                  archived ? Icons.unarchive_rounded : Icons.archive_rounded,
                ),
                title: Text(archived ? '取消归档' : '归档'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  state.archiveContact(contact.id, archive: !archived);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageChip extends StatelessWidget {
  const _MessageChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: WispColors.accent(context).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '发消息',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: WispColors.accent(context),
          ),
        ),
      ),
    );
  }
}
