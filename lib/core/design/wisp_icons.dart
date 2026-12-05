import 'package:flutter/widgets.dart';

/// 全站唯一图标出口 —— Ant Design Icons 一套（Outlined、1024 网格、64 单位安全边）。
///
/// 字形由 `@ant-design/icons-svg` 抽出、经 svgicons2svgfont + svg2ttf 打进
/// `assets/fonts/wisp-icons.ttf`（family `WispIcons`），仓库自带、不依赖图标包。
/// Ant 没有「空心圆」这一枚（Radio 的圈由 CSS 画），这里按 1px/16px 手绘补上。
///
/// 取色一律在调用点用 `Icon(color:)`，这里只给字形。
class WispIcons {
  const WispIcons._();
  /// Ant `ContactsOutlined`
  static const IconData addressBook =
      IconData(0xea01, fontFamily: 'WispIcons');

  /// Ant `InboxOutlined`
  static const IconData archive =
      IconData(0xea02, fontFamily: 'WispIcons');

  /// Ant `ReloadOutlined`
  static const IconData arrowClockwise =
      IconData(0xea03, fontFamily: 'WispIcons');

  /// Ant `ArrowDownOutlined`
  static const IconData arrowDownLeft =
      IconData(0xea04, fontFamily: 'WispIcons');

  /// Ant `ArrowLeftOutlined`
  static const IconData arrowLeft =
      IconData(0xea05, fontFamily: 'WispIcons');

  /// Ant `ExportOutlined`
  static const IconData arrowSquareOut =
      IconData(0xea06, fontFamily: 'WispIcons');

  /// Ant `ArrowUpOutlined`
  static const IconData arrowUpRight =
      IconData(0xea07, fontFamily: 'WispIcons');

  /// Ant `SwapOutlined`
  static const IconData arrowsDownUp =
      IconData(0xea08, fontFamily: 'WispIcons');

  /// Ant `RadarChartOutlined`
  static const IconData broadcast =
      IconData(0xea09, fontFamily: 'WispIcons');

  /// Ant `DownOutlined`
  static const IconData caretDown =
      IconData(0xea0a, fontFamily: 'WispIcons');

  /// Ant `RightOutlined`
  static const IconData caretRight =
      IconData(0xea0b, fontFamily: 'WispIcons');

  /// Ant `UpOutlined`
  static const IconData caretUp =
      IconData(0xea0c, fontFamily: 'WispIcons');

  /// Ant `MessageOutlined`
  static const IconData chat =
      IconData(0xea0d, fontFamily: 'WispIcons');

  /// Ant `MessageOutlined`
  static const IconData chats =
      IconData(0xea0e, fontFamily: 'WispIcons');

  /// Ant `CheckOutlined`
  static const IconData check =
      IconData(0xea0f, fontFamily: 'WispIcons');

  /// Ant `CheckCircleOutlined`
  static const IconData checkCircle =
      IconData(0xea10, fontFamily: 'WispIcons');

  /// Ant `__ring__`
  static const IconData circle =
      IconData(0xea11, fontFamily: 'WispIcons');

  /// Ant `BulbOutlined`
  static const IconData circleHalf =
      IconData(0xea12, fontFamily: 'WispIcons');

  /// Ant `ContainerOutlined`
  static const IconData clipboardText =
      IconData(0xea13, fontFamily: 'WispIcons');

  /// Ant `ClockCircleOutlined`
  static const IconData clock =
      IconData(0xea14, fontFamily: 'WispIcons');

  /// Ant `HistoryOutlined`
  static const IconData clockCounterClockwise =
      IconData(0xea15, fontFamily: 'WispIcons');

  /// Ant `CloseOutlined`
  static const IconData close =
      IconData(0xea16, fontFamily: 'WispIcons');

  /// Ant `CloudDownloadOutlined`
  static const IconData cloudArrowDown =
      IconData(0xea17, fontFamily: 'WispIcons');

  /// Ant `DisconnectOutlined`
  static const IconData cloudSlash =
      IconData(0xea18, fontFamily: 'WispIcons');

  /// Ant `CopyOutlined`
  static const IconData copy =
      IconData(0xea19, fontFamily: 'WispIcons');

  /// Ant `AppstoreOutlined`
  static const IconData cpu =
      IconData(0xea1a, fontFamily: 'WispIcons');

  /// Ant `MobileOutlined`
  static const IconData deviceMobile =
      IconData(0xea1b, fontFamily: 'WispIcons');

  /// Ant `DesktopOutlined`
  static const IconData devices =
      IconData(0xea1c, fontFamily: 'WispIcons');

  /// Ant `MoreOutlined`
  static const IconData dotsThree =
      IconData(0xea1d, fontFamily: 'WispIcons');

  /// Ant `DownloadOutlined`
  static const IconData downloadSimple =
      IconData(0xea1e, fontFamily: 'WispIcons');

  /// Ant `EyeOutlined`
  static const IconData eye =
      IconData(0xea1f, fontFamily: 'WispIcons');

  /// Ant `EyeInvisibleOutlined`
  static const IconData eyeSlash =
      IconData(0xea20, fontFamily: 'WispIcons');

  /// Ant `FileOutlined`
  static const IconData file =
      IconData(0xea21, fontFamily: 'WispIcons');

  /// Ant `FilePdfOutlined`
  static const IconData filePdf =
      IconData(0xea22, fontFamily: 'WispIcons');

  /// Ant `FileTextOutlined`
  static const IconData fileText =
      IconData(0xea23, fontFamily: 'WispIcons');

  /// Ant `FileZipOutlined`
  static const IconData fileZip =
      IconData(0xea24, fontFamily: 'WispIcons');

  /// Ant `VideoCameraOutlined`
  static const IconData filmSlate =
      IconData(0xea25, fontFamily: 'WispIcons');

  /// Ant `ScanOutlined`
  static const IconData fingerprint =
      IconData(0xea26, fontFamily: 'WispIcons');

  /// Ant `MedicineBoxOutlined`
  static const IconData firstAid =
      IconData(0xea27, fontFamily: 'WispIcons');

  /// Ant `FolderOutlined`
  static const IconData folder =
      IconData(0xea28, fontFamily: 'WispIcons');

  /// Ant `FolderOpenOutlined`
  static const IconData folderOpen =
      IconData(0xea29, fontFamily: 'WispIcons');

  /// Ant `FilterOutlined`
  static const IconData funnelSimpleX =
      IconData(0xea2a, fontFamily: 'WispIcons');

  /// Ant `SettingOutlined`
  static const IconData gearSix =
      IconData(0xea2b, fontFamily: 'WispIcons');

  /// Ant `GlobalOutlined`
  static const IconData globe =
      IconData(0xea2c, fontFamily: 'WispIcons');

  /// Ant `CompassOutlined`
  static const IconData globeHemisphereWest =
      IconData(0xea2d, fontFamily: 'WispIcons');

  /// Ant `DatabaseOutlined`
  static const IconData hardDrives =
      IconData(0xea2e, fontFamily: 'WispIcons');

  /// Ant `IdcardOutlined`
  static const IconData identificationCard =
      IconData(0xea2f, fontFamily: 'WispIcons');

  /// Ant `PictureOutlined`
  static const IconData image =
      IconData(0xea30, fontFamily: 'WispIcons');

  /// Ant `FileImageOutlined`
  static const IconData imageBroken =
      IconData(0xea31, fontFamily: 'WispIcons');

  /// Ant `InfoCircleOutlined`
  static const IconData info =
      IconData(0xea32, fontFamily: 'WispIcons');

  /// Ant `LaptopOutlined`
  static const IconData laptop =
      IconData(0xea33, fontFamily: 'WispIcons');

  /// Ant `ThunderboltOutlined`
  static const IconData lightning =
      IconData(0xea34, fontFamily: 'WispIcons');

  /// Ant `LinkOutlined`
  static const IconData link =
      IconData(0xea35, fontFamily: 'WispIcons');

  /// Ant `LockOutlined`
  static const IconData lock =
      IconData(0xea36, fontFamily: 'WispIcons');

  /// Ant `UnlockOutlined`
  static const IconData lockOpen =
      IconData(0xea37, fontFamily: 'WispIcons');

  /// Ant `SearchOutlined`
  static const IconData magnifyingGlass =
      IconData(0xea38, fontFamily: 'WispIcons');

  /// Ant `ZoomOutOutlined`
  static const IconData magnifyingGlassMinus =
      IconData(0xea39, fontFamily: 'WispIcons');

  /// Ant `ApiOutlined`
  static const IconData network =
      IconData(0xea3a, fontFamily: 'WispIcons');

  /// Ant `BookOutlined`
  static const IconData notebook =
      IconData(0xea3b, fontFamily: 'WispIcons');

  /// Ant `SendOutlined`
  static const IconData paperPlaneTilt =
      IconData(0xea3c, fontFamily: 'WispIcons');

  /// Ant `PaperClipOutlined`
  static const IconData paperclip =
      IconData(0xea3d, fontFamily: 'WispIcons');

  /// Ant `NodeIndexOutlined`
  static const IconData path =
      IconData(0xea3e, fontFamily: 'WispIcons');

  /// Ant `UsbOutlined`
  static const IconData plug =
      IconData(0xea3f, fontFamily: 'WispIcons');

  /// Ant `PlusOutlined`
  static const IconData plus =
      IconData(0xea40, fontFamily: 'WispIcons');

  /// Ant `PoweroffOutlined`
  static const IconData power =
      IconData(0xea41, fontFamily: 'WispIcons');

  /// Ant `FilePptOutlined`
  static const IconData presentation =
      IconData(0xea42, fontFamily: 'WispIcons');

  /// Ant `PushpinOutlined`
  static const IconData pushPin =
      IconData(0xea43, fontFamily: 'WispIcons');

  /// Ant `BarsOutlined`
  static const IconData rows =
      IconData(0xea44, fontFamily: 'WispIcons');

  /// Ant `ProfileOutlined`
  static const IconData scroll =
      IconData(0xea45, fontFamily: 'WispIcons');

  /// Ant `SafetyCertificateOutlined`
  static const IconData sealCheck =
      IconData(0xea46, fontFamily: 'WispIcons');

  /// Ant `SecurityScanOutlined`
  static const IconData shield =
      IconData(0xea47, fontFamily: 'WispIcons');

  /// Ant `SafetyCertificateOutlined`
  static const IconData shieldCheck =
      IconData(0xea48, fontFamily: 'WispIcons');

  /// Ant `StarOutlined`
  static const IconData star =
      IconData(0xea49, fontFamily: 'WispIcons');

  /// Ant `TableOutlined`
  static const IconData table =
      IconData(0xea4a, fontFamily: 'WispIcons');

  /// Ant `CodeOutlined`
  static const IconData terminal =
      IconData(0xea4b, fontFamily: 'WispIcons');

  /// Ant `DeleteOutlined`
  static const IconData trash =
      IconData(0xea4c, fontFamily: 'WispIcons');

  /// Ant `ApartmentOutlined`
  static const IconData treeStructure =
      IconData(0xea4d, fontFamily: 'WispIcons');

  /// Ant `UserOutlined`
  static const IconData user =
      IconData(0xea4e, fontFamily: 'WispIcons');

  /// Ant `UserDeleteOutlined`
  static const IconData userMinus =
      IconData(0xea4f, fontFamily: 'WispIcons');

  /// Ant `UserAddOutlined`
  static const IconData userPlus =
      IconData(0xea50, fontFamily: 'WispIcons');

  /// Ant `TeamOutlined`
  static const IconData users =
      IconData(0xea51, fontFamily: 'WispIcons');

  /// Ant `WarningOutlined`
  static const IconData warning =
      IconData(0xea52, fontFamily: 'WispIcons');

  /// Ant `ExclamationCircleOutlined`
  static const IconData warningCircle =
      IconData(0xea53, fontFamily: 'WispIcons');

  /// Ant `AudioOutlined`
  static const IconData waveform =
      IconData(0xea54, fontFamily: 'WispIcons');

  /// Ant `WifiOutlined`
  static const IconData wifiHigh =
      IconData(0xea55, fontFamily: 'WispIcons');
}