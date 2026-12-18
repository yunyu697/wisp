import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';
import 'wisp_motion.dart';

/// 空态的两种语气。
///
/// [brand] 用于「这里将来会有东西，先做一步」的主路径空态（会话、聊天）；
/// [neutral] 用于「查不到 / 已清空」这类结果空态，不该抢注意力。
enum EmptyTone { brand, neutral }

/// 空状态：一个软色方标 + 一句主文案 + 一句说明 + 最多两个操作。
///
/// 上一版是「灰色圆圈 + 三行小字」，读起来像报错提示；改成
/// 品牌软色方标 + 更大的标题 + 可点的主操作，空态本身也能推进任务。
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
    this.secondary,
    this.tone = EmptyTone.neutral,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// 主操作，通常是 FilledButton。
  final Widget? action;

  /// 次操作，通常是低权重文字按钮。
  final Widget? secondary;

  final EmptyTone tone;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        // 矮容器（横屏侧栏、窄窗）自动降级：小标＋收紧间距＋收掉次操作，
        // 避免空态在小窗口里溢出成黄黑条。
        final bool tight = box.maxHeight.isFinite && box.maxHeight < 260;
        final bool small = compact || tight;
        final bool brand = tone == EmptyTone.brand;
        final Color markBg = brand
            ? WispColors.accent(context).withValues(alpha: 0.10)
            : WispColors.surfaceAlt(context);
        final Color markFg = brand
            ? WispColors.accent(context)
            : WispColors.secondaryText(context);
        final double markSize = small ? 52 : 64;

        final Widget card = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: markSize,
                height: markSize,
                decoration: BoxDecoration(
                  color: markBg,
                  borderRadius: BorderRadius.circular(small ? 16 : 20),
                ),
                child: Icon(icon, size: small ? 22 : 26, color: markFg),
              ),
              SizedBox(height: small ? 14 : 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontSize: small ? 16 : 17,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
              ),
              if (subtitle != null) ...<Widget>[
                const SizedBox(height: 7),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  maxLines: tight ? 2 : null,
                  overflow: tight ? TextOverflow.ellipsis : null,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        height: 1.6,
                        color: WispColors.secondaryText(context)
                            .withValues(alpha: 0.92),
                      ),
                ),
              ],
              if (action != null) ...<Widget>[
                SizedBox(height: small ? 16 : 20),
                action!,
              ],
              if (secondary != null && !tight) ...<Widget>[
                // 两个操作之间留 8：4 太挤，主次两个按钮会像在同一条里，
                // 且命中区贴在一起容易点错（2.5.27 界面自查 WA-26）。
                const SizedBox(height: 8),
                secondary!,
              ],
            ],
          ),
        );

        // 高度只够部分内容时改为可滚动，宁可让用户滑一下，也不要画黄黑条。
        if (tight) {
          return WispRise(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: box.maxHeight >= 32 ? box.maxHeight - 32 : 0,
                ),
                child: Center(child: card),
              ),
            ),
          );
        }

        return Center(
          child: WispRise(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 28),
              child: card,
            ),
          ),
        );
      },
    );
  }
}

/// 区块小标题：左标题 + 右操作。
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(4, 22, 4, 10),
  });

  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: <Widget>[
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
