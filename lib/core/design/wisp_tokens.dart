// GENERATED from design/ant-contract.json — 不要手改。
// contract ant-1.0.0 / DPP-1.0 v1.9.0 / frozen 2026-12-05
// 视觉层权威文件：design/ANT-DESIGN-CONTRACT.md
import 'dart:ui' show Color;

class WispColorsLight {
  static const Color bg = Color(0xFFF5F5F5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surface2 = Color(0xFFFAFAFA);
  static const Color text = Color(0xE0000000);
  static const Color text2 = Color(0xA6000000);
  static const Color line = Color(0xFFF0F0F0);
  static const Color accent = Color(0xFF0E7C86);
  static const Color accentSoft = Color(0xFFE6F4F5);
  static const Color onAccent = Color(0xFFFFFFFF);
  static const Color success = Color(0xFF52C41A);
  static const Color warn = Color(0xFFFAAD14);
  static const Color danger = Color(0xFFFF4D4F);
}

class WispColorsDark {
  static const Color bg = Color(0xFF000000);
  static const Color surface = Color(0xFF141414);
  static const Color surface2 = Color(0xFF1F1F1F);
  static const Color text = Color(0xD9FFFFFF);
  static const Color text2 = Color(0xA6FFFFFF);
  static const Color line = Color(0xFF303030);
  static const Color accent = Color(0xFF3AC8CB);
  static const Color accentSoft = Color(0xFF08272B);
  static const Color onAccent = Color(0xFF001417);
  static const Color success = Color(0xFF73D13D);
  static const Color warn = Color(0xFFFFC53D);
  static const Color danger = Color(0xFFFF7875);
}

class WispMetrics {
  /// 左侧图标轨：对照稿的 54（42 的图标项 + 6 的边距）。
  /// 导航层不再折叠：200/80 两档是 Ant Sider 的桌面抽屉思路，对照稿是
  /// 常驻图标轨，宽度不随窗口变，窗口再窄也只窄内容区。
  static const double rail = 54;
  static const double railItem = 42;
  static const double railGap = 6;
  static const double railIcon = 20;
  /// 会话列：对照稿 337（内容 313）。上一版 280 装不下「名称 + 时间 + 未读」。
  static const double list = 337;
  static const double inspector = 280;
  static const double chatMin = 480;
  /// 常规行高的判定基准（设置里存的 56 / 40 两档跟它比）。
  /// 实际渲染的行高见 [AntMetrics.listRow]：对照稿的 36。
  static const double row = 56;
  static const double rowCompact = 40;
  static const double head = 52;
  static const double control = 32;
  static const double radiusControl = 6;
  /// 对照稿的主圆角是 12（15 处），卡片、气泡、输入框、搜索框共用一档。
  static const double radiusCard = 12;
  static const double radiusField = 12;
  /// 导航项：42 方块上的 16。
  static const double radiusRailItem = 16;
  static const double radiusSheet = 8;
  static const double radiusPill = 999;
  static const double spaceInline = 4;
  static const double spaceControl = 8;
  static const double spaceField = 12;
  static const double spaceBlock = 16;
  static const double spaceRegion = 24;
  static const double spacePage = 32;
  static const double breakpointThreeColumn = 1200;
  static const double breakpointTwoColumn = 900;
  static const double tabbarHeight = 50;
}

class WispType {
  static const double displaySize = 38;
  static const int displayWeight = 600;
  static const double displayHeight = 46;
  static const double titleSize = 30;
  static const int titleWeight = 600;
  static const double titleHeight = 38;
  static const double headingSize = 20;
  static const int headingWeight = 600;
  static const double headingHeight = 28;
  static const double bodySize = 14;
  static const int bodyWeight = 400;
  static const double bodyHeight = 22;
  static const double bodyStrongSize = 14;
  static const int bodyStrongWeight = 500;
  static const double bodyStrongHeight = 22;
  static const double smallSize = 12;
  static const int smallWeight = 400;
  static const double smallHeight = 20;
  static const double labelSize = 12;
  static const int labelWeight = 500;
  static const double labelHeight = 20;
}
