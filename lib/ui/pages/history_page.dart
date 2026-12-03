import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/t1_icons.dart';
import '../../core/utils/format.dart';
import '../../models/transfer.dart';
import '../../state/app_state.dart';
import '../responsive.dart';
import '../wechat_metrics.dart';
import '../widgets/empty_state.dart';

/// 文件页，按微信 PC 的「文件传输助手」列表重做：
///
/// 头部 52（手机 44），下面是一条扁平的 全部/发送/接收 筛选，
/// 记录按天分组、行高 64、整行满宽无圆角卡片；手机同样结构，只是边距更小。
/// 筛选不是装饰：点一下只留那一类，再点「全部」复原。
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
    if (records.isEmpty && _filter != _HistoryFilter.all) {
      _filter = _HistoryFilter.all;
    }

    final int outgoing = records
        .where((TransferRecord r) => r.direction == TransferDirection.outgoing)
        .length;
    final int incoming = records.length - outgoing;
    final bool wide = isWideLayout(context);
    final double head = wide ? WechatMetrics.listHead : WechatMetrics.mobileHead;

    final String subtitle = records.isEmpty
        ? '还没有传输记录'
        : switch (_filter) {
            _HistoryFilter.all => '按天分组',
            _HistoryFilter.outgoing => '只看我发出去的',
            _HistoryFilter.incoming => '只看我收到的',
          };

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        // 桌面不再把三条筛选项拉成整屏三等分：微信的文件列表就是一条紧凑列表，
        // 宽度收在 760，右边留白，比一行字横跨 1100 更接近真实比例。
        constraints: BoxConstraints(maxWidth: wide ? 760 : double.infinity),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
        SizedBox(
          height: head,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            child: Row(
              children: <Widget>[
                Text(
                  '文件',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: WispColors.text(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: WispColors.secondaryText(context),
                    ),
                  ),
                ),
                if (records.isNotEmpty)
                  TextButton(
                    onPressed: () => _confirmClear(context, state),
                    style: TextButton.styleFrom(
                      foregroundColor: WispColors.secondaryText(context),
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('清空', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
        ),
        Container(
          height: 40,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: WispColors.line(context), width: 0.5),
            ),
          ),
          child: Row(
            children: <Widget>[
              if (wide) const SizedBox(width: 8),
              _filterTab(context, '全部', records.length, _HistoryFilter.all),
              _filterTab(context, '发送', outgoing, _HistoryFilter.outgoing),
              _filterTab(context, '接收', incoming, _HistoryFilter.incoming),
            ],
          ),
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
    );
  }

  Widget _filterTab(
    BuildContext context,
    String label,
    int count,
    _HistoryFilter filter,
  ) {
    final bool selected = _filter == filter;
    final Color tint =
        selected ? WispColors.accent(context) : WispColors.secondaryText(context);
    final Widget tab = Semantics(
      button: true,
      selected: selected,
      label: '只看$label',
      child: InkWell(
        onTap: () => setState(() => _filter = filter),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? WispColors.accent(context) : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: tint,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 11,
                  color: tint.withValues(alpha: selected ? 0.9 : 0.6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // 手机三等分是微信底部筛选的手感；桌面收成 84 宽一条，不再铺满整屏。
    return isWideLayout(context)
        ? SizedBox(width: 84, child: tab)
        : Expanded(child: tab);
  }

  Widget _list(
    BuildContext context,
    AppState state,
    List<TransferRecord> records,
  ) {
    final List<Object> items = _buildItems(records);
    return ListView.builder(
      padding: EdgeInsets.only(bottom: 24),
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final Object item = items[index];
        if (item is String) {
          return Container(
            height: WechatMetrics.sectionHead,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            color: WispColors.surfaceAlt(context),
            child: Text(
              item,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: WispColors.secondaryText(context),
              ),
            ),
          );
        }
        final TransferRecord record = item as TransferRecord;
        return _HistoryTile(
          record: record,
          onActions: () => _openActions(context, state, record),
        );
      },
    );
  }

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

  void _openActions(BuildContext context, AppState state, TransferRecord record) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: WispColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (BuildContext sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        record.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: WispColors.text(sheetContext),
                        ),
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
                hint: record.direction == TransferDirection.outgoing
                    ? '源文件所在目录'
                    : '接收保存的目录',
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
    final Color tint = outgoing ? WispColors.accent(context) : WispColors.successOf(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onActions,
        onSecondaryTap: onActions,
        child: Container(
          height: WechatMetrics.listRow,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: WispColors.line(context), width: 0.5),
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: WechatMetrics.iconBlock,
                height: WechatMetrics.iconBlock,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Icon(
                  outgoing ? Icons.north_east_rounded : Icons.south_west_rounded,
                  size: 19,
                  color: tint,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      record.summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: WispColors.text(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${outgoing ? "发送给" : "接收自"} ${record.peerAlias} · ${Format.bytes(record.bytes)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: WispColors.secondaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    Format.clock(record.time),
                    style: TextStyle(
                      fontSize: 11,
                      color: WispColors.secondaryText(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    record.success ? '完成' : '中断',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: record.success
                          ? WispColors.successOf(context)
                          : WispColors.warningOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.more_horiz_rounded,
                size: 18,
                color: WispColors.secondaryText(context).withValues(alpha: 0.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
    final Color tint = danger ? WispColors.danger : WispColors.accent(context);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            height: WechatMetrics.settingsRow,
            child: Row(
              children: <Widget>[
                Container(
                  width: WechatMetrics.iconBlock,
                  height: WechatMetrics.iconBlock,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: t1Icon ?? Icon(icon, size: 18, color: tint),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          color: WispColors.text(context),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        hint,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: WispColors.secondaryText(context),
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
  }
}
