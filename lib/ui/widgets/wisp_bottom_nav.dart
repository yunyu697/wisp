import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';
import '../../core/design/t1_icons.dart';
import '../../core/design/wisp_icons.dart';
import '../../state/app_state.dart';
import '../wechat_metrics.dart';

class WispNavItem {
  const WispNavItem(this.label, this.glyph);
  final String label;
  final IconData glyph;
}

/// 四个导航项，底栏与侧栏共用，保证两套导航完全一致。
///
/// 信息架构照设计稿（design/01-main-desktop.png）：
/// 会话 / 联系人 / 文件 / 设置。设备发现收进「会话 → 新消息」，
/// 发文件走会话与传输流程，不再各占一个导航位。
const List<WispNavItem> wispNavItems = <WispNavItem>[
  WispNavItem('会话', WispIcons.chat),
  WispNavItem('联系人', WispIcons.users),
  WispNavItem('文件', WispIcons.arrowsDownUp),
  WispNavItem('设置', WispIcons.gearSix),
];

/// 「会话」在导航里的位置，未读角标挂在它上面。
const int kMessagesNavIndex = 0;

/// 底栏尺寸常量。
///
/// 图标 + 文字这一组内容高 [_contentHeight]，高亮块高 [_pillHeight]，
/// 两者都居中于 [_barHeight]，因此高亮块必然完整包住图标和文字。
const double _barHeight = 60;
const double _iconSize = 22;
const double _labelGap = 3;
const double _labelHeight = 13;
const double _contentHeight = 26 + _labelGap + _labelHeight;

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
              Stack(
                // 图标不做缩放回弹：easeOutBack 会在 180ms 里先冲过头再弹回，
                // 四栏连点时看起来就是“跳”。微信只换颜色，尺寸始终不变。
                clipBehavior: Clip.none,
                children: <Widget>[
                  AnimatedContainer(
                    duration: WispMotion.instant,
                    width: 38,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? WispColors.selection(context)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      item.glyph,
                      size: _iconSize,
                      color: color,
                    ),
                  ),
                  if (badge > 0)
                    Positioned(
                      right: -3,
                      top: -5,
                      child: _NavBadge(count: badge),
                    ),
                ],
              ),
              const SizedBox(height: _labelGap),
              AnimatedDefaultTextStyle(
                duration: WispMotion.instant,
                // 字重不随选中变化：500→600 会让文字宽度微变，整格跟着重排，
                // 看起来和图标回弹是同一类“跳”。只让颜色渐变。
                style: (Theme.of(context).textTheme.labelMedium ?? const TextStyle()).copyWith(
                  fontSize: 11,
                  height: 1.15,
                  fontWeight: FontWeight.w500,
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

/// 桌面侧栏：微信 PC 的纯图标轨，但按新视觉层重做。
///
/// 64 宽、48 命中区、24 图标；选中是完整胶囊，不是一块淡绿方块。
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
    final Color railBg = isDark ? WispColors.darkBg : WispColors.lightBg;
    final Color accent = WispColors.accent(context);
    final String me = context.watch<AppState>().settings.alias.trim();

    return Container(
      width: WechatMetrics.rail,
      decoration: BoxDecoration(
        color: railBg,
        border: Border(
          right: BorderSide(
            color: WispColors.line(context).withValues(alpha: 0.8),
          ),
        ),
      ),
      child: SafeArea(
        child: Column(
          children: <Widget>[
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: const WispT1AppIcon(size: 28),
            ),
            const SizedBox(height: 18),
            for (int i = 0; i < wispNavItems.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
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
              padding: const EdgeInsets.only(bottom: 16),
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
                    width: 34,
                    height: 34,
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

/// 48×48 图标块：微信 PC 侧栏的最小单元，没有文字标签。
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
          borderRadius: BorderRadius.circular(12),
          hoverColor: WispColors.hover(context),
          onTap: onTap,
          child: AnimatedContainer(
            duration: WispMotion.instant,
            curve: WispMotion.enter,
            width: WechatMetrics.railCell,
            height: WechatMetrics.railCell,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: selected ? WispColors.selection(context) : Colors.transparent,
            ),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: <Widget>[
                Icon(
                  item.glyph,
                  size: WechatMetrics.railIcon,
                  color: selected
                      ? accent
                      : WispColors.secondaryText(context)
                          .withValues(alpha: 0.72),
                ),
                if (badge > 0)
                  Positioned(right: 3, top: 3, child: _NavBadge(count: badge)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
