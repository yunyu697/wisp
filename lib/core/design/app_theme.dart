import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'app_colors.dart';

/// 全局主题 —— Ant Design 5 的令牌口径。
///
/// 字号阶梯不是手挑的，按 `genFontSizes(14)` 的等比数列取：
/// 12 / 14 / 16 / 20 / 24 / 30 / 38，行高按 `(size + 8) / size`；
/// 圆角 base 6（sm 4 / lg 8），控件高度 32（sm 24 / lg 40），
/// 间距走 4 的倍数（4 / 8 / 16 / 24）。按钮字重回到 400——Ant 的主按钮
/// 是常规字重，只有标题用 600。
class WispTheme {
  const WispTheme._();

  /// 字体回退链。系统装了第一个就用第一个——中文最终落到「微软雅黑」/「苹方」。
  ///
  /// 这份列表必须跟着每个 TextStyle 一起走：只要有一处样式**只**设了
  /// fontFamily 却没带 fallback，那处文字就会掉回系统默认字体。
  static const List<String> kFontFallback = <String>[
    'Microsoft YaHei UI',
    'Microsoft YaHei',
    'PingFang SC',
    'Noto Sans SC',
    'Inter',
    'Segoe UI',
  ];

  /// 界面正文字体：**系统字体**。
  ///
  /// 这是一个明确的决定，不是省事：稿件里用的是 SF Pro（macOS 系统字体），
  /// 换到 Windows 就是 Segoe UI / 微软雅黑——即「稿件在各自平台上用的都是
  /// 平台自己的字」。所以这里传 null，让引擎按平台取默认族，回退链只做兜底。
  /// 随包分发的 `WispSans` 不再参与界面渲染（`assets/fonts/` 仍在，供图标外的
  /// 离线场景留档，代码里不再引用）。
  static const String? uiFontFamily = null;

  // ---- Ant 尺寸令牌（组件里直接引用，避免各处再写魔法数）----
  static const double radiusXS = 2;
  static const double radiusSM = 4;
  static const double radius = 6;
  static const double radiusLG = 8;
  static const double controlHeightSM = 24;
  static const double controlHeight = 32;
  static const double controlHeightLG = 40;
  static const double fontSizeSM = 12;
  static const double fontSize = 14;
  static const double fontSizeLG = 16;
  static const double fontSizeXL = 20;
  static const double paddingXS = 4;
  static const double paddingSM = 8;
  static const double padding = 16;
  static const double paddingLG = 24;

  static ThemeData light({String? fontFamily}) => _build(Brightness.light, fontFamily);
  static ThemeData dark({String? fontFamily}) => _build(Brightness.dark, fontFamily);

  static ThemeData _build(Brightness brightness, [String? fontFamily]) {
    final bool isDark = brightness == Brightness.dark;
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: WispColors.accentGreenSeed,
      brightness: brightness,
    ).copyWith(
      // WA-23：主色按主题给两支（浅色深绿 / 深色亮绿），压在上面的字也跟着换。
      primary: isDark ? WispColors.accentGreenDark : WispColors.accentGreenLight,
      onPrimary: isDark ? WispColors.onAccentDark : WispColors.onAccentLight,
      secondary: isDark ? WispColors.linkBlueDark : WispColors.linkBlueLight,
      surface: isDark ? WispColors.darkSurface : WispColors.lightSurface,
      onSurface: isDark ? WispColors.darkText : WispColors.lightText,
      onSurfaceVariant:
          isDark ? WispColors.darkTextSecondary : WispColors.lightTextSecondary,
      surfaceContainerHighest:
          isDark ? WispColors.darkSurfaceAlt : WispColors.lightSurfaceAlt,
      outline: isDark ? WispColors.darkBorder : WispColors.lightBorder,
      outlineVariant: isDark ? WispColors.darkLine : WispColors.lightLine,
      error: isDark ? WispColors.darkDangerText : WispColors.lightDangerText,
    );

    final Color text = isDark ? WispColors.darkText : WispColors.lightText;
    final Color secondary =
        isDark ? WispColors.darkTextSecondary : WispColors.lightTextSecondary;
    final Color bg = isDark ? WispColors.darkBg : WispColors.lightBg;
    final Color surface =
        isDark ? WispColors.darkSurface : WispColors.lightSurface;
    final Color line = isDark ? WispColors.darkLine : WispColors.lightLine;
    final Color border = isDark ? WispColors.darkBorder : WispColors.lightBorder;
    final Color accent =
        isDark ? WispColors.accentGreenDark : WispColors.accentGreenLight;
    // 压在这个强调色上的字：浅色白、深色深墨（深色下底是亮绿）。
    final Color inkOnAccent =
        isDark ? WispColors.onAccentDark : WispColors.onAccentLight;

    TextStyle t(double size, FontWeight w, {double? height, double? spacing}) => TextStyle(
          fontSize: size,
          fontWeight: w,
          height: height ?? (size + 8) / size,
          letterSpacing: spacing,
          color: text,
          fontFamily: fontFamily,
          // 回退链始终挂上：显式 family 只解决拉丁字形，中文仍要靠它落到
          // 微软雅黑 UI / 苹方，否则缺字时又会掉回宋体。
          fontFamilyFallback: kFontFallback,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      fontFamily: fontFamily,
      fontFamilyFallback: kFontFallback,
      textTheme: TextTheme(
        displayLarge: t(38, FontWeight.w600, height: 46 / 38),
        displayMedium: t(30, FontWeight.w600, height: 38 / 30),
        headlineMedium: t(24, FontWeight.w600, height: 32 / 24),
        headlineSmall: t(20, FontWeight.w600, height: 28 / 20),
        titleLarge: t(20, FontWeight.w600, height: 28 / 20),
        titleMedium: t(16, FontWeight.w600, height: 24 / 16),
        bodyLarge: t(16, FontWeight.w400, height: 24 / 16),
        bodyMedium: t(14, FontWeight.w400, height: 22 / 14),
        bodySmall: t(12, FontWeight.w400, height: 20 / 12),
        labelLarge: t(14, FontWeight.w500, height: 22 / 14),
      ).apply(
        bodyColor: text,
        displayColor: text,
      ).copyWith(
        bodySmall: t(12, FontWeight.w400, height: 20 / 12).copyWith(color: secondary),
        labelMedium: t(12, FontWeight.w500, height: 20 / 12).copyWith(color: secondary),
      ),
      dividerTheme: DividerThemeData(
        color: line,
        thickness: 1,
        space: 1,
      ),
      iconTheme: IconThemeData(color: secondary, size: fontSizeLG),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: t(16, FontWeight.w600),
        iconTheme: IconThemeData(color: text, size: fontSizeLG),
      ),
      // Ant Input：32 高、6 圆角、1px #d9d9d9 描边、白底；聚焦时描边转主色
      // 并补一层 2px 主色 10% 的外扩（antd 的 activeShadow）。
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        hintStyle: t(14, FontWeight.w400).copyWith(
          color: isDark ? Colors.white.withValues(alpha: 0.3) : Colors.black.withValues(alpha: 0.25),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: accent),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: scheme.error),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, controlHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          backgroundColor: accent,
          foregroundColor: inkOnAccent,
          disabledBackgroundColor: isDark ? const Color(0xFF2A2A2A) : Colors.black.withValues(alpha: 0.04),
          disabledForegroundColor: Colors.black.withValues(alpha: 0.25),
          elevation: 0,
          textStyle: t(14, FontWeight.w400),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, controlHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          foregroundColor: text,
          backgroundColor: surface,
          side: BorderSide(color: border),
          textStyle: t(14, FontWeight.w400),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, controlHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: accent,
          textStyle: t(14, FontWeight.w400),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
        ),
      ),
      // Ant message：深色胶囊换成 8 圆角的深底条，字 14。
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? WispColors.darkSurfaceAlt : text,
        contentTextStyle: t(14, FontWeight.w400).copyWith(
          color: isDark ? WispColors.darkText : Colors.white,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusLG)),
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      ),
      // Ant Tooltip：rgba(0,0,0,0.85) 底、6 圆角、12 字。
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: isDark ? WispColors.darkSurfaceAlt : Colors.black.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(radius),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        textStyle: t(12, FontWeight.w400, height: 20 / 12).copyWith(
          color: Colors.white,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? WispColors.darkSurfaceAlt : surface,
        surfaceTintColor: Colors.transparent,
        // 浮层要有浮层的样子：M3 默认 elevation 只有 1，压在 45% 遮罩上仍然
        // 像背景里的一块白纸。
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.5 : 0.12),
        modalElevation: 8,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusLG)),
        ),
        showDragHandle: true,
        dragHandleColor: border,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          // 选中的滑块压在强调轨上：浅色轨是深绿、滑块纯白；深色轨是亮绿、
          // 滑块改深墨，否则白滑块落在亮绿上只差 1.9，看不出开关是开是关。
          if (states.contains(WidgetState.selected)) return inkOnAccent;
          return isDark ? const Color(0xFF6E6E6E) : Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.selected)) return accent;
          return isDark ? const Color(0xFF303030) : Colors.black.withValues(alpha: 0.25);
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      // Ant Card：8 圆角、1px #f0f0f0、无投影、内距 24（紧凑档 16）。
      cardTheme: CardThemeData(
        color: isDark ? WispColors.darkSurface : surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLG),
          side: BorderSide(color: isDark ? WispColors.darkLine : line),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? WispColors.darkSurfaceAlt : surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusLG)),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}

/// Ant 的动效时长：fast 0.1s / mid 0.2s / slow 0.3s，缓动 ease-out。
class WispMotion {
  const WispMotion._();

  static const Duration fast = Duration(milliseconds: 100);
  static const Duration mid = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 300);
  static const Curve easeOut = Cubic(0.215, 0.61, 0.355, 1);
  static const Curve easeInOut = Cubic(0.645, 0.045, 0.355, 1);
}

/// 「只压底色、不描边」的输入框。
///
/// 主题里的 `inputDecorationTheme` 给所有输入框配了 Ant 那套 1px 描边
/// （`enabledBorder` #D9D9D9、`focusedBorder` 主色）。`InputDecoration.border`
/// 只在 `enabledBorder` 为 null 时才被采用，所以在 widget 里单写
/// `border: InputBorder.none` 是盖不住的：那圈描边照样画出来，聚焦时还会
/// 变成主色——搜索框这种「底色就是外框」的控件会凭空多出一圈内框。
///
/// 要真正去掉描边，必须把按状态分的几个边框一起置空，这个函数就是那套组合。
InputDecoration wispBorderlessInput(InputDecoration decoration) =>
    decoration.copyWith(
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
    );
