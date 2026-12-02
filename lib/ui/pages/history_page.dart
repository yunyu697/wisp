import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';
import '../../core/design/t1_icons.dart';
import '../../core/utils/format.dart';
import '../../models/transfer.dart';
import '../../state/app_state.dart';
import '../responsive.dart';
import '../widgets/empty_state.dart';
import '../widgets/wisp_card.dart';
import '../widgets/workspace.dart';

/// 文件页（导航名）：按天分组，一眼能看出"什么时候、跟谁、传了多少"。
///
/// 重做后与其它工作台页同构：宽窗口左栏概览、右栏分组清单；
/// 窄窗口单栏。与「消息」页的区别仍然一眼可辨——这里记的是文件，不是话。
///
/// 概览里的「全部 / 发送 / 接收」是**筛选器**，不是三个装饰数字：点一下右栏
/// 只留那一类记录，再点一次回到全部。早期版本把它们画成了带选中态的统计块，
/// 用户点了没反应——长得像 Tab 就必须能切。
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

enum _HistoryFilter { all, outgoing, incoming }

class _HistoryPageState extends State<HistoryPage> {
  _HistoryFilter _filter = _HistoryFilter.all;

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final List<TransferRecord> records = state.history;
    final List<TransferRecord> visible = switch (_filter) {
      _HistoryFilter.all => records,
      _HistoryFilter.outgoing => records
          .where((TransferRecord r) => r.direction == TransferDirection.outgoing)
          .toList(),
      _HistoryFilter.incoming => records
          .where((TransferRecord r) => r.direction == TransferDirection.incoming)
          .toList(),
    };
    // 清空或被别处删到空时，筛选态要跟着回到「全部」，否则会卡在一个空的
    // 分类里，看起来像"记录全没了"。
    if (records.isEmpty && _filter != _HistoryFilter.all) {
      _filter = _HistoryFilter.all;
    }
    if (isWideLayout(context)) {
      return _wide(context, state, records, visible);
    }
    return _narrow(context, state, records, visible);
  }

  // ---------------------------------------------------------------- 宽窗口

  Widget _wide(
    BuildContext context,
    AppState state,
    List<TransferRecord> records,
    List<TransferRecord> visible,
  ) {
    final int outgoing =
        records.where((TransferRecord r) => r.direction == TransferDirection.outgoing).length;
    final int incoming = records.length - outgoing;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        WispAside(
          width: 300,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              WispPanelHeader(
                title: '文件',
                subtitle: records.isEmpty ? '还没有传输记录' : '共 ${records.length} 次传输',
                compact: true,
                trailing: records.isEmpty
                    ? null
                    : TextButton(
                        onPressed: () => _confirmClear(context, state),
                        style: TextButton.styleFrom(
                          foregroundColor: WispColors.secondaryText(context),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('清空', style: TextStyle(fontSize: 13)),
                      ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: <Widget>[
                    _statsCard(context, records, outgoing, incoming),
                    const SizedBox(height: 14),
                    Text(
                      '记录只存在本机，随时可以清空。\n点任意一条可以「再次发送」或打开所在目录。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.6),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              WispPanelHeader(
                title: '传输记录',
                subtitle: records.isEmpty
                    ? '传输完成后会留在这里'
                    : switch (_filter) {
                        _HistoryFilter.all => '按天分组',
                        _HistoryFilter.outgoing => '只看我发出去的',
                        _HistoryFilter.incoming => '只看我收到的',
                      },
              ),
              Expanded(
                child: records.isEmpty
                    ? const EmptyState(
                        icon: Icons.history_rounded,
                        title: '传输完成后会留在这里',
                        subtitle: '记录只存在本机，随时可以清空。',
                      )
                    : visible.isEmpty
                        ? EmptyState(
                            icon: Icons.filter_alt_off_rounded,
                            title: _filter == _HistoryFilter.outgoing
                                ? '还没有发送记录'
                                : '还没有接收记录',
                            subtitle: '点上面的「全部」看所有传输。',
                          )
                        : _list(context, state, visible),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 概览三块：既是统计，也是筛选入口（选中块有底色，再点一次回到全部）。
  Widget _statsCard(
    BuildContext context,
    List<TransferRecord> records,
    int outgoing,
    int incoming,
  ) {
    return WispCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: <Widget>[
          _stat(context, '全部', '${records.length}', WispColors.accent(context),
              _HistoryFilter.all),
          _divider(context),
          _stat(context, '发送', '$outgoing', WispColors.teal, _HistoryFilter.outgoing),
          _divider(context),
          _stat(context, '接收', '$incoming', WispColors.success, _HistoryFilter.incoming),
        ],
      ),
    );
  }

  Widget _divider(BuildContext context) => Container(
        width: 1,
        height: 34,
        color: WispColors.line(context),
      );

  Widget _stat(
    BuildContext context,
    String label,
    String value,
    Color tint,
    _HistoryFilter filter,
  ) {
    final bool selected = _filter == filter;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: '只看$label',
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() {
              _filter = selected ? _HistoryFilter.all : filter;
            });
          },
          child: AnimatedContainer(
            duration: WispMotion.fast,
            curve: WispMotion.enter,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: selected ? tint.withValues(alpha: 0.10) : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: <Widget>[
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tint,
                      ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: selected ? null : WispColors.secondaryText(context),
                        fontWeight: selected ? FontWeight.w600 : null,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- 窄窗口

  Widget _narrow(
    BuildContext context,
    AppState state,
    List<TransferRecord> records,
    List<TransferRecord> visible,
  ) {
    final int outgoing =
        records.where((TransferRecord r) => r.direction == TransferDirection.outgoing).length;
    final int incoming = records.length - outgoing;
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: WispPanelHeader(
            title: '文件',
            subtitle: records.isEmpty ? '还没有传输记录' : '共 ${records.length} 次传输',
            compact: true,
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
            trailing: records.isEmpty
                ? null
                : TextButton(
                    onPressed: () => _confirmClear(context, state),
                    style: TextButton.styleFrom(
                      foregroundColor: WispColors.secondaryText(context),
                    ),
                    child: const Text('清空', style: TextStyle(fontSize: 14)),
                  ),
          ),
        ),
        if (records.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.history_rounded,
              title: '传输完成后会留在这里',
              subtitle: '记录只存在本机，随时可以清空。',
            ),
          )
        else ...<Widget>[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: _statsCard(context, records, outgoing, incoming),
            ),
          ),
          if (visible.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.filter_alt_off_rounded,
                title: _filter == _HistoryFilter.outgoing ? '还没有发送记录' : '还没有接收记录',
                subtitle: '点上面的「全部」看所有传输。',
              ),
            )
          else
            SliverToBoxAdapter(
              child: _list(
                context,
                state,
                visible,
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              ),
            ),
        ],
      ],
    );
  }

  Widget _list(
    BuildContext context,
    AppState state,
    List<TransferRecord> records, {
    bool shrinkWrap = false,
    EdgeInsetsGeometry padding = const EdgeInsets.fromLTRB(20, 4, 20, 24),
  }) {
    final List<Object> items = _buildItems(records);
    return ListView.builder(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: padding,
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final Object item = items[index];
        if (item is String) {
          return WispSectionLabel(
            title: item,
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
          );
        }
        final TransferRecord record = item as TransferRecord;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: StaggeredItem(
            index: index,
            child: Dismissible(
              key: ValueKey<String>(record.id),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 22),
                decoration: BoxDecoration(
                  color: WispColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(Icons.delete_outline_rounded, color: WispColors.danger),
              ),
              onDismissed: (_) => state.removeHistory(record.id),
              child: _HistoryTile(
                record: record,
                onActions: () => _openActions(context, state, record),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 把记录摊平成"日期标题 + 条目"的混合列表。
  List<Object> _buildItems(List<TransferRecord> records) {
    final List<Object> items = <Object>[];
    String? currentDay;
    for (final TransferRecord record in records) {
      final String day = Format.dayLabel(record.time);
      if (day != currentDay) {
        currentDay = day;
        items.add(day);
      }
      items.add(record);
    }
    return items;
  }

  /// 单条记录的操作面板：再次发送 / 打开所在目录 / 删除。
  void _openActions(BuildContext context, AppState state, TransferRecord record) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: WispColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: WispColors.line(sheetContext),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        record.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(sheetContext).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
              _ActionRow(
                icon: Icons.send_rounded,
                t1Icon: const WispT1Icon(T1Glyph.send, size: 18),
                label: '再次发送',
                hint: record.canResend
                    ? '把源文件放回待发清单'
                    : (record.direction == TransferDirection.outgoing
                        ? '源文件已不在原来的位置'
                        : '接收记录没有源文件'),
                enabled: record.canResend,
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  final String? error = await state.resendFromRecord(record);
                  if (error != null && context.mounted) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text(error)));
                  }
                },
              ),
              _ActionRow(
                icon: Icons.folder_open_rounded,
                label: '打开所在目录',
                hint: record.direction == TransferDirection.outgoing ? '源文件所在目录' : '接收保存的目录',
                enabled: true,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  state.openRecordFolder(record);
                },
              ),
              _ActionRow(
                icon: Icons.delete_outline_rounded,
                label: '删除这条记录',
                hint: '只删记录，不动文件',
                enabled: true,
                danger: true,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  state.removeHistory(record.id);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmClear(BuildContext context, AppState state) {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: WispColors.surface(dialogContext),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('清空记录'),
        content: const Text('只删除本机的历史记录，不影响已经传过去的文件。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              state.clearHistory();
              Navigator.of(dialogContext).pop();
            },
            child: const Text('清空', style: TextStyle(color: WispColors.danger)),
          ),
        ],
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.record, required this.onActions});

  final TransferRecord record;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final bool outgoing = record.direction == TransferDirection.outgoing;
    final Color tint = outgoing ? WispColors.teal : WispColors.success;
    return WispCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      radius: 20,
      onTap: onActions,
      // 右键 = 同一张操作面板；桌面用户不会去长按。
      onSecondaryTap: onActions,
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              outgoing ? Icons.north_east_rounded : Icons.south_west_rounded,
              size: 18,
              color: tint,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  record.summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 3),
                Text(
                  '${outgoing ? "发送给" : "接收自"} ${record.peerAlias} · ${Format.bytes(record.bytes)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(Format.clock(record.time), style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 3),
              AnimatedOpacity(
                opacity: 1,
                duration: WispMotion.fast,
                child: Text(
                  record.success ? '完成' : '中断',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: record.success ? WispColors.success : WispColors.warning,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 2),
          Icon(
            Icons.more_horiz_rounded,
            size: 18,
            color: WispColors.secondaryText(context).withValues(alpha: 0.55),
          ),
        ],
      ),
    );
  }
}

/// 底部面板里的一行操作：图标 + 标题 + 说明，不可用时整行变灰并给出原因。
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.hint,
    required this.enabled,
    required this.onTap,
    this.t1Icon,
    this.danger = false,
  });

  final IconData icon;
  final Widget? t1Icon;
  final String label;
  final String hint;
  final bool enabled;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final Color tint = danger ? WispColors.danger : WispColors.teal;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            child: Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: t1Icon ?? Icon(icon, size: 18, color: tint),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(label, style: Theme.of(context).textTheme.bodyLarge),
                      const SizedBox(height: 2),
                      Text(hint, style: Theme.of(context).textTheme.bodySmall),
                    ],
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
