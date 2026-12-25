import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';
import '../../core/design/wisp_icons.dart';

class WispNavItem {
  const WispNavItem(this.label, this.glyph);
  final String label;
  final IconData glyph;
}

/// 四个导航项，底栏与侧栏共用，保证两套导航完全一致。
///
/// 信息架构照设计稿：会话 / 设备 / 文件 / 设置。这里列出的是对等设备
/// （有过往来或被保留）与局域网发现的设备，不是「联系人」。设备发现收进
/// 「会话 → 新消息」，发文件走会话与传输流程，不再各占一个导航位。
const List<WispNavItem> wispNavItems = <WispNavItem>[
  WispNavItem('会话', WispIcons.chat),
  WispNavItem('设备', WispIcons.users),
  WispNavItem('文件', WispIcons.folderOpen),
  WispNavItem('设置', WispIcons.gearSix),
];

/// 「会话」在导航里的位置，未读角标挂在它上面。
const int kMessagesNavIndex = 0;

// ---- 桌面图标轨的几何（对照稿 Desktop 帧实测：轨 54 / 项 42 / 图标 18 / r16 / 间距 6）----
/// 轨道总宽。42 的方块 + 左右各 6 的边距（稿 `Rectangle 7` 54×690）。
const double kRailWidth = 54;
const double kRailItemSize = 42;
// 选中底板的圆角：节点写 r=16，但把稿渲成位图后量轮廓是**圆**——
// 42 高在 2.12× 下是 89px，距顶 8px 处弦宽 44、20px 处 77；
// r16 应给出 65 / 83，圆给出 51 / 74，实测更贴圆。以渲染为准取 21（=42/2）。
const double kRailItemRadius = kRailItemSize / 2;
const double kRailGap = 6;
/// 图标 18（稿 `Fill 1171` 18×18，在 42 方块里右/下各留 10）。
const double kRailIcon = 18;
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
///
/// 全应用同一套语法：强调色底 + 反白字 + 药丸圆角，不再用危险红（红只留给
/// 错误/危险操作）。[dense] 给会话行内的小胶囊；导航悬浮角标用常规尺寸。
class WispBadge extends StatelessWidget {
  const WispBadge({super.key, required this.count, this.dense = false});

  final int count;

  /// 列表行内小胶囊（14）；导航/底栏悬浮角标为常规（16）。
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final String label = count > 99 ? '99+' : '$count';
    final double height = dense ? 14 : 16;
    return Container(
      constraints: BoxConstraints(minWidth: height),
      height: height,
      padding: EdgeInsets.symmetric(horizontal: dense ? 3 : 5),
      decoration: BoxDecoration(
        color: WispColors.accent(context),
        borderRadius: BorderRadius.circular(999),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: TextStyle(
          color: WispColors.onAccent(context),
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
  });

  final int index;
  final ValueChanged<int> onChanged;

  /// 「会话」上的未读数，0 表示不显示角标。
  final int unread;

  @override
  State<WispNavRail> createState() => _WispNavRailState();
}

class _WispNavRailState extends State<WispNavRail> {
  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('nav-rail'),
      width: kRailWidth,
      // 轨右缘 1px 发丝线定义边界：文件 / 设置这类没有白列表列的页面，
      // 轨 chrome(#FAFAFA) 与内容 bg(#FAFAFA) 同色，色差分不出边界，
      // 必须靠这条线把轨与内容隔开（原型 `.rail` 同款 border-right）。
      decoration: BoxDecoration(
        color: WispColors.chrome(context),
        border: Border(
          right: BorderSide(color: WispColors.line(context)),
        ),
      ),
      child: Column(
        children: <Widget>[
          // 首枚导航项与会话列标题行居中对齐（列表标题顶 27、字高 23，轨项 42）。
          const SizedBox(height: 18),
          for (int i = 0; i < 3; i++) ...<Widget>[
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
            if (i != 2) const SizedBox(height: kRailGap),
          ],
          const Spacer(),
          // 底部组（稿 `Frame 27` 42×84，y=652 → 距底 6）：设置沉底。
          _RailItem(
            item: wispNavItems[3],
            selected: widget.index == 3,
            badge: 0,
            // 稿底部组 `Frame 22/26` 的图标是 45% 黑，不是绿。
            muted: true,
            onTap: () {
              if (widget.index == 3) return;
              HapticFeedback.selectionClick();
              widget.onChanged(3);
            },
          ),
          const SizedBox(height: 6),
        ],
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
    this.muted = false,
    required this.onTap,
  });

  final WispNavItem item;
  final bool selected;
  final int badge;

  /// 底部组的图标压到 45% 黑（稿 `Frame 22/26`），不参与绿色的强调。
  final bool muted;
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
        // 稿里轨内**所有**图标都是 #27AE60（`Fill 1171`、`Shape`、`Fill 901`…），
        // 只有选中项翻白；底部的设置组才是 45% 黑。
        : (widget.muted ? WispColors.tertiaryText(context) : accent);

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
