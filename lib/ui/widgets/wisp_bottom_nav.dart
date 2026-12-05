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

// ---- Ant Menu 令牌（antd/es/menu/style/index.js 与 genControlHeight）----
/// itemHeight = controlHeightLG = 40
const double kMenuItemHeight = 40;
/// itemMarginInline = 4
const double kMenuItemMarginInline = 4;
/// itemPaddingInline = 16
const double kMenuItemPaddingInline = 16;
/// iconMarginInlineEnd = controlHeightSM − fontSize = 24 − 14 = 10
const double kMenuIconGap = 10;
const double kMenuIconSize = 16;
/// collapsedWidth = 80
const double kSiderCollapsedWidth = 80;
/// 展开宽度：Ant Pro 的 208/256 区间，取 200 让中文标签不折行。
const double kSiderWidth = 200;
/// 超过这个宽度自动展开侧栏，回窄自动收起。
const double kSiderAutoExpandWidth = 1120;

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

/// 桌面侧栏：Ant Layout.Sider + Menu。
///
/// - 宽 200，收起 80；菜单项高 40、圆角 6、左右外距 4、内距 16；
/// - 选中 = 主色文字 + `colorPrimaryBg` 底，不是反白块；
/// - 窗口宽度 ≥ 1120 自动展开，回窄自动收起；底部触发器可手动切换，
///   手动选择在当前宽度档内保留，跨档时重新跟随窗口。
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
  /// null = 跟随窗口宽度；非空 = 用户手动指定。
  bool? _manualExpanded;
  bool _autoExpanded = true;

  @override
  Widget build(BuildContext context) {
    final double windowWidth = MediaQuery.sizeOf(context).width;
    final bool wide = windowWidth >= kSiderAutoExpandWidth;
    // 宽度跨档时丢弃手动选择，重新跟随窗口——否则窗口从 900 拉到 1400
    // 还停在收起态，用户会以为侧栏坏了。
    if (wide != _autoExpanded) {
      _autoExpanded = wide;
      _manualExpanded = null;
    }
    final bool expanded = _manualExpanded ?? _autoExpanded;

    final String me = context.watch<AppState>().settings.alias.trim();

    return AnimatedContainer(
      duration: WispMotion.base,
      curve: WispMotion.enter,
      width: expanded ? kSiderWidth : kSiderCollapsedWidth,
      decoration: BoxDecoration(
        // 导航层用 chrome 一档（#F7F7F7）：比画布亮、比白列表暗，
        // 侧栏 / 列表 / 画布三块面才各差一档。
        color: WispColors.chrome(context),
        border: Border(right: BorderSide(color: WispColors.line(context))),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _SiderHeader(expanded: expanded, alias: me),
            const SizedBox(height: 8),
            for (int i = 0; i < wispNavItems.length; i++)
              _MenuItem(
                item: wispNavItems[i],
                expanded: expanded,
                selected: i == widget.index,
                badge: i == kMessagesNavIndex ? widget.unread : 0,
                onTap: () {
                  if (i == widget.index) return;
                  HapticFeedback.selectionClick();
                  widget.onChanged(i);
                },
              ),
            const Spacer(),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(4),
              child: _MenuRow(
                expanded: expanded,
                selected: false,
                onTap: () {
                  if (widget.index == 3) return;
                  HapticFeedback.selectionClick();
                  if (widget.onProfile != null) {
                    widget.onProfile!.call();
                  } else {
                    widget.onChanged(3);
                  }
                },
                leading: Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: WispColors.brandGradient,
                  ),
                  alignment: Alignment.center,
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
                label: me.isEmpty ? '我的设备' : me,
              ),
            ),
            // 折叠触发器：Ant Sider 的 trigger，贴在栏底，不压内容。
            Padding(
              padding: const EdgeInsets.all(4),
              child: _MenuRow(
                expanded: expanded,
                selected: false,
                onTap: () => setState(() => _manualExpanded = !expanded),
                leading: Icon(
                  expanded ? WispIcons.arrowLeft : WispIcons.caretRight,
                  size: kMenuIconSize,
                  color: WispColors.tertiaryText(context),
                ),
                label: expanded ? '收起侧栏' : '展开侧栏',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SiderHeader extends StatelessWidget {
  const _SiderHeader({required this.expanded, required this.alias});

  final bool expanded;
  final String alias;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: <Widget>[
            if (!expanded)
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: WispColors.accentSoft(context),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'W',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: WispColors.accent(context),
                  ),
                ),
              ),
            if (expanded) ...<Widget>[
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Wisp',
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: WispColors.text(context),
                      ),
                    ),
                    Text(
                      '局域网直传',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: WispColors.tertiaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.item,
    required this.expanded,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  final WispNavItem item;
  final bool expanded;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // 收起态只有图标，标签靠 Tooltip 补；展开态也保留 Tooltip——鼠标停在
    // 菜单行上等 400ms 出名字，是 Ant Menu 的既有行为，不因展开而消失。
    return Tooltip(
      message: item.label,
      waitDuration: const Duration(milliseconds: 300),
      child: _MenuRow(
        expanded: expanded,
        selected: selected,
        onTap: onTap,
        leading: Icon(
          item.glyph,
          size: kMenuIconSize,
          color: selected
              ? WispColors.accent(context)
              : WispColors.text(context),
        ),
        label: item.label,
        trailing: badge > 0 ? WispBadge(count: badge, inline: true) : null,
      ),
    );
  }
}

/// Ant Menu 的一行：40 高、圆角 6、左右外距 4、内距 16、图标间距 10。
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.expanded,
    required this.selected,
    required this.onTap,
    required this.leading,
    required this.label,
    this.trailing,
  });

  final bool expanded;
  final bool selected;
  final VoidCallback onTap;
  final Widget leading;
  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final Color accent = WispColors.accent(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kMenuItemMarginInline),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(WispThemeRadius.r),
        child: InkWell(
          borderRadius: BorderRadius.circular(WispThemeRadius.r),
          hoverColor: WispColors.hover(context),
          onTap: onTap,
          child: AnimatedContainer(
            duration: WispMotion.fast,
            height: kMenuItemHeight,
            padding: EdgeInsets.symmetric(
              horizontal: expanded ? kMenuItemPaddingInline : 0,
            ),
            decoration: BoxDecoration(
              color: selected ? WispColors.selection(context) : Colors.transparent,
              borderRadius: BorderRadius.circular(WispThemeRadius.r),
              // 选中再加一条 2px 左标：淡青底在 #F7F7F7 上只有一点点色差，
              // 没有硬边的话收起来只剩一个发白的方块。
              border: selected
                  ? Border(
                      left: BorderSide(color: accent, width: 2),
                    )
                  : null,
            ),
            child: Row(
              mainAxisAlignment:
                  expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: <Widget>[
                leading,
                if (expanded) ...<Widget>[
                  const SizedBox(width: kMenuIconGap),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.2,
                        fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                        color: selected ? accent : WispColors.text(context),
                      ),
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 圆角常量在这里引一次，避免每个控件都去 import app_theme。
class WispThemeRadius {
  const WispThemeRadius._();
  static const double r = 6;
}
