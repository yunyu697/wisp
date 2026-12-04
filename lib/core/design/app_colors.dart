import 'package:flutter/material.dart';

/// Wisp 色板。品牌绿沿用图标同源的 #0FA85C；
/// 底/面/字改成冷中性三层表面，不再用旧合同的暖米白。
///
/// 颜色的事实源在这里，`wisp_tokens.dart` 只保留结构尺寸，
/// 避免旧合同色值继续渗进组件。
class WispColors {
  const WispColors._();

  // ---- 品牌（与 adaptive icon 的 #0FA85C 一致）----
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
  static const Color success = Color(0xFF1F9D55);
  static const Color warning = Color(0xFFB26A00);
  static const Color danger = Color(0xFFD93A3A);

  // ---- 浅色：冷中性三层 ----
  static const Color lightBg = Color(0xFFF3F5F7);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFF4F6F9);
  static const Color lightSurfaceRaised = Color(0xFFF8FAFB);
  static const Color lightText = Color(0xFF14171C);
  static const Color lightTextSecondary = Color(0xFF6A7280);
  static const Color lightLine = Color(0xFFE9ECF1);
  static const Color lightAccentSoft = Color(0xFFE7F7EE);

  // ---- 深色 ----
  static const Color darkBg = Color(0xFF0D1117);
  static const Color darkSurface = Color(0xFF151B23);
  static const Color darkSurfaceAlt = Color(0xFF1B232C);
  static const Color darkSurfaceRaised = Color(0xFF1A222B);
  static const Color darkText = Color(0xFFF0F3F7);
  static const Color darkTextSecondary = Color(0xFF9BA4B0);
  static const Color darkLine = Color(0xFF2A333E);
  static const Color darkAccentSoft = Color(0xFF123A24);

  static const Color lightSuccess = success;
  static const Color lightWarn = warning;
  static const Color lightDanger = danger;
  static const Color darkSuccess = Color(0xFF4ED27A);
  static const Color darkWarn = Color(0xFFFFB340);
  static const Color darkDanger = Color(0xFFFF6B61);

  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color accent(BuildContext context) =>
      _dark(context) ? const Color(0xFF3DDC84) : const Color(0xFF0FA85C);

  static Color onAccent(BuildContext context) =>
      _dark(context) ? const Color(0xFF063018) : Colors.white;

  static Color successOf(BuildContext context) =>
      _dark(context) ? WispColors.darkSuccess : WispColors.lightSuccess;

  static Color warningOf(BuildContext context) =>
      _dark(context) ? WispColors.darkWarn : WispColors.lightWarn;

  static Color dangerOf(BuildContext context) =>
      _dark(context) ? WispColors.darkDanger : WispColors.lightDanger;

  static Color secondaryText(BuildContext context) =>
      _dark(context) ? WispColors.darkTextSecondary : WispColors.lightTextSecondary;

  static Color surface(BuildContext context) =>
      _dark(context) ? WispColors.darkSurface : WispColors.lightSurface;

  static Color surfaceAlt(BuildContext context) =>
      _dark(context) ? WispColors.darkSurfaceAlt : WispColors.lightSurfaceAlt;

  /// 浮起面：卡片、选中行、输入区。比 surface 多一层轻微的冷暖差。
  static Color surfaceRaised(BuildContext context) =>
      _dark(context) ? WispColors.darkSurfaceRaised : WispColors.lightSurfaceRaised;

  static Color accentSoft(BuildContext context) =>
      _dark(context) ? WispColors.darkAccentSoft : WispColors.lightAccentSoft;

  /// 双层分层阴影：一层远、散、浅，一层近、实、窄。
  ///
  /// 去掉了描边之后必须靠光把面托起来，单层 4% 黑太弱，面会「贴」在画布上。
  static List<BoxShadow> cardShadow(BuildContext context) => _dark(context)
      ? const <BoxShadow>[]
      : <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF0B1220).withValues(alpha: 0.05),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: const Color(0xFF0B1220).withValues(alpha: 0.04),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ];

  /// 悬停底：不再用「更白一层」，改用极轻的墨色叠，深浅两套通用。
  static Color hover(BuildContext context) => _dark(context)
      ? Colors.white.withValues(alpha: 0.06)
      : const Color(0xFF0B1220).withValues(alpha: 0.045);

  /// 选中底：品牌色 8% 实底，不描边、不投影，靠颜色本身分层。
  static Color selection(BuildContext context) => _dark(context)
      ? const Color(0xFF3DDC84).withValues(alpha: 0.12)
      : WispColors.teal.withValues(alpha: 0.075);

  /// 下沉面：比画布再深一档，用来托起白卡（资料栏、侧栏），替代左侧那根分栏线。
  static Color sunken(BuildContext context) =>
      _dark(context) ? const Color(0xFF0E1519) : const Color(0xFFEBEEF3);

  static Color line(BuildContext context) =>
      _dark(context) ? WispColors.darkLine : WispColors.lightLine;

  static Color text(BuildContext context) =>
      _dark(context) ? WispColors.darkText : WispColors.lightText;

  static Color bg(BuildContext context) =>
      _dark(context) ? WispColors.darkBg : WispColors.lightBg;
}
