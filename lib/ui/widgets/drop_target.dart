import 'package:flutter/widgets.dart';

import '../../services/drop_targets.dart';

/// 给某一行（会话 / 联系人 / 附近设备）登记"可以接住拖进来的文件"。
///
/// 只负责上报位置，不处理视觉反馈：Windows 的文件拖拽由系统绘制拖拽光标，
/// 应用里再加一层高亮反而会和系统光标打架，而且松手前根本收不到事件。
///
/// 用法：把整行包起来，[peerKey] 给对端的稳定标识（fingerprint）。
class WispDropTarget extends StatefulWidget {
  const WispDropTarget({
    super.key,
    required this.peerKey,
    required this.child,
  });

  final String peerKey;
  final Widget child;

  @override
  State<WispDropTarget> createState() => _WispDropTargetState();
}

class _WispDropTargetState extends State<WispDropTarget> {
  Rect? _rect() {
    if (!mounted) return null;
    final RenderObject? ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) return null;
    return ro.localToGlobal(Offset.zero) & ro.size;
  }

  @override
  void initState() {
    super.initState();
    WispDropTargets.register(this, widget.peerKey, _rect);
  }

  @override
  void didUpdateWidget(WispDropTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 会话列表会复用同一行来显示另一台设备（同一个位置、不同的 peerKey），
    // 不重登就会把文件发给上一台。
    if (oldWidget.peerKey != widget.peerKey) {
      WispDropTargets.register(this, widget.peerKey, _rect);
    }
  }

  @override
  void dispose() {
    WispDropTargets.unregister(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
