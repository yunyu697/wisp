/// 微信两端界面的实测骨架尺寸。
///
/// 这些值不是重新设计，而是照微信 PC 4.x 与微信 8.x 手机端的可见结构量的：
/// - PC：56 图标轨 + 280 会话栏 + 聊天区，列表行 64，聊天头 50；
/// - 手机：44 标题栏 + 64 会话行 + 56 底部四栏，聊天页全屏。
///
/// 独立成文件，避免再去改 `wisp_tokens.dart` 里由合同生成的旧尺寸。
class WechatMetrics {
  const WechatMetrics._();

  // 桌面：骨架仍是微信 PC 4.x，但视觉层按 2026 的密度重算。
  static const double rail = 64;
  static const double railCell = 48;
  static const double railIcon = 24;
  static const double chatList = 280;
  static const double listHead = 56;
  static const double listRow = 64;
  static const double listAvatar = 44;
  static const double chatHead = 56;
  static const double detailAvatar = 60;
  static const double settingsRail = 180;

  // 手机
  static const double mobileHead = 44;
  static const double mobileRow = 64;
  static const double mobileAvatar = 44;
  // 实测：60 内容高 + 1px 顶边，随 decoration 计入盒高。
  static const double tabBar = 61;

  // 两端共用
  static const double composer = 64;
  static const double inputHeight = 38;
  static const double smallControl = 34;
  static const double listSearch = 36;
  static const double sectionHead = 32;
  static const double indexBar = 28;
  static const double indexBarRow = 24;
  static const double iconBlock = 40;
  static const double settingsRow = 58;
  static const double settingsCatRow = 44;
}
