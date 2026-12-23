import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/wisp_icons.dart';
import '../../services/desktop_service.dart';
import '../../state/app_state.dart';

/// 自绘标题栏（Windows）。
///
/// 系统原生 caption 已在原生层去掉（`WS_CAPTION` 移除，保留 thickframe
/// 缩放边框），标题条背景、标题与最小化 / 最大化 / 关闭三钮都由这里画，
/// 跟随应用内明暗主题，不再跟着 OS 主题割裂。
///
/// 拖曳交给系统标题条循环：点住标题带拖动、双击最大化，走
/// `windowStartDrag` 通道发 `WM_NCLBUTTONDOWN / HTCAPTION`。
/// 非 Windows 平台保留系统原生标题栏，这里不占高度。
class WispTitleBar extends StatelessWidget {
  const WispTitleBar({super.key});

  /// 标题条高度：标准 Windows 标题条 32，与 Ant 控件高同档。
  static const double kTitleBarHeight = 32;

  @override
  Widget build(BuildContext context) {
    // 自绘标题栏仅 Windows；macOS / Linux 保留系统原生标题栏，这里不占高度。
    if (DesktopService.platform != DesktopPlatform.windows) {
      return const SizedBox.shrink();
    }

    final bool maximized =
        context.select<AppState, bool>((AppState s) => s.windowMaximized);
    final Color foreground = WispColors.secondaryText(context);

    return Container(
      key: const ValueKey<String>('title-bar'),
      height: kTitleBarHeight,
      decoration: BoxDecoration(
        color: WispColors.chrome(context),
        border: Border(
          bottom: BorderSide(color: WispColors.line(context)),
        ),
      ),
      child: Row(
        children: <Widget>[
          // 左侧：应用图标 + 产品名。图标与轨顶不再重复，标题条是唯一品牌位。
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.asset(
                    'assets/icon/wisp_icon_1024.png',
                    width: 16,
                    height: 16,
                    filterQuality: FilterQuality.high,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Wisp',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1,
                    fontWeight: FontWeight.w400,
                    color: foreground,
                  ),
                ),
              ],
            ),
          ),
          // 拖曳区：吃掉标题带的拖动手势，右侧三钮各自拦截自己的点击。
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => DesktopService.startDragWindow(),
              onDoubleTap: () => DesktopService.toggleMaximizeWindow(),
            ),
          ),
          _CaptionButton(
            icon: Icons.remove,
            size: 14,
            tooltip: '最小化',
            onTap: DesktopService.minimizeWindow,
          ),
          _CaptionButton(
            icon: maximized ? Icons.filter_none : Icons.crop_square,
            size: 13,
            tooltip: maximized ? '还原' : '最大化',
            onTap: DesktopService.toggleMaximizeWindow,
          ),
          _CaptionButton(
            icon: WispIcons.close,
            size: 12,
            tooltip: '关闭',
            close: true,
            onTap: DesktopService.closeWindow,
          ),
        ],
      ),
    );
  }
}

/// 标题条按钮：46×32，常态透明、悬停浅底；关闭钮悬停翻红底白字。
class _CaptionButton extends StatefulWidget {
  const _CaptionButton({
    required this.icon,
    required this.size,
    required this.tooltip,
    required this.onTap,
    this.close = false,
  });

  final IconData icon;
  final double size;
  final String tooltip;
  final VoidCallback onTap;
  final bool close;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    if (widget.close && _hover) {
      bg = WispColors.dangerOf(context);
      fg = WispColors.onAccent(context);
    } else {
      bg = _hover ? WispColors.hover(context) : Colors.transparent;
      fg = WispColors.secondaryText(context);
    }

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 46,
            height: WispTitleBar.kTitleBarHeight,
            color: bg,
            child: Icon(widget.icon, size: widget.size, color: fg),
          ),
        ),
      ),
    );
  }
}
