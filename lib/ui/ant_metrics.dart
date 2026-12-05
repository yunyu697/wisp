/// 两端的骨架尺寸 —— Ant Design 的密度。
///
/// 取值来源（antd 5.29 / Ant Design Mobile 5）：
/// - 控件：controlHeight 32、SM 24、LG 40；圆角 6（sm 4 / lg 8）；
/// - 列表：List item 默认 56 行高、头像 40；Menu item 40；
/// - 布局：Sider 200（收起 80）、内容区 padding 24、Card 内距 24；
/// - 移动：NavBar 45、TabBar 50、List item 56、头像 40。
///
/// 类名保留旧名会让后来的人以为还是微信的骨架，所以整体改名 AntMetrics。
class AntMetrics {
  const AntMetrics._();

  // 桌面
  /// Ant Layout.Sider 展开宽度。收起态由导航组件自己算（80）。
  static const double rail = 200;
  static const double railCell = 40;
  static const double railIcon = 16;
  /// 会话列表：Ant Pro 的列表栏宽 280。
  static const double chatList = 280;
  static const double listHead = 56;
  static const double listRow = 56;
  static const double listAvatar = 40;
  static const double chatHead = 56;
  static const double detailAvatar = 56;
  static const double settingsRail = 200;

  // 移动（Ant Design Mobile 5）
  static const double mobileHead = 48;
  static const double mobileRow = 56;
  static const double mobileAvatar = 40;
  /// TabBar 内容高 50，底部安全区另算。
  static const double tabBar = 50;

  // 两端共用
  static const double composer = 64;
  static const double inputHeight = 32;
  static const double smallControl = 32;
  static const double listSearch = 32;
  static const double sectionHead = 32;
  static const double indexBar = 28;
  static const double indexBarRow = 24;
  static const double iconBlock = 32;
  static const double settingsRow = 48;
  static const double settingsCatRow = 40;
}
