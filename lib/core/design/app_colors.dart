import 'package:flutter/material.dart';

/// Wisp 色板 —— Ant Design 5 的色彩算法。
///
/// 取值依据（不凭印象）：
/// - `antd@5.29.3/es/theme/themes/seed.js`：colorPrimary #1677ff、fontSize 14、
///   lineWidth 1、borderRadius 6、controlHeight 32、sizeUnit 4；
/// - `.../themes/default/colors.js`：中性色是白底上的 alpha 层
///   （文字 0.88/0.65/0.45/0.25，填充 0.15/0.06/0.04/0.02，
///   容器 #fff、布局 #f5f5f5、描边 #d9d9d9、次级描边 #f0f0f0）；
/// - `.../themes/dark/colors.js`：暗色用 #000 底 + 8%/12% 提亮容器。
///
/// 与 Ant 的唯一差别：colorPrimary 用 Wisp 自己的品牌色——应用图标上的
/// 青绿 #0E7C86 → 浅青 #3AC8CB（1.x 色板原值，见 git 2e4f366:app_colors.dart）。
/// 绿色从来不是这个软件的主色：2.4.0 微信化那一版把主色改成了 #0FA85C，
/// 是误用，已在此纠正。Ant 的 colorPrimary 是可配置 seed，换主色不等于离开规范。
class WispColors {
  const WispColors._();

  // ---- 主色（colorPrimary，可配置 seed）----
  static const Color teal = Color(0xFF0E7C86); // 图标深端
  static const Color tealLight = Color(0xFF3AC8CB); // 图标浅端
  static const Color mint = Color(0xFF2FBF9A); // 第三色，极小面积
  static const Color coral = Color(0xFFFF7A59); // 图标上那颗点

  /// 悬停/按下按 Ant 的「主色向白/黑各 10%」推算。
  static const Color tealHover = Color(0xFF128E99);
  static const Color tealActive = Color(0xFF0A6770);
  static const Color tealDark = Color(0xFF3AC8CB);

  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[teal, Color(0xFF23A2A9)],
  );

  static const LinearGradient softGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFF1B8F98), Color(0xFF45C4C6)],
  );

  // ---- 语义色 ----
  //
  // 语义绿不照抄 Ant 的 #52C41A：那是配蓝主色的黄绿（色相 ~100°），
  // 摆在品牌青绿 #0E7C86（~185°）旁边色相差 85°，10px 的在线点会成为
  // 整屏最跳的一颗颜色——「一个界面两套绿」正是不协调的来源。
  // 这里取同族绿（~160°），保住「绿=在线/成功」的语义，同时和主色同温。
  static const Color success = Color(0xFF2BA471);
  static const Color warning = Color(0xFFFAAD14);
  static const Color danger = Color(0xFFFF4D4F);

  // ---- 浅色：白底 + alpha 层（Ant default/colors.js）----
  //
  // 明度阶梯（取值来自对照稿 `Chat for desktop/mobile`，见
  // design/CHAT-SHELL-REFERENCE.md）：
  //   chrome（导航轨）      #F5F5F5  245
  //   surface（列表 / 卡）  #FFFFFF  255
  //   canvas（聊天画布）    #FAFAFA  250
  //   bubble（对方气泡）    #F4F4F7  244
  // 上一版画布是 233 的灰。对照稿不靠深灰托白卡，它靠「大圆角 + 宽行距 +
  // 一块比画布更暗的气泡」读层次，四个面的差值都在 5~11 之间。照稿走之后
  // 分层交给投影和描边，底色不再当托板。
  static const Color lightBg = Color(0xFFFAFAFA);
  static const Color lightChrome = Color(0xFFF5F5F5);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFF7F7F7);
  static const Color lightSurfaceRaised = Color(0xFFFFFFFF);
  static const Color lightBubble = Color(0xFFF4F4F7);
  // 输入/搜索框比气泡再暗一档（对照稿搜索框 #EEEEEE 238）。
  static const Color lightField = Color(0xFFEEEEEE);
  static const Color lightText = Color(0xE0000000);
  static const Color lightTextSecondary = Color(0xA6000000);
  static const Color lightLine = Color(0xFFE8E8E8);
  static const Color lightBorder = Color(0xFFD9D9D9);
  static const Color lightAccentSoft = Color(0xFFE6F4F5);

  // ---- 深色：Ant dark algorithm（#000 底、容器 8%、浮层 12%）----
  // 深色不能照抄浅色的「画布最亮」：屏幕暗底上，越靠外越暗才读得出层级。
  //   chrome 0A0A0A < canvas 101010 < surface 181818 < bubble 242426
  static const Color darkBg = Color(0xFF101010);
  static const Color darkChrome = Color(0xFF0A0A0A);
  static const Color darkSurface = Color(0xFF181818);
  static const Color darkSurfaceAlt = Color(0xFF1F1F1F);
  static const Color darkSurfaceRaised = Color(0xFF1F1F1F);
  static const Color darkBubble = Color(0xFF242426);
  static const Color darkField = Color(0xFF1F1F1F);
  static const Color darkText = Color(0xD9FFFFFF);
  static const Color darkTextSecondary = Color(0xA6FFFFFF);
  static const Color darkLine = Color(0xFF303030);
  static const Color darkBorder = Color(0xFF424242);
  static const Color darkAccentSoft = Color(0xFF08272B);

  static const Color lightSuccess = success;
  static const Color lightWarn = warning;
  static const Color lightDanger = danger;
  static const Color darkSuccess = Color(0xFF4CC79B);
  static const Color darkWarn = Color(0xFFFFC53D);
  static const Color darkDanger = Color(0xFFFF7875);

  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color accent(BuildContext context) =>
      _dark(context) ? WispColors.tealDark : WispColors.teal;

  /// hover / active 主色，按钮与链接用。
  static Color accentHover(BuildContext context) =>
      _dark(context) ? const Color(0xFF5AD9DC) : WispColors.tealHover;

  static Color accentActive(BuildContext context) =>
      _dark(context) ? const Color(0xFF2AB4B9) : WispColors.tealActive;

  static Color onAccent(BuildContext context) =>
      _dark(context) ? const Color(0xFF001417) : Colors.white;

  static Color successOf(BuildContext context) =>
      _dark(context) ? WispColors.darkSuccess : WispColors.lightSuccess;

  static Color warningOf(BuildContext context) =>
      _dark(context) ? WispColors.darkWarn : WispColors.lightWarn;

  static Color dangerOf(BuildContext context) =>
      _dark(context) ? WispColors.darkDanger : WispColors.lightDanger;

  static Color secondaryText(BuildContext context) =>
      _dark(context) ? WispColors.darkTextSecondary : WispColors.lightTextSecondary;

  /// 三级文字（Ant colorTextTertiary，0.45）。时间戳、计数这类噪音用它。
  static Color tertiaryText(BuildContext context) => _dark(context)
      ? Colors.white.withValues(alpha: 0.45)
      : Colors.black.withValues(alpha: 0.45);

  /// 四级文字（Ant colorTextQuaternary，0.25）。占位符、禁用态。
  static Color quaternaryText(BuildContext context) => _dark(context)
      ? Colors.white.withValues(alpha: 0.25)
      : Colors.black.withValues(alpha: 0.25);

  static Color surface(BuildContext context) =>
      _dark(context) ? WispColors.darkSurface : WispColors.lightSurface;

  static Color surfaceAlt(BuildContext context) =>
      _dark(context) ? WispColors.darkSurfaceAlt : WispColors.lightSurfaceAlt;

  /// 浮起面：卡片、弹层。Ant 浅色下与容器同白，靠描边与投影分层。
  static Color surfaceRaised(BuildContext context) =>
      _dark(context) ? WispColors.darkSurfaceRaised : WispColors.lightSurfaceRaised;

  static Color accentSoft(BuildContext context) =>
      _dark(context) ? WispColors.darkAccentSoft : WispColors.lightAccentSoft;

  /// 内容卡投影：Ant 的 `boxShadow` / `boxShadowTertiary` 三层，但把不透明度
  /// 提到能在 #EDEDED 上读出来（10% / 6% / 5%）。3% 在 245 的底上只有 1 个
  /// RGB 值，等于没画；这是上一版「加了投影还是平」的直接原因。
  static List<BoxShadow> cardShadow(BuildContext context) => _dark(context)
      ? const <BoxShadow>[
          BoxShadow(color: Color(0x80000000), blurRadius: 10, offset: Offset(0, 3)),
          BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1)),
        ]
      : const <BoxShadow>[
          BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 3)),
          BoxShadow(color: Color(0x0F000000), blurRadius: 3, offset: Offset(0, 1)),
          BoxShadow(color: Color(0x0D000000), blurRadius: 16, offset: Offset(0, 6)),
        ];

  /// 导航层（左侧图标轨）的底：245，比画布 250 深一档。
  static Color chrome(BuildContext context) =>
      _dark(context) ? WispColors.darkChrome : WispColors.lightChrome;

  /// 聊天画布：对照稿的 #FAFAFA。消息气泡比它更暗（244），层次是「画布亮、
  /// 气泡暗」，与上一版「灰画布托白卡」正好相反，这是照稿走的核心决定。
  static Color chatCanvas(BuildContext context) =>
      _dark(context) ? WispColors.darkBg : WispColors.lightBg;

  /// 对方气泡底。浅色 244 压在 250 画布上，只差 6 个明度值，靠圆角 12 与
  /// 内距读出「一枚块」，而不是靠描边。
  static Color bubbleIn(BuildContext context) =>
      _dark(context) ? WispColors.darkBubble : WispColors.lightBubble;

  /// 输入框 / 搜索框的填充底（对照稿 #EEEEEE→#F4F4F7，无描边）。
  static Color field(BuildContext context) =>
      _dark(context) ? WispColors.darkField : WispColors.lightField;

  /// 详情栏（把它从常驻改成抽屉后，仍与导航层同色）。
  static Color panel(BuildContext context) => chrome(context);

  /// 浮层投影（Ant boxShadowSecondary 三层）：Menu / Dropdown / Modal 用。
  static List<BoxShadow> floatShadow(BuildContext context) => _dark(context)
      ? const <BoxShadow>[
          BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6)),
          BoxShadow(color: Color(0x4D000000), blurRadius: 6, offset: Offset(0, 3)),
          BoxShadow(color: Color(0x33000000), blurRadius: 28, offset: Offset(0, 9)),
        ]
      : const <BoxShadow>[
          BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, 6)),
          BoxShadow(color: Color(0x1F000000), blurRadius: 6, offset: Offset(0, 3)),
          BoxShadow(color: Color(0x0D000000), blurRadius: 28, offset: Offset(0, 9)),
        ];

  /// 悬停底：Ant colorFillTertiary（4% / 8%）。
  static Color hover(BuildContext context) => _dark(context)
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.04);

  /// 选中底：Ant colorPrimaryBg，主色 10% 摊在白/黑底上。
  static Color selection(BuildContext context) => _dark(context)
      ? const Color(0xFF08272B)
      : WispColors.lightAccentSoft;

  /// 输入框聚焦态：在 [field] 上再压深一档（浅色 244→236），
  /// 焦点只靠这一档底色 + 光标，不再叠主色描边。
  static Color sunken(BuildContext context) =>
      _dark(context) ? const Color(0xFF26262A) : const Color(0xFFECECEF);

  /// 控件描边（Ant colorBorder，15%/26%）。1px，只给输入框与分区卡。
  static Color border(BuildContext context) =>
      _dark(context) ? WispColors.darkBorder : WispColors.lightBorder;

  /// 分隔线（Ant colorSplit / colorBorderSecondary，6%/19%）。
  static Color line(BuildContext context) =>
      _dark(context) ? WispColors.darkLine : WispColors.lightLine;

  static Color text(BuildContext context) =>
      _dark(context) ? WispColors.darkText : WispColors.lightText;

  static Color bg(BuildContext context) =>
      _dark(context) ? WispColors.darkBg : WispColors.lightBg;
}
