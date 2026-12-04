import 'package:flutter/widgets.dart';

/// 全站唯一图标出口。
///
/// 之前直接散用 `Icons.*_rounded`：Material 的 rounded 变体笔画随字号跳、
/// 端点偏「安卓 2018」，和 t1 位图图标混着用，一眼两套语言。
/// 现在收在 Lucide 一套线性图标（24 网格、1.75 描边、几何端点）上，
/// 字体随仓库走 `assets/fonts/lucide.ttf`，不依赖任何图标包。
///
/// 取色一律在调用点用 `Icon(color:)`，这里只给字形。
class WispIcons {
  const WispIcons._();

  /// `contact`
  static const IconData addressBook =
      IconData(0xf24d, fontFamily: 'WispIcons');

  /// `archive`
  static const IconData archive =
      IconData(0xf130, fontFamily: 'WispIcons');

  /// `rotateCw`
  static const IconData arrowClockwise =
      IconData(0xf492, fontFamily: 'WispIcons');

  /// `arrowDownLeft`
  static const IconData arrowDownLeft =
      IconData(0xf142, fontFamily: 'WispIcons');

  /// `arrowLeft`
  static const IconData arrowLeft =
      IconData(0xf14f, fontFamily: 'WispIcons');

  /// `externalLink`
  static const IconData arrowSquareOut =
      IconData(0xf29b, fontFamily: 'WispIcons');

  /// `arrowUpRight`
  static const IconData arrowUpRight =
      IconData(0xf167, fontFamily: 'WispIcons');

  /// `arrowDownUp`
  static const IconData arrowsDownUp =
      IconData(0xf14c, fontFamily: 'WispIcons');

  /// `radio`
  static const IconData broadcast =
      IconData(0xf472, fontFamily: 'WispIcons');

  /// `chevronDown`
  static const IconData caretDown =
      IconData(0xf1f5, fontFamily: 'WispIcons');

  /// `chevronRight`
  static const IconData caretRight =
      IconData(0xf1fb, fontFamily: 'WispIcons');

  /// `chevronUp`
  static const IconData caretUp =
      IconData(0xf1fd, fontFamily: 'WispIcons');

  /// `messagesSquare`
  static const IconData chat =
      IconData(0xf3d1, fontFamily: 'WispIcons');

  /// `messagesSquare`
  static const IconData chats =
      IconData(0xf3d1, fontFamily: 'WispIcons');

  /// `check`
  static const IconData check =
      IconData(0xf1ee, fontFamily: 'WispIcons');

  /// `checkCircle2`
  static const IconData checkCircle =
      IconData(0xf1f1, fontFamily: 'WispIcons');

  /// `circle`
  static const IconData circle =
      IconData(0xf20b, fontFamily: 'WispIcons');

  /// `contrast`
  static const IconData circleHalf =
      IconData(0xf250, fontFamily: 'WispIcons');

  /// `clipboardType`
  static const IconData clipboardText =
      IconData(0xf21f, fontFamily: 'WispIcons');

  /// `clock`
  static const IconData clock =
      IconData(0xf221, fontFamily: 'WispIcons');

  /// `history`
  static const IconData clockCounterClockwise =
      IconData(0xf35d, fontFamily: 'WispIcons');

  /// `x`
  static const IconData close =
      IconData(0xf59e, fontFamily: 'WispIcons');

  /// `downloadCloud`
  static const IconData cloudArrowDown =
      IconData(0xf288, fontFamily: 'WispIcons');

  /// `cloudOff`
  static const IconData cloudSlash =
      IconData(0xf236, fontFamily: 'WispIcons');

  /// `copy`
  static const IconData copy =
      IconData(0xf252, fontFamily: 'WispIcons');

  /// `cpu`
  static const IconData cpu =
      IconData(0xf262, fontFamily: 'WispIcons');

  /// `smartphone`
  static const IconData deviceMobile =
      IconData(0xf4dd, fontFamily: 'WispIcons');

  /// `monitorSmartphone`
  static const IconData devices =
      IconData(0xf3e6, fontFamily: 'WispIcons');

  /// `moreHorizontal`
  static const IconData dotsThree =
      IconData(0xf3ed, fontFamily: 'WispIcons');

  /// `download`
  static const IconData downloadSimple =
      IconData(0xf287, fontFamily: 'WispIcons');

  /// `eye`
  static const IconData eye =
      IconData(0xf29c, fontFamily: 'WispIcons');

  /// `eyeOff`
  static const IconData eyeSlash =
      IconData(0xf29d, fontFamily: 'WispIcons');

  /// `file`
  static const IconData file =
      IconData(0xf2a5, fontFamily: 'WispIcons');

  /// `fileText`
  static const IconData filePdf =
      IconData(0xf2d3, fontFamily: 'WispIcons');

  /// `fileText`
  static const IconData fileText =
      IconData(0xf2d3, fontFamily: 'WispIcons');

  /// `fileArchive`
  static const IconData fileZip =
      IconData(0xf2a6, fontFamily: 'WispIcons');

  /// `clapperboard`
  static const IconData filmSlate =
      IconData(0xf217, fontFamily: 'WispIcons');

  /// `fingerprint`
  static const IconData fingerprint =
      IconData(0xf2e2, fontFamily: 'WispIcons');

  /// `activity`
  static const IconData firstAid =
      IconData(0xf101, fontFamily: 'WispIcons');

  /// `folder`
  static const IconData folder =
      IconData(0xf2f8, fontFamily: 'WispIcons');

  /// `folderOpen`
  static const IconData folderOpen =
      IconData(0xf30a, fontFamily: 'WispIcons');

  /// `filterX`
  static const IconData funnelSimpleX =
      IconData(0xf2e1, fontFamily: 'WispIcons');

  /// `settings2`
  static const IconData gearSix =
      IconData(0xf4ba, fontFamily: 'WispIcons');

  /// `globe`
  static const IconData globe =
      IconData(0xf33a, fontFamily: 'WispIcons');

  /// `globe2`
  static const IconData globeHemisphereWest =
      IconData(0xf33b, fontFamily: 'WispIcons');

  /// `server`
  static const IconData hardDrives =
      IconData(0xf4b5, fontFamily: 'WispIcons');

  /// `badge`
  static const IconData identificationCard =
      IconData(0xf177, fontFamily: 'WispIcons');

  /// `image`
  static const IconData image =
      IconData(0xf365, fontFamily: 'WispIcons');

  /// `imageOff`
  static const IconData imageBroken =
      IconData(0xf367, fontFamily: 'WispIcons');

  /// `info`
  static const IconData info =
      IconData(0xf36e, fontFamily: 'WispIcons');

  /// `laptop`
  static const IconData laptop =
      IconData(0xf382, fontFamily: 'WispIcons');

  /// `zap`
  static const IconData lightning =
      IconData(0xf5a3, fontFamily: 'WispIcons');

  /// `link`
  static const IconData link =
      IconData(0xf397, fontFamily: 'WispIcons');

  /// `lock`
  static const IconData lock =
      IconData(0xf3ae, fontFamily: 'WispIcons');

  /// `unlock`
  static const IconData lockOpen =
      IconData(0xf55f, fontFamily: 'WispIcons');

  /// `search`
  static const IconData magnifyingGlass =
      IconData(0xf4ad, fontFamily: 'WispIcons');

  /// `searchX`
  static const IconData magnifyingGlassMinus =
      IconData(0xf4b1, fontFamily: 'WispIcons');

  /// `network`
  static const IconData network =
      IconData(0xf40b, fontFamily: 'WispIcons');

  /// `stickyNote`
  static const IconData notebook =
      IconData(0xf507, fontFamily: 'WispIcons');

  /// `send`
  static const IconData paperPlaneTilt =
      IconData(0xf4b2, fontFamily: 'WispIcons');

  /// `paperclip`
  static const IconData paperclip =
      IconData(0xf431, fontFamily: 'WispIcons');

  /// `spline`
  static const IconData path =
      IconData(0xf4ec, fontFamily: 'WispIcons');

  /// `plug`
  static const IconData plug =
      IconData(0xf45a, fontFamily: 'WispIcons');

  /// `plus`
  static const IconData plus =
      IconData(0xf45e, fontFamily: 'WispIcons');

  /// `power`
  static const IconData power =
      IconData(0xf468, fontFamily: 'WispIcons');

  /// `presentation`
  static const IconData presentation =
      IconData(0xf46a, fontFamily: 'WispIcons');

  /// `pin`
  static const IconData pushPin =
      IconData(0xf450, fontFamily: 'WispIcons');

  /// `layoutList`
  static const IconData rows =
      IconData(0xf38b, fontFamily: 'WispIcons');

  /// `scrollText`
  static const IconData scroll =
      IconData(0xf4ac, fontFamily: 'WispIcons');

  /// `badgeCheck`
  static const IconData sealCheck =
      IconData(0xf179, fontFamily: 'WispIcons');

  /// `shield`
  static const IconData shield =
      IconData(0xf4bf, fontFamily: 'WispIcons');

  /// `shieldCheck`
  static const IconData shieldCheck =
      IconData(0xf4c1, fontFamily: 'WispIcons');

  /// `star`
  static const IconData star =
      IconData(0xf500, fontFamily: 'WispIcons');

  /// `table`
  static const IconData table =
      IconData(0xf51c, fontFamily: 'WispIcons');

  /// `terminal`
  static const IconData terminal =
      IconData(0xf52a, fontFamily: 'WispIcons');

  /// `trash2`
  static const IconData trash =
      IconData(0xf546, fontFamily: 'WispIcons');

  /// `gitBranch`
  static const IconData treeStructure =
      IconData(0xf32d, fontFamily: 'WispIcons');

  /// `user`
  static const IconData user =
      IconData(0xf564, fontFamily: 'WispIcons');

  /// `userMinus`
  static const IconData userMinus =
      IconData(0xf56c, fontFamily: 'WispIcons');

  /// `userPlus`
  static const IconData userPlus =
      IconData(0xf56e, fontFamily: 'WispIcons');

  /// `users`
  static const IconData users =
      IconData(0xf574, fontFamily: 'WispIcons');

  /// `alertTriangle`
  static const IconData warning =
      IconData(0xf10d, fontFamily: 'WispIcons');

  /// `alertCircle`
  static const IconData warningCircle =
      IconData(0xf10b, fontFamily: 'WispIcons');

  /// `waves`
  static const IconData waveform =
      IconData(0xf590, fontFamily: 'WispIcons');

  /// `wifi`
  static const IconData wifiHigh =
      IconData(0xf596, fontFamily: 'WispIcons');

}
