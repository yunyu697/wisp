import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/t1_icons.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/utils/format.dart';
import '../../models/transfer.dart';
import '../../state/app_state.dart';
import '../responsive.dart';
import '../ant_metrics.dart';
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
    final double head = wide ? AntMetrics.listHead : AntMetrics.mobileHead;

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
        // 宽度收在阅读页统一令牌 760，右边留白，比一行字横跨 1100 更接近真实比例。
        constraints: BoxConstraints(maxWidth: wide ? kReadingContentWidth : double.infinity),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
        SizedBox(
          height: head,
          child: Padding(
            padding: EdgeInsets.fromLTRB(wide ? 20 : 16, 0, 12, 0),
            child: Row(
              children: <Widget>[
                Text(
                  '文件',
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
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: WispColors.secondaryText(context),
                    ),
                  ),
                ),
                if (records.isNotEmpty)
                  TextButton(
                    onPressed: () => _confirmClear(context, state),
                    style: TextButton.styleFrom(
                      foregroundColor: WispColors.secondaryText(context),
                      // 触屏（窄屏单栏）给到 32：30 差 2 像素也仍然是「点不准」，
                      // 而 32 是 DPP §7.4 的触屏下限。桌面保持 30 的紧凑感。
                      minimumSize: Size(0, wide ? 30 : 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                        '清空',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(wide ? 16 : 12, 0, wide ? 16 : 12, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: wide ? 296 : double.infinity,
              // 容器 32 + 内边距 2×2 时里面只剩 28，触屏按不够 32；
              // 触屏把外层抬到 36，内格正好 32（WA-25）。
              height: wide ? 32 : 36,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  // Ant Segmented：容器是 4% 灰底，选中项才是白块。
                  color: WispColors.hover(context),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: <Widget>[
                    _filterTab(context, '全部', records.length, _HistoryFilter.all),
                    _filterTab(context, '发送', outgoing, _HistoryFilter.outgoing),
                    _filterTab(context, '接收', incoming, _HistoryFilter.incoming),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: records.isEmpty
              ? const EmptyState(
                  icon: WispIcons.clockCounterClockwise,
                  title: '传输完成后会留在这里',
                  subtitle: '记录只存在本机，随时可以清空。',
                )
              : visible.isEmpty
                  ? EmptyState(
                      icon: WispIcons.funnelSimpleX,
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
      child: Material(
        color: selected ? WispColors.surface(context) : Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          onTap: () => setState(() => _filter = filter),
          borderRadius: BorderRadius.circular(4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              boxShadow: selected
                  ? const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x0F000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: tint,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 12,
                    color: tint.withValues(alpha: selected ? 0.9 : 0.6),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Expanded(child: tab);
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
          // 日期分组头：Ant 的列表分组标题是纯文字（12 号、三档灰），
          // 不套白条——白条会和下面的白卡连成一片，看不出分组。
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Text(
              item,
              style: TextStyle(
                fontSize: 12,
                height: 20 / 12,
                fontWeight: FontWeight.w500,
                color: WispColors.tertiaryText(context),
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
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
              // 断在半路的那条记录，「继续」比「再次发送」少两步：
              // 不用挑设备、不用回待发清单，对端已经收下的部分也不会重传。
              // 因此它排在第一位；能用的时候才出现，避免把菜单撑长。
              if (state.canContinueRecord(record))
                _ActionRow(
                  icon: WispIcons.arrowClockwise,
                  label: '继续传输',
                  hint: '从 ${record.peerAlias} 收下的地方接着传',
                  enabled: true,
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    final String? error = await state.continueRecord(record);
                    if (error != null && context.mounted) {
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text(error)));
                    }
                  },
                ),
              _ActionRow(
                icon: WispIcons.paperPlaneTilt,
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
                icon: WispIcons.folderOpen,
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
                icon: WispIcons.trash,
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
            child: Text(
              '清空',
              style: TextStyle(color: WispColors.dangerOf(context)),
            ),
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

  /// 行首图标按文件类型给，不再用「发送/接收方向」当图标：
  /// 方向在副标题里已经写明，同一个图标反复上色只会让列表变花。
  IconData _fileIcon(String name) {
    final String lower = name.toLowerCase();
    if (lower.endsWith('.pdf')) return WispIcons.filePdf;
    if (RegExp(r'\.(png|jpe?g|gif|webp|heic|bmp)$').hasMatch(lower)) {
      return WispIcons.image;
    }
    if (RegExp(r'\.(mp4|mov|mkv|avi)$').hasMatch(lower)) {
      return WispIcons.filmSlate;
    }
    if (RegExp(r'\.(zip|7z|rar|tar|gz)$').hasMatch(lower)) {
      return WispIcons.fileZip;
    }
    if (RegExp(r'\.(txt|md|csv|log)$').hasMatch(lower)) {
      return WispIcons.fileText;
    }
    return WispIcons.file;
  }

  @override
  Widget build(BuildContext context) {
    final bool outgoing = record.direction == TransferDirection.outgoing;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        // Ant Card：白面 + 1px 描边，靠列表间距分条，不靠投影。
        color: WispColors.surface(context),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onActions,
          onSecondaryTap: onActions,
          borderRadius: BorderRadius.circular(8),
          hoverColor: WispColors.hover(context),
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: WispColors.line(context)),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: AntMetrics.iconBlock,
                  height: AntMetrics.iconBlock,
                  decoration: BoxDecoration(
                    color: WispColors.surfaceAlt(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    _fileIcon(record.summary),
                    size: 16,
                    color: WispColors.secondaryText(context),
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
                          fontWeight: FontWeight.w500,
                          color: WispColors.text(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${outgoing ? "发送给" : "接收自"} ${record.peerAlias} · ${Format.bytes(record.bytes)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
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
                        fontSize: 12,
                        color: WispColors.secondaryText(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: (record.success
                                ? WispColors.successOf(context)
                                : WispColors.warningOf(context))
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        record.success ? '完成' : '中断',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: record.success
                              ? WispColors.successOf(context)
                              : WispColors.warningOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 4),
                Icon(
                  WispIcons.dotsThree,
                  size: 18,
                  color: WispColors.secondaryText(context).withValues(alpha: 0.5),
                ),
              ],
            ),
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
    final Color tint = danger ? WispColors.dangerOf(context) : WispColors.accent(context);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: AntMetrics.settingsRow,
            child: Row(
              children: <Widget>[
                Container(
                  width: AntMetrics.iconBlock,
                  height: AntMetrics.iconBlock,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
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
                          fontSize: 12,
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
