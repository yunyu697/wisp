import 'package:flutter/material.dart';

import 'wisp_tokens.dart';

/// Wisp 色板。微信化之后的界面主色改用品牌绿（图标同源），
/// 不再用旧合同里的青色；底/面/字仍取 [WispColorsLight] / [WispColorsDark]。
class WispColors {
  const WispColors._();

  // ---- 品牌（微信化基线，与 adaptive icon 的 #0FA85C 一致）----
  static const Color teal = Color(0xFF0FA85C);
  static const Color tealLight = Color(0xFF3DDC84);
  static const Color mint = Color(0xFF2FBF9A);
  static const Color coral = Color(0xFFFF7A59);

  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[teal, Color(0xFF0B8F4D)],
  );

  static const LinearGradient softGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFF0FA85C), Color(0xFF46CE85)],
  );

  // ---- 语义（浅色为基线，深色用 *Of）----
  static const Color success = WispColorsLight.success;
  static const Color warning = WispColorsLight.warn;
  static const Color danger = WispColorsLight.danger;

  // ---- 浅色 ----
  static const Color lightBg = WispColorsLight.bg;
  static const Color lightSurface = WispColorsLight.surface;
  static const Color lightSurfaceAlt = WispColorsLight.surface2;
  static const Color lightText = WispColorsLight.text;
  static const Color lightTextSecondary = WispColorsLight.text2;
  static const Color lightLine = WispColorsLight.line;

  // ---- 深色 ----
  static const Color darkBg = WispColorsDark.bg;
  static const Color darkSurface = WispColorsDark.surface;
  static const Color darkSurfaceAlt = WispColorsDark.surface2;
  static const Color darkText = WispColorsDark.text;
  static const Color darkTextSecondary = WispColorsDark.text2;
  static const Color darkLine = WispColorsDark.line;

  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color accent(BuildContext context) =>
      _dark(context) ? const Color(0xFF3DDC84) : const Color(0xFF0FA85C);

  static Color onAccent(BuildContext context) =>
      _dark(context) ? const Color(0xFF063018) : Colors.white;

  static Color successOf(BuildContext context) =>
      _dark(context) ? WispColorsDark.success : WispColorsLight.success;

  static Color warningOf(BuildContext context) =>
      _dark(context) ? WispColorsDark.warn : WispColorsLight.warn;

  static Color dangerOf(BuildContext context) =>
      _dark(context) ? WispColorsDark.danger : WispColorsLight.danger;

  static Color secondaryText(BuildContext context) =>
      _dark(context) ? WispColorsDark.text2 : WispColorsLight.text2;

  static Color surface(BuildContext context) =>
      _dark(context) ? WispColorsDark.surface : WispColorsLight.surface;

  static Color surfaceAlt(BuildContext context) =>
      _dark(context) ? WispColorsDark.surface2 : WispColorsLight.surface2;

  static Color line(BuildContext context) =>
      _dark(context) ? WispColorsDark.line : WispColorsLight.line;

  static Color text(BuildContext context) =>
      _dark(context) ? WispColorsDark.text : WispColorsLight.text;

  static Color bg(BuildContext context) =>
      _dark(context) ? WispColorsDark.bg : WispColorsLight.bg;
}
