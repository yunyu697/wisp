import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';
import '../../core/design/wisp_icons.dart';
import '../../state/app_state.dart';

class WispNavItem {
  const WispNavItem(this.label, this.glyph);
  final String label;
  final IconData glyph;
}

/// 四个导航项，底栏与侧栏共用，保证两套导航完全一致。
///
/// 信息架构照设计稿：会话 / 联系人 / 文件 / 设置。设备发现收进
/// 「会话 → 新消息」，发文件走会话与传输流程，不再各占一个导航位。
const List<WispNavItem> wispNavItems = <WispNavItem>[
  WispNavItem('会话', WispIcons.chat),
  WispNavItem('联系人', WispIcons.users),
  WispNavItem('文件', WispIcons.folderOpen),
  WispNavItem('设置', WispIcons.gearSix),
];

/// 「会话」在导航里的位置，未读角标挂在它上面。
const int kMessagesNavIndex = 0;

// ---- 桌面图标轨的几何（对照稿实测：轨 54 / 项 42 / 圆角 16 / 间距 6）----
/// 轨道总宽。42 的方块 + 左右各 6 的边距。
const double kRailWidth = 54;
const double kRailItemSize = 42;
const double kRailItemRadius = 16;
const double kRailGap = 6;
const double kRailIcon = 20;
/// 兼容旧断言里的名字：轨道不再有收起态，两者同值。
const double kSiderWidth = kRailWidth;
const double kSiderCollapsedWidth = kRailWidth;

/// 手机底栏：Ant Design Mobile TabBar 的 50 高结构。
const double _tabBarHeight = 50;
const double _tabIconSize = 22;

/// 手机底栏：白底、顶部 1px 分隔线、四等分，选中项换主色 + 图标微放大。
///
/// 与桌面侧栏是同一套 Ant Menu 语义（选中 = colorPrimary），
/// 但不做 Ant Mobile 的渐变遮罩——窗口内的底栏不需要。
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
    return Container(
      decoration: BoxDecoration(
        color: WispColors.surface(context),
        border: Border(top: BorderSide(color: WispColors.line(context))),
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: SizedBox(
        height: _tabBarHeight,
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
                child: _TabCell(
                  item: wispNavItems[i],
                  selected: selected,
                  badge: i == kMessagesNavIndex ? unread : 0,
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _TabCell extends StatelessWidget {
  const _TabCell({required this.item, required this.selected, this.badge = 0});

  final WispNavItem item;
  final bool selected;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final Color color =
        selected ? WispColors.accent(context) : WispColors.secondaryText(context);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            // 选中只换色：Ant TabBar 不缩放图标、不改字重，尺寸抖动会
            // 让四格连点时看起来在“跳”。
            Icon(item.glyph, size: _tabIconSize, color: color),
            if (badge > 0)
              Positioned(right: -6, top: -4, child: WispBadge(count: badge)),
          ],
        ),
        const SizedBox(height: 3),
        AnimatedDefaultTextStyle(
          duration: WispMotion.instant,
          // AnimatedDefaultTextStyle 会**整体替换** DefaultTextStyle，所以这里
          // 必须从主题样式派生（带 fontFamily/fallback），否则标签会掉回
          // 系统默认字体——在测试字体下就是方块。
          style: (Theme.of(context).textTheme.labelMedium ?? const TextStyle())
              .copyWith(
            fontSize: 10,
            height: 1.2,
            fontWeight: FontWeight.w400,
            color: color,
            letterSpacing: 0,
          ),
          child: Text(item.label),
        ),
      ],
    );
  }
}

/// 未读角标。超过 99 显示 99+，否则数字会撑宽到盖住旁边的图标。
class WispBadge extends StatelessWidget {
  const WispBadge({super.key, required this.count, this.inline = false});

  final int count;

  /// 行内样式：用于菜单行、列表行末尾，不压在图标的右上角。
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final String label = count > 99 ? '99+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 16),
      height: 16,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: WispColors.dangerOf(context),
        borderRadius: BorderRadius.circular(8),
        border: inline
            ? null
            : Border.all(color: WispColors.surface(context), width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          height: 1,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

/// 桌面导航轨：常驻 54 宽的图标轨（对照稿实测）。
///
/// - 图标项 42×42、圆角 16、项间距 6，正好卡在 54−42=6 的边距里；
/// - 选中 = **实心主色块** + 反白图标。上一版是「淡青底 + 主色字 + 2px 左标」，
///   在 200 宽的行里成立；缩到 42 的方块后只剩一枚发白的方片，必须换成实心块，
///   整条轨才有唯一的「亮处」。
/// - 未选中图标压到 45%（对照稿 #000@0.45），不抢会话列的注意力；
/// - 不折叠、不随窗口宽度伸缩：图标轨的宽度是常量，变的是内容区。
class WispNavRail extends StatefulWidget {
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

  /// 点头像的行为；为空时切到设置。
  final VoidCallback? onProfile;

  @override
  State<WispNavRail> createState() => _WispNavRailState();
}

class _WispNavRailState extends State<WispNavRail> {
  @override
  Widget build(BuildContext context) {
    final String me = context.watch<AppState>().settings.alias.trim();

    return Container(
      key: const ValueKey<String>('nav-rail'),
      width: kRailWidth,
      decoration: BoxDecoration(
        color: WispColors.chrome(context),
        border: Border(right: BorderSide(color: WispColors.line(context))),
      ),
      child: SafeArea(
        child: Column(
          children: <Widget>[
            // 52 的品牌位：与右两列的栏头同高，三条顶边才落在一条线上。
            SizedBox(
              height: 52,
              child: Center(
                child: Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: WispColors.brandGradient,
                  ),
                  child: const Text(
                    'W',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      height: 1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < wispNavItems.length; i++) ...<Widget>[
              _RailItem(
                item: wispNavItems[i],
                selected: i == widget.index,
                badge: i == kMessagesNavIndex ? widget.unread : 0,
                onTap: () {
                  if (i == widget.index) return;
                  HapticFeedback.selectionClick();
                  widget.onChanged(i);
                },
              ),
              if (i != wispNavItems.length - 1)
                const SizedBox(height: kRailGap),
            ],
            const Spacer(),
            // 自己的设备：圆形头像，点进去是设置里的「我的设备」。
            Tooltip(
              message: me.isEmpty ? '我的设备' : me,
              waitDuration: const Duration(milliseconds: 300),
              child: InkWell(
                borderRadius: BorderRadius.circular(kRailItemRadius - 6),
                onTap: () {
                  HapticFeedback.selectionClick();
                  if (widget.onProfile != null) {
                    widget.onProfile!.call();
                  } else {
                    widget.onChanged(3);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: WispColors.brandGradient,
                    ),
                    child: Text(
                      me.isEmpty ? 'W' : me.characters.first.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        height: 1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

/// 轨道里的一个 42 方块。选中是实心主色，其余状态只有底色变化。
class _RailItem extends StatefulWidget {
  const _RailItem({
    required this.item,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  final WispNavItem item;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final Color accent = WispColors.accent(context);
    final Color fill = widget.selected
        ? accent
        : (_hover ? WispColors.hover(context) : Colors.transparent);
    final Color icon = widget.selected
        ? WispColors.onAccent(context)
        : WispColors.tertiaryText(context);

    return Tooltip(
      message: widget.item.label,
      waitDuration: const Duration(milliseconds: 300),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              AnimatedContainer(
                duration: WispMotion.fast,
                width: kRailItemSize,
                height: kRailItemSize,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(kRailItemRadius),
                ),
                child: Icon(widget.item.glyph, size: kRailIcon, color: icon),
              ),
              if (widget.badge > 0)
                Positioned(
                  right: -3,
                  top: -3,
                  child: WispBadge(count: widget.badge),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
