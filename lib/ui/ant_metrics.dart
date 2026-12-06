/// 两端的骨架尺寸。
///
/// 取值来源分两套，别再混着看：
/// - 桌面主壳（导航轨 / 会话列 / 聊天列）照对照稿 `Chat for desktop/mobile`
///   实测，读数表见 `design/CHAT-SHELL-REFERENCE.md`：
///   导航轨 54、图标项 42（gap 6）、会话列 337、栏头 52、行 36（行距 16）、
///   列表头像 36、聊天头 52、输入条 48、主圆角 12、导航项圆角 16。
/// - 控件与移动端仍是 Ant：controlHeight 32 / SM 24 / LG 40、NavBar 45、
///   TabBar 50、List item 56、头像 40。
class AntMetrics {
  const AntMetrics._();

  // 桌面
  /// 左侧图标轨：常驻 54，不折叠（对照稿是图标轨，不是可收起的 Sider）。
  static const double rail = 54;
  static const double railCell = 42;
  static const double railIcon = 20;
  /// 会话列表栏宽 337（内容 313）。
  static const double chatList = 337;
  static const double listHead = 52;
  /// 会话行 36 + 行距 16 = 行节拍 52，与对照稿一致。
  static const double listRow = 36;
  static const double listRowCompact = 32;
  static const double listRowGap = 16;
  /// 行选中块的圆角，与主圆角同族（对照稿 12 × 15 处）。
  static const double listRowRadius = 12;
  static const double listAvatar = 36;
  static const double chatHead = 52;
  static const double detailAvatar = 56;
  static const double settingsRail = 200;

  // 移动（Ant Design Mobile 5）
  static const double mobileHead = 48;
  static const double mobileRow = 56;
  static const double mobileAvatar = 40;
  /// TabBar 内容高 50，底部安全区另算。
  static const double tabBar = 50;

  // 两端共用
  /// 输入条 48（气泡/输入同族圆角 12）。
  static const double composer = 48;
  static const double inputHeight = 40;
  static const double smallControl = 32;
  static const double listSearch = 36;
  static const double sectionHead = 32;
  static const double indexBar = 28;
  static const double indexBarRow = 24;
  static const double iconBlock = 32;
  static const double settingsRow = 48;
  static const double settingsCatRow = 40;
}
