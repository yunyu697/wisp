// GENERATED from design/ant-contract.json — 不要手改。
// contract chat-shell-1.0.0 / 取值源：对照稿 `Chat for desktop/mobile` 的 Desktop 帧
// 视觉层权威文件：design/CHAT-SHELL-REFERENCE.md
import 'dart:ui' show Color;

class WispColorsLight {
  /// 聊天画布 / 导航轨（稿 `Rectangle 10`、`Rectangle 7` 都是 #FAFAFA）。
  static const Color bg = Color(0xFFFAFAFA);
  /// 会话列（稿 `Frame 2` 本体 #FFFFFF）。
  static const Color surface = Color(0xFFFFFFFF);
  /// 输入框（稿 `Rectangle 13` #FAFAFA）。
  static const Color surface2 = Color(0xFFFAFAFA);
  /// 正文（稿黑 85%）/ 次级（稿黑 65%）。
  static const Color text = Color(0xD9000000);
  static const Color text2 = Color(0xA6000000);
  static const Color line = Color(0x1A000000);
  /// 强调（稿 `Green 2` #27AE60）/ 链接（稿 #2D9CDB）。
  static const Color accent = Color(0xFF27AE60);
  static const Color link = Color(0xFF2D9CDB);
  static const Color accentSoft = Color(0xFFE9F7EE);
  static const Color onAccent = Color(0xFFFFFFFF);
  static const Color success = Color(0xFF5FCF65);
  static const Color warn = Color(0xFFF8CE52);
  static const Color danger = Color(0xFFF96057);
}

class WispColorsDark {
  // 稿子只有浅色。以下按同一套明度关系推翻，不是稿内取值。
  static const Color bg = Color(0xFF101010);
  static const Color surface = Color(0xFF181818);
  static const Color surface2 = Color(0xFF191919);
  static const Color text = Color(0xD9FFFFFF);
  static const Color text2 = Color(0xA6FFFFFF);
  static const Color line = Color(0xFF303030);
  static const Color accent = Color(0xFF27AE60);
  static const Color link = Color(0xFF2D9CDB);
  static const Color accentSoft = Color(0xFF12301F);
  static const Color onAccent = Color(0xFFFFFFFF);
  static const Color success = Color(0xFF7BDD80);
  static const Color warn = Color(0xFFFFDD7A);
  static const Color danger = Color(0xFFFF8A84);
}

class WispMetrics {
  /// 导航轨 54（稿 `Rectangle 7` 54×690），常驻不折叠。
  static const double rail = 54;
  static const double railItem = 42;
  static const double railGap = 6;
  /// 轨内图标 18（稿 `Fill 1171` 18×18）。
  static const double railIcon = 18;
  /// 轨顶 logo 32 / 头像 32（稿 `mastercard-line`、`Ellipse 13`）。
  static const double railLogo = 32;
  static const double railAvatar = 32;
  /// 会话列 337（稿 `Rectangle 11`），内容 291（稿 `Frame 6`）。
  static const double list = 337;
  static const double listContent = 291;
  static const double listPadLeft = 21;
  static const double inspector = 280;
  static const double chatMin = 480;
  /// 会话行 36 + 行距 16（稿行节拍 52）；选中带 337×54。
  static const double listRow = 36;
  static const double listRowGap = 16;
  static const double listRowSelected = 54;
  /// 设置/表单行仍用 56 / 40 两档。
  static const double row = 56;
  static const double rowCompact = 40;
  /// 聊天头 61（稿 `Group 3` 721×61）；会话列栏头 52。
  static const double head = 61;
  static const double listHead = 52;
  static const double control = 32;
  static const double radiusControl = 6;
  /// 稿的主圆角 12（搜索、输入、气泡、图片卡）。
  static const double radiusCard = 12;
  static const double radiusField = 12;
  /// 导航项 42 方块上的 16（稿 `Frame 19` cornerRadius=16）。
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
  /// 输入条 48（稿 `Group 5` 720×48），输入框 545×36。
  static const double composer = 48;
  static const double inputHeight = 36;
  static const double inputWidth = 545;
}

class WispType {
  static const double displaySize = 30;
  static const int displayWeight = 600;
  static const double displayHeight = 38;
  /// 页标题：稿 `Messages` 23 Bold，行高 16（稿内固定 16 的紧框）。
  static const double pageTitleSize = 23;
  static const int pageTitleWeight = 600;
  static const double pageTitleHeight = 16;
  static const double titleSize = 16;
  static const int titleWeight = 500;
  static const double titleHeight = 16;
  static const double headingSize = 20;
  static const int headingWeight = 600;
  static const double headingHeight = 28;
  /// 正文：稿正文 14、行高 100%（≈17）。气泡与列表名都用这一档。
  static const double bodySize = 14;
  static const int bodyWeight = 400;
  static const double bodyHeight = 17;
  /// 行内中等字重（会话名、发送文字、Today）。
  static const double bodyStrongSize = 14;
  static const int bodyStrongWeight = 500;
  static const double bodyStrongHeight = 16;
  static const double smallSize = 12;
  static const int smallWeight = 400;
  static const double smallHeight = 16;
  static const double labelSize = 12;
  static const int labelWeight = 500;
  static const double labelHeight = 16;
}
