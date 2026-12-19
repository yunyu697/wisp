import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/utils/format.dart';
import '../../models/transfer.dart';

/// 会话内的传输进度条（收发共用）。
///
/// 自查发现的三种进度观感里，接收方向在应用内是**完全没有**的：只有一条
/// 桌面通知卡，窗口开着就什么都看不到。这里给收发同一条进度，会话列表的
/// 副标题也读同一个 session；发送时的全屏传输页保留为"详情页"。
class TransferBanner extends StatelessWidget {
  const TransferBanner({
    super.key,
    required this.session,
    this.onTap,
    this.onCancel,
  });

  final TransferSession session;
  final VoidCallback? onTap;

  /// 只有出站给取消按钮：接收方中途断开要和协议里的 /cancel 对齐，
  /// 不属于这次修复的范围，宁可不给一个按了没反应的按钮。
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final bool outgoing = session.direction == TransferDirection.outgoing;
    final Color tint =
        outgoing ? WispColors.teal : WispColors.successOf(context);
    final int percent = (session.progress * 100).clamp(0, 100).round();
    final String speed = session.bytesPerSecond > 0
        ? ' · ${Format.bytes(session.bytesPerSecond)}/s'
        : '';
    final String title =
        outgoing ? '正在发给 ${session.peerAlias}' : '正在接收 ${session.peerAlias} 的文件';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      child: Material(
        color: tint.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tint.withValues(alpha: 0.18)),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    outgoing
                        ? WispIcons.arrowUpRight
                        : WispIcons.arrowDownLeft,
                    size: 16,
                    color: tint,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: session.progress.clamp(0.0, 1.0),
                          minHeight: 4,
                          backgroundColor: tint.withValues(alpha: 0.16),
                          valueColor: AlwaysStoppedAnimation<Color>(tint),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${session.files.length} 个文件 · $percent%$speed',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (onCancel != null)
                  IconButton(
                    tooltip: '取消传输',
                    onPressed: onCancel,
                    icon: const Icon(WispIcons.close, size: 16),
                    color: WispColors.secondaryText(context),
                    padding: const EdgeInsets.all(6),
                    constraints:
                        const BoxConstraints(minWidth: 30, minHeight: 30),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 会话列表副标题用的一句话进度：没有进度就返回 null，调用方照旧显示预览。
String? transferProgressLine(TransferSession session) {
  final int percent = (session.progress * 100).clamp(0, 100).round();
  final bool outgoing = session.direction == TransferDirection.outgoing;
  return '${outgoing ? "正在发送" : "正在接收"} · $percent%';
}
