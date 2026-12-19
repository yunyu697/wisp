import 'package:flutter/material.dart';

/// Wisp 色板 —— 取值全部来自对照稿
/// `Chat for desktop/mobile | Free to use (Community).fig`
/// （节点路径：`Chat / Desktop / Frame 2`，逐节点实测，见
/// `design/CHAT-SHELL-REFERENCE.md`）。
///
/// 这个文件里没有「主色」这个概念。稿子也不给主色：它只给出一组色值，
/// 谁用哪个色由组件自己的角色决定——
///   强调（选中项、图标、发送文字、未读徽标、在线态、已读勾） #27AE60 → 见下方 WA-23
///   链接（Newest、消息里的 URL）                              #2D9CDB → 见下方 WA-23
///   成功 / 警告 / 危险（稿内调色板 #02 Colors）                #5FCF65 / #F8CE52 / #F96057
///
/// **WA-23（2026-12-18）**：稿给的强调绿与链接蓝当文字色都过不了 WCAG AA
/// （白字压 #27AE60 只有 2.87，绿字压白也是 2.87；#2D9CDB 压白 3.05）。
/// 处置口径是**改 token 值、不登记 §8 偏离**——这不是审美取舍，是读不出来：
/// 色相不变，按主题改明度，浅色压深一档、深色提亮一档，白字/绿字两个方向都过 4.5。
/// 2.5.0 之前那套「青绿是品牌主色」的说法在这里失效：界面不再有主色，
/// 只有稿子给出的这几个角色色。图标文件里的青绿是应用图标资产，不属于界面令牌。
class WispColors {
  const WispColors._();

  // ---- 稿件角色色 ----
  /// 派生种子：稿内 `Green 2` = #27AE60。只喂 `ColorScheme.fromSeed`，
  /// 不再直接画到界面上（白字压它只有 2.87）。
  static const Color accentGreenSeed = Color(0xFF27AE60);

  /// 强调色 · 浅色支：把 #27AE60 压深到白字压它 5.37、它压白 5.37、
  /// 它压 #EEEEEE 4.63。色相不动，只改明度。
  static const Color accentGreenLight = Color(0xFF197A45);
  static const Color accentGreenLightHover = Color(0xFF1C8248);
  static const Color accentGreenLightActive = Color(0xFF15683B);

  /// 强调色 · 深色支：深底上要往上提，压 #181818 8.45、压 #242426 7.37。
  /// 反过来白字压它就只剩 1.9，所以深色下它的字色是深墨（见 [onAccentDark]）。
  static const Color accentGreenDark = Color(0xFF4FC97F);
  static const Color accentGreenDarkHover = Color(0xFF6BD693);
  static const Color accentGreenDarkActive = Color(0xFF3FBF70);

  /// 链接色：浅色压深一档（压白 5.40、压 #EEEEEE 4.66），深色提亮（压 #181818 7.89）。
  static const Color linkBlueLight = Color(0xFF1B6FA8);
  static const Color linkBlueDark = Color(0xFF5CB6EA);

  /// 压强调底的字色：浅色纯白，深色用深墨（亮绿药丸上白字读不出来）。
  static const Color onAccentLight = Color(0xFFFFFFFF);
  static const Color onAccentDark = Color(0xFF101010);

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
  // 稿值 #5FCF65 / #F8CE52 / #F96057 是「色块」，压在白上只有
  // 1.98 / 1.51 / 3.07，当文字或图标都读不出来。WA-30 起按强调色同口径拆两支：
  //   文字支：浅色加深、深色提亮，压白/气泡/字段/淡底都过 4.5；
  //   填充支：只在「有色底 + 压字」时用，配自己的墨色。
  // 稿值本身不再对外暴露，只作为色相基准记在这里。
  static const Color successSeed = Color(0xFF5FCF65);
  static const Color warningSeed = Color(0xFFF8CE52);
  static const Color dangerSeed = Color(0xFFF96057);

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

  // 语义色两支：文字支（压面/淡底的字与图标）与填充支（有色底 + 压字）。
  // 浅色：danger 6.54/5.95/5.63（白/气泡/字段）、warning 5.93/5.40/5.11、
  //       success 6.58/5.99/5.67；压 12% 淡底依次 5.37 / 5.00 / 5.49。
  // 深色：danger 7.80/6.80、warning 13.42/11.71、success 10.57/9.22（面/气泡）。
  static const Color lightSuccessText = Color(0xFF186B35);
  static const Color lightWarnText = Color(0xFF8A5A00);
  static const Color lightDangerText = Color(0xFFB3261E);
  static const Color darkSuccessText = Color(0xFF7BDD80);
  static const Color darkWarnText = Color(0xFFFFDD7A);
  static const Color darkDangerText = Color(0xFFFF8A84);

  // 填充支：浅色用文字支同一个深红（白字 6.54），深色用亮红 + 深墨（8.35）。
  static const Color lightDangerFill = lightDangerText;
  static const Color darkDangerFill = darkDangerText;
  static const Color onDangerLight = Color(0xFFFFFFFF);
  static const Color onDangerDark = Color(0xFF101010);

  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// 强调色。界面上所有「被选中 / 正在进行 / 已读」都用它。
  ///
  /// WA-23 之后按主题给两支：浅色深绿（白字/绿字都过 4.5），深色亮绿
  /// （深底上过 4.5）。调用侧不用判断主题，拿它就对了。
  static Color accent(BuildContext context) =>
      _dark(context) ? WispColors.accentGreenDark : WispColors.accentGreenLight;

  static Color accentHover(BuildContext context) => _dark(context)
      ? WispColors.accentGreenDarkHover
      : WispColors.accentGreenLightHover;

  static Color accentActive(BuildContext context) => _dark(context)
      ? WispColors.accentGreenDarkActive
      : WispColors.accentGreenLightActive;

  /// 压在 [accent] 上的字与图标。深色下强调色是亮绿，白字在这里只有 1.9。
  static Color onAccent(BuildContext context) =>
      _dark(context) ? WispColors.onAccentDark : WispColors.onAccentLight;

  /// 链接色：`Newest`、消息里的 URL。
  static Color link(BuildContext context) =>
      _dark(context) ? WispColors.linkBlueDark : WispColors.linkBlueLight;

  /// 语义色的「文字支」：状态字、告警图标、进度芯片里的字。
  /// 压面、压 8–14% 淡底都过 4.5，调用侧不用判断主题。
  static Color successOf(BuildContext context) =>
      _dark(context) ? WispColors.darkSuccessText : WispColors.lightSuccessText;

  static Color warningOf(BuildContext context) =>
      _dark(context) ? WispColors.darkWarnText : WispColors.lightWarnText;

  static Color dangerOf(BuildContext context) =>
      _dark(context) ? WispColors.darkDangerText : WispColors.lightDangerText;

  /// 语义色的「填充支」：整块有色底（危险操作按钮）。
  static Color dangerFillOf(BuildContext context) => _dark(context)
      ? WispColors.darkDangerFill
      : WispColors.lightDangerFill;

  /// 压在 [dangerFillOf] 上的字：浅色深红压白字，深色亮红压深墨。
  static Color onDangerOf(BuildContext context) =>
      _dark(context) ? WispColors.onDangerDark : WispColors.onDangerLight;

  static Color secondaryText(BuildContext context) =>
      _dark(context) ? WispColors.darkTextSecondary : WispColors.lightTextSecondary;

  /// 三级文字的透明度：稿是黑/白 45%，压在 #F4F4F7 上只有 4.30、压在
  /// #EEEEEE 上 4.41，都过不了 4.5。浅色取 0.56（压白 4.95、压 #EEEEEE 4.73），
  /// 深色取 0.52（压 #242426 5.24、压 #181818 5.56）。仍是「黑/白 + alpha」，
  /// 只是把一档透明度的值提上来，不引入新色相。
  static const double lightTertiaryOpacity = 0.56;
  static const double darkTertiaryOpacity = 0.52;

  /// 三级文字：摘要、占位符、气泡时间。
  static Color tertiaryText(BuildContext context) => _dark(context)
      ? Colors.white.withValues(alpha: darkTertiaryOpacity)
      : Colors.black.withValues(alpha: lightTertiaryOpacity);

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
