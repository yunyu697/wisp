import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';
import '../../core/design/t1_icons.dart';
import '../../state/app_state.dart';
import '../wechat_metrics.dart';

class WispNavItem {
  const WispNavItem(this.label, this.glyph);
  final String label;
  final T1Glyph glyph;
}

/// 四个导航项，底栏与侧栏共用，保证两套导航完全一致。
///
/// 信息架构照设计稿（design/01-main-desktop.png）：
/// 会话 / 联系人 / 文件 / 设置。设备发现收进「会话 → 新消息」，
/// 发文件走会话与传输流程，不再各占一个导航位。
const List<WispNavItem> wispNavItems = <WispNavItem>[
  WispNavItem('会话', T1Glyph.chat),
  WispNavItem('联系人', T1Glyph.devices),
  WispNavItem('文件', T1Glyph.transfers),
  WispNavItem('设置', T1Glyph.settings),
];

/// 「会话」在导航里的位置，未读角标挂在它上面。
const int kMessagesNavIndex = 0;

/// 底栏尺寸常量。
///
/// 图标 + 文字这一组内容高 [_contentHeight]，高亮块高 [_pillHeight]，
/// 两者都居中于 [_barHeight]，因此高亮块必然完整包住图标和文字。
const double _barHeight = 56;
const double _iconSize = 20;
const double _labelGap = 3;
const double _labelHeight = 12;
const double _contentHeight = _iconSize + _labelGap + _labelHeight;

/// 微信式底栏：白底、四等分，选中项只变绿色图标和文字，没有填充胶囊。
class WispBottomNav extends StatelessWidget {
  const WispBottomNav({
    super.key,
    required this.index,
    required this.onChanged,
    this.unread = 0,
  });

  final int index;
  final ValueChanged<int> onChanged;

  /// 「会话」上的未读数，0 表示不显示角标。
  final int unread;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color surface = isDark ? const Color(0xFF111A1B) : Colors.white;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
        child: Container(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          decoration: BoxDecoration(
            color: surface.withValues(alpha: isDark ? 0.86 : 0.82),
            border: Border(top: BorderSide(color: WispColors.line(context))),
          ),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              return SizedBox(
                height: _barHeight,
                child: Row(
                  children: List<Widget>.generate(wispNavItems.length, (int i) {
                    final bool selected = i == index;
                    return Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (i == index) return;
                          HapticFeedback.selectionClick();
                          onChanged(i);
                        },
                        child: _NavCell(
                          item: wispNavItems[i],
                          selected: selected,
                          badge: i == kMessagesNavIndex ? unread : 0,
                        ),
                      ),
                    );
                  }),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NavCell extends StatelessWidget {
  const _NavCell({required this.item, required this.selected, this.badge = 0});

  final WispNavItem item;
  final bool selected;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final Color accent = WispColors.accent(context);
    final Color idle = WispColors.secondaryText(context);
    final Color color = selected ? accent : idle;

    return SizedBox(
      height: _barHeight,
      child: Align(
        alignment: Alignment.center,
        child: SizedBox(
          // 内容高度写死为 _contentHeight，位置就完全可预测——
          // 高亮块按同样的中心对齐，必然完整包住图标和文字。
          height: _contentHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedScale(
                scale: selected ? 1.0 : 0.92,
                duration: WispMotion.fast,
                curve: WispMotion.emphasis,
                child: Stack(
                  // 角标故意探出图标边界，不能被裁掉。
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    ColorFiltered(
                      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                      child: WispT1Icon(item.glyph, size: _iconSize),
                    ),
                    if (badge > 0)
                      Positioned(
                        right: -8,
                        top: -5,
                        child: _NavBadge(count: badge),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: _labelGap),
              AnimatedDefaultTextStyle(
                duration: WispMotion.fast,
                // 从主题派生，保证字体/字重跟全局一致（而不是写死一个裸 TextStyle）。
                style: (Theme.of(context).textTheme.labelMedium ?? const TextStyle()).copyWith(
                  fontSize: 10.5,
                  height: 1.1,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                  letterSpacing: 0,
                ),
                child: SizedBox(
                  height: _labelHeight,
                  child: Text(item.label, textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 未读角标。超过 99 显示 99+，否则数字会撑宽到盖住旁边的图标。
class _NavBadge extends StatelessWidget {
  const _NavBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final String label = count > 99 ? '99+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 15),
      height: 15,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: WispColors.danger,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WispColors.surface(context), width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          height: 1,
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

/// 桌面侧栏：照微信 PC 做成 56px 的纯图标轨。
///
/// 不写文字标签，导航块 44×44、图标 22；选中只给浅绿底和主色图标。
/// 栏底是头像，点它等同切到设置（微信里点头像是「我」）。
class WispNavRail extends StatelessWidget {
  const WispNavRail({
    super.key,
    required this.index,
    required this.onChanged,
    this.unread = 0,
    this.onProfile,
  });

  final int index;
  final ValueChanged<int> onChanged;

  /// 「会话」上的未读数，0 表示不显示角标。
  final int unread;

  /// 点头像的行为；为空时只显示提示。
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color surface = isDark ? const Color(0xFF111A1B) : Colors.white;
    final Color accent = WispColors.accent(context);
    final String me = context.watch<AppState>().settings.alias.trim();

    return Container(
      width: WechatMetrics.rail,
      decoration: BoxDecoration(
        color: surface,
        border: Border(right: BorderSide(color: WispColors.line(context))),
      ),
      child: SafeArea(
        child: Column(
          children: <Widget>[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: const WispT1AppIcon(size: 32),
            ),
            const SizedBox(height: 14),
            for (int i = 0; i < wispNavItems.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _RailCell(
                  item: wispNavItems[i],
                  selected: i == index,
                  badge: i == kMessagesNavIndex ? unread : 0,
                  accent: accent,
                  onTap: () {
                    if (i == index) return;
                    HapticFeedback.selectionClick();
                    onChanged(i);
                  },
                ),
              ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Tooltip(
                message: me.isEmpty ? '我的设备' : me,
                child: GestureDetector(
                  onTap: () {
                    if (index == 3) return;
                    HapticFeedback.selectionClick();
                    if (onProfile != null) {
                      onProfile!.call();
                    } else {
                      onChanged(3);
                    }
                  },
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: WispColors.brandGradient,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      me.isEmpty ? 'W' : me.characters.first.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        height: 1,
                        fontWeight: FontWeight.w700,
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

/// 44×44 图标块：微信 PC 侧栏的最小单元，没有文字标签。
class _RailCell extends StatelessWidget {
  const _RailCell({
    required this.item,
    required this.selected,
    required this.badge,
    required this.accent,
    required this.onTap,
  });

  final WispNavItem item;
  final bool selected;
  final int badge;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: item.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: AnimatedContainer(
            duration: WispMotion.fast,
            curve: WispMotion.emphasis,
            width: WechatMetrics.railCell,
            height: WechatMetrics.railCell,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              color: selected ? accent.withValues(alpha: 0.10) : Colors.transparent,
            ),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: <Widget>[
                WispT1Icon(
                  item.glyph,
                  size: WechatMetrics.railIcon,
                  opacity: selected ? 1 : 0.72,
                ),
                if (badge > 0)
                  Positioned(right: 4, top: 4, child: _NavBadge(count: badge)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
