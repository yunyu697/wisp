/// 两端的骨架尺寸。
///
/// 桌面主壳的唯一取值来源是对照稿
/// `Chat for desktop/mobile | Free to use (Community).fig` 的 `Chat / Desktop`
/// 帧（1112×742，逐节点实测，见 `design/CHAT-SHELL-REFERENCE.md`）。
/// 移动端没有稿，沿用现有 Ant Design Mobile 的控件尺寸。
class AntMetrics {
  const AntMetrics._();

  // ---- 桌面：稿 `Chat / Desktop` ----
  /// 导航轨 54（`Rectangle 7` 54×690，填 #FAFAFA）。
  static const double rail = 54;
  /// 导航项 42×42（`Frame 24`），项间距 6（`Frame 24/19/21/20/23` 的节拍 48）。
  static const double railCell = 42;
  static const double railGap = 6;
  /// 轨内图标 18×18（`Fill 1171` 等），不是 20。
  static const double railIcon = 18;
  /// 轨顶 logo 32×32（`mastercard-line` 32×32，左内距 11）。
  static const double railLogo = 32;
  /// 轨顶头像 32×32（`Ellipse 13`），在 logo 下方 15。
  static const double railAvatar = 32;
  /// 选中项圆角 16（`Frame 19` cornerRadius=16），实心填 #27AE60。
  static const double railItemRadius = 21;

  /// 会话列 337（`Rectangle 11` 宽 337）；内容 291（`Frame 6`），左内距 21、右 25。
  static const double chatList = 337;
  static const double listContent = 291;
  static const double listPadLeft = 21;
  static const double listPadTop = 27;
  /// 标题区到搜索框的节拍：标题 23/16 在 79，搜索 36 在 113，排序行 16 在 160，
  /// 首行 194。
  static const double listHead = 52;
  static const double listTitleToSearch = 18;
  static const double listSearch = 36;
  static const double listSearchToSort = 11;
  /// 会话行 36（`Frame 10` 291×36）+ 行距 16，节拍 52。
  static const double listRow = 36;
  static const double listRowCompact = 32;
  static const double listRowGap = 16;
  /// 选中带：337×54（`Rectangle 11`），平铺、无圆角、无左侧竖标。
  static const double listRowSelected = 54;
  static const double listRowRadius = 0;
  static const double listAvatar = 36;

  /// 会话行右块的最小宽度（稿 `Frame 18` 的 30 只是「二字」档）。
  /// 时间是内容宽：今天 `HH:mm` 约 34、`12月31日` 约 52、跨年还要更宽，
  /// 写死 30 会让时间向左压到名字上（实测墨迹 44px，越界 14）。
  static const double listTimeColumn = 30;

  /// 名字（含设备类型后缀）与时间之间保底的呼吸：两侧都是右对齐的短串，
  /// 紧贴在一起会读成一句话。
  static const double listTimeGap = 12;

  /// 聊天头 61（`Group 3` 721×61，白底，底边 1px 线在 y=113）。
  static const double chatHead = 61;
  static const double chatAvatar = 42;
  static const double chatHeadIcon = 42;
  static const double chatHeadGlyph = 18;
  static const double detailAvatar = 56;
  static const double settingsRail = 200;

  // ---- 移动（无稿，沿用 Ant Design Mobile 5）----
  static const double mobileHead = 48;
  static const double mobileRow = 56;
  static const double mobileAvatar = 40;
  static const double tabBar = 50;

  // ---- 两端共用 ----
  /// 输入条 48（`Group 5` 720×48 白底）。
  static const double composer = 48;
  /// 输入框 545×36（`Rectangle 13`，r12，填 #FAFAFA）。
  static const double inputHeight = 36;
  static const double inputWidth = 545;
  /// 输入框左内距 12，纸夹距输入框 11，发送文字右边距 18。
  static const double composerClip = 42;
  static const double smallControl = 32;
  static const double sectionHead = 32;
  static const double indexBar = 28;
  static const double indexBarRow = 24;
  static const double iconBlock = 32;
  static const double settingsRow = 48;
  static const double settingsCatRow = 40;
  /// 主圆角 12（搜索框、输入框、卡片）。
  static const double radius = 12;
  /// 气泡圆角 16（稿 `Message` r=16，桌面与手机同值）。
  static const double bubbleRadius = 16;
}
