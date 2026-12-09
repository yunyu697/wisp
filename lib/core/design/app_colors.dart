import 'package:flutter/material.dart';

/// Wisp 色板 —— 取值全部来自对照稿
/// `Chat for desktop/mobile | Free to use (Community).fig`
/// （节点路径：`Chat / Desktop / Frame 2`，逐节点实测，见
/// `design/CHAT-SHELL-REFERENCE.md`）。
///
/// 这个文件里没有「主色」这个概念。稿子也不给主色：它只给出一组色值，
/// 谁用哪个色由组件自己的角色决定——
///   强调（选中项、图标、发送文字、未读徽标、在线态、已读勾） #27AE60
///   链接（Newest、消息里的 URL）                              #2D9CDB
///   成功 / 警告 / 危险（稿内调色板 #02 Colors）                #5FCF65 / #F8CE52 / #F96057
/// 2.5.0 之前那套「青绿是品牌主色」的说法在这里失效：界面不再有主色，
/// 只有稿子给出的这几个角色色。图标文件里的青绿是应用图标资产，不属于界面令牌。
class WispColors {
  const WispColors._();

  // ---- 稿件角色色 ----
  /// 强调色（稿内 `Green 2` = #27AE60，`Frame 19` 选中项、`Send message`、
  /// `Online`、未读徽标、已读双勾都填它）。
  static const Color accentGreen = Color(0xFF27AE60);
  static const Color accentGreenHover = Color(0xFF3DBE73);
  static const Color accentGreenActive = Color(0xFF1F8F4E);
  static const Color linkBlue = Color(0xFF2D9CDB);

  // ---- 应用图标资产色（不在界面里使用）----
  static const Color teal = Color(0xFF0E7C86);
  static const Color tealLight = Color(0xFF3AC8CB);
  static const Color mint = Color(0xFF2FBF9A);
  static const Color coral = Color(0xFFFF7A59);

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

  // ---- 语义色（稿 `Internal Only Canvas` 的 #02 Colors 三个色块）----
  static const Color success = Color(0xFF5FCF65);
  static const Color warning = Color(0xFFF8CE52);
  static const Color danger = Color(0xFFF96057);

  // ---- 浅色：稿 `Frame 2` 的四个面 ----
  //   rail（导航轨 `Rectangle 7`）        #FAFAFA
  //   surface（列表列，Frame 2 本体）      #FFFFFF
  //   canvas（聊天画布 `Rectangle 10`）    #FAFAFA
  //   bubble（`Message`）                 #F4F4F7
  //   field（搜索 `Frame 2` / 选中行 `Rectangle 11`） #EEEEEE
  //   inputField（`Group 4` 输入框）       #FAFAFA
  static const Color lightBg = Color(0xFFFAFAFA);
  static const Color lightChrome = Color(0xFFFAFAFA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFFAFAFA);
  static const Color lightSurfaceRaised = Color(0xFFFFFFFF);
  static const Color lightBubble = Color(0xFFF4F4F7);
  static const Color lightField = Color(0xFFEEEEEE);
  // 搜索框聚焦：比 lightField 深一档（每通道 −10，和 inputField→sunken 同档差）。
  static const Color lightFieldFocus = Color(0xFFE4E4E4);
  static const Color lightInputField = Color(0xFFFAFAFA);
  // 输入框聚焦（浅色）：比 lightInputField 深一档，和 lightFieldFocus 同档差。
  static const Color lightSunken = Color(0xFFF0F0F0);
  // 稿内文字是纯黑 + alpha：85%（正文）/65%（行内时间）/45%（摘要、占位、气泡时间）。
  static const Color lightText = Color(0xD9000000);
  static const Color lightTextSecondary = Color(0xA6000000);
  static const Color lightLine = Color(0x1A000000);
  static const Color lightBorder = Color(0xFFD9D9D9);
  static const Color lightAccentSoft = Color(0xFFE9F7EE);

  /// 头像底：叠在黑上 4.5%（深色叠白 6%），而不是写死一个灰值。
  /// 写死 #F1F1F3 时，一行被选中（底带 #EEEEEE）头像就只差 3 个灰阶、整块融进去；
  /// 叠色方案在白底上 ≈#F3F3F3、在选中带上 ≈#E2E2E2，任何底色上都比底色暗一档。
  static const Color lightAvatarSurface = Color(0x0B000000);
  static const Color darkAvatarSurface = Color(0x14FFFFFF);

  // ---- 深色：稿子只有浅色，这组是按同色相/同明度关系推的，不算稿内取值 ----
  static const Color darkBg = Color(0xFF101010);
  static const Color darkChrome = Color(0xFF141414);
  static const Color darkSurface = Color(0xFF181818);
  static const Color darkSurfaceAlt = Color(0xFF1F1F1F);
  static const Color darkSurfaceRaised = Color(0xFF1F1F1F);
  static const Color darkBubble = Color(0xFF242426);
  static const Color darkField = Color(0xFF1F1F1F);
  // 搜索框聚焦：深色下往上提一档（每通道 +10），道理同 lightFieldFocus。
  static const Color darkFieldFocus = Color(0xFF292929);
  static const Color darkInputField = Color(0xFF191919);
  // 输入框聚焦（深色）：比 darkInputField 亮一档，和 lightSunken 同档差。
  static const Color darkSunken = Color(0xFF232323);
  static const Color darkText = Color(0xD9FFFFFF);
  static const Color darkTextSecondary = Color(0xA6FFFFFF);
  static const Color darkLine = Color(0xFF303030);
  static const Color darkBorder = Color(0xFF424242);
  static const Color darkAccentSoft = Color(0xFF12301F);

  static const Color lightSuccess = success;
  static const Color lightWarn = warning;
  static const Color lightDanger = danger;
  static const Color darkSuccess = Color(0xFF7BDD80);
  static const Color darkWarn = Color(0xFFFFDD7A);
  static const Color darkDanger = Color(0xFFFF8A84);

  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// 强调色（稿 #27AE60）。界面上所有「被选中 / 正在进行 / 已读」都用它。
  static Color accent(BuildContext context) => WispColors.accentGreen;

  static Color accentHover(BuildContext context) => WispColors.accentGreenHover;

  static Color accentActive(BuildContext context) => WispColors.accentGreenActive;

  static Color onAccent(BuildContext context) => Colors.white;

  /// 链接色（稿 #2D9CDB）：`Newest`、消息里的 URL。
  static Color link(BuildContext context) => WispColors.linkBlue;

  static Color successOf(BuildContext context) =>
      _dark(context) ? WispColors.darkSuccess : WispColors.lightSuccess;

  static Color warningOf(BuildContext context) =>
      _dark(context) ? WispColors.darkWarn : WispColors.lightWarn;

  static Color dangerOf(BuildContext context) =>
      _dark(context) ? WispColors.darkDanger : WispColors.lightDanger;

  static Color secondaryText(BuildContext context) =>
      _dark(context) ? WispColors.darkTextSecondary : WispColors.lightTextSecondary;

  /// 三级文字：稿的黑 45%（摘要、占位符、气泡时间）。
  static Color tertiaryText(BuildContext context) => _dark(context)
      ? Colors.white.withValues(alpha: 0.45)
      : Colors.black.withValues(alpha: 0.45);

  /// 四级文字：稿的黑 25%。
  static Color quaternaryText(BuildContext context) => _dark(context)
      ? Colors.white.withValues(alpha: 0.25)
      : Colors.black.withValues(alpha: 0.25);

  static Color surface(BuildContext context) =>
      _dark(context) ? WispColors.darkSurface : WispColors.lightSurface;

  /// 头像底（见 [lightAvatarSurface] 的注释）。
  static Color avatarSurface(BuildContext context) => _dark(context)
      ? WispColors.darkAvatarSurface
      : WispColors.lightAvatarSurface;

  /// 头像里的首字母：浅色 56% 黑、深色 70% 白——比摘要重一点，才压得住 36 的块。
  static Color avatarInk(BuildContext context) => _dark(context)
      ? Colors.white.withValues(alpha: 0.70)
      : Colors.black.withValues(alpha: 0.56);

  static Color surfaceAlt(BuildContext context) =>
      _dark(context) ? WispColors.darkSurfaceAlt : WispColors.lightSurfaceAlt;

  static Color surfaceRaised(BuildContext context) =>
      _dark(context) ? WispColors.darkSurfaceRaised : WispColors.lightSurfaceRaised;

  static Color accentSoft(BuildContext context) =>
      _dark(context) ? WispColors.darkAccentSoft : WispColors.lightAccentSoft;

  /// 独立卡片投影（设置分组、资料卡、文件卡）。列表行与气泡不用它——
  /// 稿里这两处是平的，靠 #EEEEEE / #F4F4F7 与圆角 12 读层级。
  static List<BoxShadow> cardShadow(BuildContext context) => _dark(context)
      ? const <BoxShadow>[
          BoxShadow(color: Color(0x80000000), blurRadius: 10, offset: Offset(0, 3)),
          BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1)),
        ]
      : const <BoxShadow>[
          BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 3)),
          BoxShadow(color: Color(0x0F000000), blurRadius: 3, offset: Offset(0, 1)),
        ];

  /// 导航轨的底（稿 `Rectangle 7` #FAFAFA，和聊天画布同色）。
  static Color chrome(BuildContext context) =>
      _dark(context) ? WispColors.darkChrome : WispColors.lightChrome;

  /// 聊天画布（稿 `Rectangle 10` #FAFAFA）。
  static Color chatCanvas(BuildContext context) =>
      _dark(context) ? WispColors.darkBg : WispColors.lightBg;

  /// 对方气泡底（稿 `Message` #F4F4F7）。
  static Color bubbleIn(BuildContext context) =>
      _dark(context) ? WispColors.darkBubble : WispColors.lightBubble;

  /// 搜索框 / 选中行底的填充色（稿 #EEEEEE）。
  static Color field(BuildContext context) =>
      _dark(context) ? WispColors.darkField : WispColors.lightField;

  /// 输入框底（稿 `Rectangle 13` #FAFAFA，比搜索框浅一档）。
  static Color inputField(BuildContext context) =>
      _dark(context) ? WispColors.darkInputField : WispColors.lightInputField;

  static Color panel(BuildContext context) => chrome(context);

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

  static Color hover(BuildContext context) => _dark(context)
      ? Colors.white.withValues(alpha: 0.06)
      : Colors.black.withValues(alpha: 0.03);

  /// 选中底：稿 `Rectangle 11` 337×54 #EEEEEE，平铺、无圆角、无左侧竖标。
  static Color selection(BuildContext context) => field(context);

  /// 输入框聚焦：在 [inputField] 上再压一档。
  static Color sunken(BuildContext context) =>
      _dark(context) ? WispColors.darkSunken : WispColors.lightSunken;

  /// 搜索框聚焦：[field] 再压一档，和 [sunken] 同一档差（每通道 10）。
  ///
  /// 存在的理由：搜索框的底本来就用 [field]，早先直接拿 [sunken] 当聚焦色，
  /// 结果浅色下聚焦反而变**亮**（#EEEEEE → #F0F0F0），和聊天输入框
  /// （#FAFAFA → #F0F0F0 变暗）方向相反。同一件事两个方向，用户会当成
  /// "没聚焦上"。口径统一成一句：聚焦色一律比自己的底更显眼——
  /// 浅色更深、深色更亮，差多少都是同一档。
  ///
  /// 这句话不靠注释守，靠 [relativePairs]：每个聚焦色都要在那张表里登记自己的
  /// 底，`test/focus_fill_direction_test.dart` 会逐对验方向与档差，并扫本文件
  /// 揪出没登记的聚焦色。加新聚焦色时忘了登记，测试直接红。
  static Color fieldFocused(BuildContext context) =>
      _dark(context) ? WispColors.darkFieldFocus : WispColors.lightFieldFocus;

  static Color border(BuildContext context) =>
      _dark(context) ? WispColors.darkBorder : WispColors.lightBorder;

  static Color line(BuildContext context) =>
      _dark(context) ? WispColors.darkLine : WispColors.lightLine;

  /// 搜索命中的标记底：中性叠色，浅色叠黑 14%、深色叠白 18%。
  ///
  /// 刻意不借用主色/强调色——命中的是一整屏里的几段字，用绿会变成
  /// "每句话都在喊"。底色只负责"这里"，字色字重保持不变，读起来还是原文。
  ///
  /// 14% 是实测定的：8% 落在气泡 #F4F4F7 上只有 #EAEAED（相差 10 阶），
  /// 1x 下几乎看不出来；14% 给到 #DEDEE2 左右，够看清又不至于把字压灰。
  static Color marker(BuildContext context) => _dark(context)
      ? Colors.white.withValues(alpha: 0.18)
      : Colors.black.withValues(alpha: 0.14);

  static Color text(BuildContext context) =>
      _dark(context) ? WispColors.darkText : WispColors.lightText;

  static Color bg(BuildContext context) =>
      _dark(context) ? WispColors.darkBg : WispColors.lightBg;

  /// 所有"相对色"的对照表：每个聚焦色挂靠它自己的那个底。
  ///
  /// 这张表是给人看的语义、也是给测试的输入：`focus_fill_direction_test` 会
  /// 逐对验"方向对、档差一致"，并扫 app_colors.dart 里所有 `…Focus` / `…Sunken`
  /// 常量，只要有没登记的就在这里红。想加聚焦色，必须先回答"它压在哪个底上"。
  static const List<WispColorPair> relativePairs = <WispColorPair>[
    WispColorPair('lightField', lightField, 'lightFieldFocus', lightFieldFocus),
    WispColorPair('darkField', darkField, 'darkFieldFocus', darkFieldFocus),
    WispColorPair('lightInputField', lightInputField, 'lightSunken', lightSunken),
    WispColorPair('darkInputField', darkInputField, 'darkSunken', darkSunken),
  ];
}

/// 一对"底色 → 聚焦色"，用来把相对色的方向写成可测的数据。
class WispColorPair {
  const WispColorPair(this.baseName, this.base, this.focusName, this.focus);

  final String baseName;
  final Color base;
  final String focusName;
  final Color focus;

  @override
  String toString() => '$baseName → $focusName';
}
