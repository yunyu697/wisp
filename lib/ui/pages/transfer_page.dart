import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';
import '../../core/design/t1_icons.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/utils/format.dart';
import '../../models/device.dart';
import '../../models/transfer.dart';
import '../../state/app_state.dart';
import '../widgets/device_tile.dart';
import '../widgets/progress_ring.dart';
import '../widgets/wisp_card.dart';

/// 传输页：一个会话的完整视图。
///
/// 从"点击发送"到"完成"是一条不被打断的路径，
/// 所以这里用全屏路由而不是弹窗，避免误触关闭导致用户以为传输中止。
class TransferPage extends StatelessWidget {
  const TransferPage({super.key, required this.session});

  final TransferSession session;

  /// 失败后只重发一个文件：整批重来对用户是最贵的选项，
  /// 而续传让"只补这一个"变得很便宜——已经传完的文件不会被重传。
  Future<void> _resendOne(
    BuildContext context,
    AppState state,
    TransferSession session,
    TransferFile file,
  ) async {
    WispDevice? device;
    for (final WispDevice d in state.devices) {
      if (d.ip == session.peerIp) {
        device = d;
        break;
      }
    }
    final WispDevice? target = device;
    if (target == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('${session.peerAlias} 现在不在附近，等它上线再重发')));
      return;
    }
    Navigator.of(context).maybePop();
    final String? error = await state.sendTo(target, files: <TransferFile>[file]);
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final bool finished = session.status.isFinished;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _TopBar(
              onClose: () => Navigator.of(context).maybePop(),
              status: session.status,
            ),
            Expanded(
              // 滚动视图仍铺满高度；只把内部内容居中限宽，
              // 避免横屏时环形/统计/文件列表被横向拉散（竖屏宽度不足 640，无影响）。
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      children: <Widget>[
                        _PeerHeader(session: session),
                        const SizedBox(height: 26),
                        ProgressRing(
                          progress: session.progress,
                          size: 210,
                          strokeWidth: 13,
                          child: _RingContent(session: session),
                        ),
                        const SizedBox(height: 22),
                        _StatsRow(session: session),
                        const SizedBox(height: 26),
                        _FileList(
                          session: session,
                          onResendFile: session.status == TransferStatus.failed &&
                                  session.direction == TransferDirection.outgoing
                              ? (TransferFile file) =>
                                  _resendOne(context, state, session, file)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: finished
                      ? SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(42),
                            ),
                            child: Text(session.status == TransferStatus.completed
                                ? '完成'
                                : '返回'),
                          ),
                        )
                      : SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await state.cancelSession(session);
                              if (context.mounted) {
                                Navigator.of(context).maybePop();
                              }
                            },
                            icon: const Icon(WispIcons.close, size: 16),
                            label: const Text('取消传输'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(42),
                              foregroundColor: WispColors.secondaryText(context),
                              side: BorderSide(color: WispColors.line(context)),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onClose, required this.status});

  final VoidCallback onClose;
  final TransferStatus status;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 16, 6),
      child: Row(
        children: <Widget>[
          IconButton(
            onPressed: onClose,
            icon: const Icon(WispIcons.caretDown, size: 24),
          ),
          const Spacer(),
          AnimatedSwitcher(
            duration: WispMotion.fast,
            child: Text(
              status.label,
              key: ValueKey<String>(status.label),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: WispColors.secondaryText(context),
                  ),
            ),
          ),
          const Spacer(),
          const SizedBox(width: 40),
        ],
      ),
    );
  }
}

class _PeerHeader extends StatelessWidget {
  const _PeerHeader({required this.session});

  final TransferSession session;

  @override
  Widget build(BuildContext context) {
    final bool outgoing = session.direction == TransferDirection.outgoing;
    return Column(
      children: <Widget>[
        DeviceAvatar(kind: session.peerKind, size: 54, name: session.peerAlias),
        const SizedBox(height: 10),
        Text(
          session.peerAlias,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            color: WispColors.text(context),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          outgoing ? '正在发送到 ${session.peerIp}' : '来自 ${session.peerIp}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _RingContent extends StatelessWidget {
  const _RingContent({required this.session});

  final TransferSession session;

  @override
  Widget build(BuildContext context) {
    final bool done = session.status == TransferStatus.completed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AnimatedSwitcher(
          duration: WispMotion.base,
          child: done
              ? Icon(WispIcons.check,
                  key: ValueKey<bool>(true), size: 24, color: WispColors.successOf(context))
              : const WispT1Icon(T1Glyph.transfers,
                  key: ValueKey<bool>(false), size: 24),
        ),
        const SizedBox(height: 6),
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: session.progress),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          builder: (BuildContext context, double v, Widget? _) => Text(
            '${(v * 100).round()}%',
            style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          done ? '已送达' : Format.speed(session.bytesPerSecond),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.session});

  final TransferSession session;

  @override
  Widget build(BuildContext context) {
    final Duration? remaining = session.remaining;
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _Stat(
                label: '已传输',
                value:
                    '${Format.bytes(session.doneBytes)} / ${Format.bytes(session.totalBytes)}',
              ),
            ),
            Container(width: 1, height: 30, color: WispColors.line(context)),
            Expanded(
              child: _Stat(
                label: '剩余时间',
                value: session.status == TransferStatus.completed
                    ? '—'
                    : (remaining == null ? '估算中' : Format.duration(remaining)),
              ),
            ),
          ],
        ),
        // 续传了多少必须说：用户看到进度条从 0 跳到 87% 时，不解释一句
        // 会以为是界面错乱；而真正想知道的是"这次省掉了多少流量"。
        if (session.resumedBytes > 0) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            '已续传 ${Format.bytes(session.resumedBytes)}，这部分没有重传',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ] else if (session.resumableBytes > 0 &&
            !session.status.isFinished) ...<Widget>[
          // 还没推一个字节的时候就得说清楚：对方那边留着多少。
          // 否则用户看到进度从 87% 开始，以为是自己记错了。
          const SizedBox(height: 12),
          Text(
            '对方已留着 ${Format.bytes(session.resumableBytes)}，这次从断点接着传',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Text(value, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 3),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}

class _FileList extends StatelessWidget {
  const _FileList({required this.session, this.onResendFile});

  final TransferSession session;
  final void Function(TransferFile file)? onResendFile;

  @override
  Widget build(BuildContext context) {
    return WispCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Column(
        children: <Widget>[
          for (int i = 0; i < session.files.length; i++) ...<Widget>[
            _FileRow(
              file: session.files[i],
              onResend: onResendFile == null ||
                      session.files[i].sent >= session.files[i].size ||
                      session.files[i].path == null
                  ? null
                  : () => onResendFile!(session.files[i]),
            ),
            if (i != session.files.length - 1) const SizedBox(height: 2),
          ],
        ],
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.file, this.onResend});

  final TransferFile file;

  /// 只有失败会话里没传完的文件才给这个出口。
  final VoidCallback? onResend;

  @override
  Widget build(BuildContext context) {
    final Color tint = FileKind.colorFor(file.name);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(FileKind.iconFor(file.name), size: 18, color: tint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 6),
                SlimProgress(value: file.progress),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            Format.bytes(file.size),
            style: Theme.of(context).textTheme.labelMedium,
          ),
          if (onResend != null) ...<Widget>[
            const SizedBox(width: 4),
            TextButton(
              onPressed: onResend,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('重发这个', style: TextStyle(fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }
}
