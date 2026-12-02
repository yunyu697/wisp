import 'package:flutter/material.dart';

import 'wisp_tokens.dart';

/// Wisp 色板。数值全部来自合同生成的 [WispColorsLight] / [WispColorsDark]，
/// 界面里不要再写死色值；深色语义色用下面的 `*Of(context)` 取。
///
/// 品牌渐变沿用图标底板：135° 青绿 → 浅青，只用在极小的品牌露出上
/// （图标、接收弹层的状态点），内容区保持哑光。
class WispColors {
  const WispColors._();

  // ---- 品牌（合同 token 之外的品牌资产，不入界面色板）----
  static const Color teal = WispColorsLight.accent;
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
      _dark(context) ? WispColorsDark.accent : WispColorsLight.accent;

  static Color onAccent(BuildContext context) =>
      _dark(context) ? WispColorsDark.onAccent : WispColorsLight.onAccent;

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
