import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';

/// 无底图标按钮：静止时只有字形，悬停才浮出一层软底，按下再实一档。
///
/// 输入区上一版给「＋」和剪贴板各垫了一块 36px 的常驻软底方块，
/// 在 36px 尺寸下读起来像上世纪工具栏按钮；改成悬停反馈后，
/// 输入区只剩一条输入框 + 一个发送球，视觉噪音少一半。
class SoftIconButton extends StatefulWidget {
  const SoftIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.size = 36,
    this.iconSize = 19,
    this.color,
    this.radius = 10,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;

  /// 默认用次级文字色；传了就按传入色（例如强调色）。
  final Color? color;
  final double radius;

  @override
  State<SoftIconButton> createState() => _SoftIconButtonState();
}

class _SoftIconButtonState extends State<SoftIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onPressed != null;
    final Color fg = widget.color ?? WispColors.secondaryText(context);
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) {
          if (enabled) setState(() => _hover = true);
        },
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: widget.size,
            height: widget.size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: enabled && _hover
                  ? WispColors.hover(context)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(widget.radius),
            ),
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: enabled ? fg : fg.withValues(alpha: 0.45),
            ),
          ),
        ),
      ),
    );
  }
}
