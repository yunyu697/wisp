import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../models/device.dart';
import '../models/network.dart';
import 'update_service.dart';

/// 入站请求的接收策略（免确认的"免打扰"档位）。
///
/// 白名单只认对端自报的 fingerprint，所以这是"免打扰"而不是身份认证；
/// PIN / 用户名范围 / 证书指纹校验仍照常生效。
enum ReceivePolicy { ask, trusted, all }

/// 列表密度。舒适 56px 行高，紧凑 44px；只影响行高与列表内距，
/// 不改字号与热区（`按合同 A-16`）。
enum WispDensity { comfortable, compact }

/// 可持久化的用户偏好。不可变对象，改动一律 copyWith 后整体落盘。
@immutable
class WispSettings {
  const WispSettings({
    required this.alias,
    required this.fingerprint,
    this.deviceId = '',
    this.visible = true,
    this.encryption = true,
    this.pinEnabled = false,
    this.pin = '',
    this.autoAccept = false,
    this.receivePolicy = ReceivePolicy.ask,
    this.trustedFingerprints = const <String>[],
    this.saveDirectory,
    this.themeMode = ThemeMode.system,
    this.density = WispDensity.comfortable,
    this.deviceKind = DeviceKind.desktop,
    this.username = '',
    this.port = 53317,
    this.networkInterface,
    this.discoveryMode = DiscoveryMode.auto,
    this.scanIntervalSeconds = 30,
    this.minimizeToTray = true,
    this.silentStart = false,
    this.floatingBall = false,
    this.ballShowDelayMs = 300,
    this.ballPosX,
    this.ballPosY,
    this.ballSnapped = false,
    this.ballEdge = -1,
    this.installAsService = false,
    this.updateCheckHours = WispUpdateCadence.defaultHours,
    this.lastUpdateCheckMs = 0,
    this.walkthroughMask = 0,
  });

  final String alias;

  /// 对端看到的身份：**本机证书的 SHA-256**（64 位小写十六进制）。
  ///
  /// 2.7.0 之前这里是 32 位随机串（协议里当设备 ID 用），导致两端没法真正
  /// 比对方证书；现在它与证书同源，由启动流程按实际证书重算一次再落盘。
  final String fingerprint;

  /// 本机的稳定随机 ID（32 位十六进制），只用于"排掉自己发的组播包"这类
  /// 内部场景，不再对外声明。老版本把随机串叫 fingerprint，升级时原值搬到这里。
  final String deviceId;
  final bool visible;
  final bool encryption;
  final bool pinEnabled;
  final String pin;

  /// 设置页"自动接收"开关的遗留字段：仍保留（UI 开关还在），
  /// 真正决定免确认行为的是 [receivePolicy]，两者由 setAutoAccept 同步。
  final bool autoAccept;

  /// 入站接收策略，见 [ReceivePolicy]。
  final ReceivePolicy receivePolicy;

  /// 免确认白名单，只存 fingerprint（对端自报值）。
  final List<String> trustedFingerprints;

  final String? saveDirectory;
  final ThemeMode themeMode;
  final WispDensity density;

  /// 列表行高：舒适 56 / 紧凑 44（合同 row / rowCompact）。
  double get rowHeight => density == WispDensity.compact ? 44 : 56;
  final DeviceKind deviceKind;

  /// 识别用户名。留空表示不设限，能发现局域网里所有设备；
  /// 填了之后只显示同名用户的设备。
  final String username;

  /// 监听端口。默认 53317，和官方 LocalSend 一致；
  /// 同机跑两个 LocalSend 时改成别的端口即可。
  final int port;

  /// 指定使用哪块网卡发组播（null = 自动选默认那块）。
  final String? networkInterface;

  /// 发现方式：组播、扫描，还是两者都用。
  final DiscoveryMode discoveryMode;

  /// 周期扫描的间隔秒数，0 表示关掉周期扫描（只在启动和手动触发时扫）。
  final int scanIntervalSeconds;

  /// 点关闭按钮时是否最小化到系统托盘。
  final bool minimizeToTray;

  /// 静默启动：启动时不显示主窗口，只在托盘里待着。
  ///
  /// 典型场景是开机自启——用户开机只是想让它在后台等着收文件，
  /// 不需要每次都被一个窗口挡住。
  final bool silentStart;

  // 已退役：仅兼容读取旧配置，UI 与原生层不再使用（常驻悬浮球整体下线）。
  /// 是否启用桌面悬浮球。启用后桌面上常驻一个软件图标圆球，
  /// 有传输请求时在它旁边弹出气泡。
  final bool floatingBall;

  // 已退役：仅兼容读取旧配置，UI 与原生层不再使用。
  /// 悬浮球收成把手后，鼠标悬停多久自动展开（毫秒，0 = 立即）。
  final int ballShowDelayMs;

  // 已退役：仅兼容读取旧配置，UI 与原生层不再使用。
  /// 悬浮球上次停留的位置（物理像素）。null 表示还没拖过，用默认右下角。
  final int? ballPosX;
  final int? ballPosY;

  // 已退役：仅兼容读取旧配置，UI 与原生层不再使用。
  /// 上次停留时是否吸附在屏幕边缘，及在哪条边（0 左 1 右 2 上 3 下）。
  final bool ballSnapped;
  final int ballEdge;

  /// 是否安装了 Windows 守护服务（防意外退出 + 开机自启）。
  /// 只作界面记忆，真实状态以服务管理器为准（启动时回查）。
  final bool installAsService;

  /// 自动检查更新的最小间隔小时数（见 [WispUpdateCadence]）。
  final int updateCheckHours;

  /// 上次自动检查的毫秒时间戳，0 = 从未检查过。手动检查也会刷新它。
  final int lastUpdateCheckMs;

  /// 键盘走查进度：按位存，第 i 位为 1 表示清单第 i+1 条已经过。
  ///
  /// 为什么存位而不是列表：清单条目是代码里的常量，顺序会随改版变；
  /// 存"第几条过了"比存"哪条文本过了"更省也更稳。判断与读写统一走
  /// `core/debug_walkthrough.dart` 里的几个纯函数，不在这里再写一份位运算。
  final int walkthroughMask;

  /// 是否设了识别用户名。
  bool get hasUsername => username.trim().isNotEmpty;

  /// 落盘的 fingerprint 是否已经是"证书哈希"的形状（64 位十六进制）。
  ///
  /// 这一条是升级迁移的判据：2.6.x 存的是 32 位随机串，读到它必须换成
  /// 真实证书哈希，否则对端拿我们的声明去比证书永远不等。
  bool get hasCertFingerprint => isSha256Fingerprint(fingerprint);

  /// 64 位十六进制判据（与 `WispTls` 里对端声明的判据同一口径）。
  static bool isSha256Fingerprint(String value) =>
      RegExp(r'^[0-9a-f]{64}$').hasMatch(value.trim().toLowerCase());

  /// 是否对这次入站请求免确认。白名单只认 fingerprint（对端自报值），
  /// 所以这是「免打扰」而不是身份认证；PIN / 用户名范围 / 证书校验仍照常生效。
  /// 无 fingerprint 的老设备永不自动接收；超限回落确认，防灌盘。
  bool shouldAutoAccept({
    required String fingerprint,
    required int fileCount,
    required int totalBytes,
  }) {
    if (fingerprint.trim().isEmpty) return false;
    if (fileCount > WispProtocol.maxAutoAcceptFiles) return false;
    if (totalBytes > WispProtocol.maxAutoAcceptBytes) return false;
    switch (receivePolicy) {
      case ReceivePolicy.all:
        return true;
      case ReceivePolicy.trusted:
        return trustedFingerprints.contains(fingerprint);
      case ReceivePolicy.ask:
        return false;
    }
  }

  WispSettings copyWith({
    String? alias,
    String? fingerprint,
    String? deviceId,
    bool? visible,
    bool? encryption,
    bool? pinEnabled,
    String? pin,
    bool? autoAccept,
    ReceivePolicy? receivePolicy,
    List<String>? trustedFingerprints,
    String? saveDirectory,
    ThemeMode? themeMode,
    WispDensity? density,
    DeviceKind? deviceKind,
    String? username,
    int? port,
    String? networkInterface,
    bool clearNetworkInterface = false,
    DiscoveryMode? discoveryMode,
    int? scanIntervalSeconds,
    bool? minimizeToTray,
    bool? silentStart,
    bool? floatingBall,
    int? ballShowDelayMs,
    int? ballPosX,
    int? ballPosY,
    bool? ballSnapped,
    int? ballEdge,
    bool? installAsService,
    int? updateCheckHours,
    int? lastUpdateCheckMs,
    int? walkthroughMask,
  }) =>
      WispSettings(
        alias: alias ?? this.alias,
        fingerprint: fingerprint ?? this.fingerprint,
        deviceId: deviceId ?? this.deviceId,
        visible: visible ?? this.visible,
        encryption: encryption ?? this.encryption,
        pinEnabled: pinEnabled ?? this.pinEnabled,
        pin: pin ?? this.pin,
        autoAccept: autoAccept ?? this.autoAccept,
        receivePolicy: receivePolicy ?? this.receivePolicy,
        trustedFingerprints: trustedFingerprints ?? this.trustedFingerprints,
        saveDirectory: saveDirectory ?? this.saveDirectory,
        themeMode: themeMode ?? this.themeMode,
        density: density ?? this.density,
        deviceKind: deviceKind ?? this.deviceKind,
        username: username ?? this.username,
        port: port ?? this.port,
        networkInterface:
            clearNetworkInterface ? null : (networkInterface ?? this.networkInterface),
        discoveryMode: discoveryMode ?? this.discoveryMode,
        scanIntervalSeconds: scanIntervalSeconds ?? this.scanIntervalSeconds,
        minimizeToTray: minimizeToTray ?? this.minimizeToTray,
        silentStart: silentStart ?? this.silentStart,
        floatingBall: floatingBall ?? this.floatingBall,
        ballShowDelayMs: ballShowDelayMs ?? this.ballShowDelayMs,
        ballPosX: ballPosX ?? this.ballPosX,
        ballPosY: ballPosY ?? this.ballPosY,
        ballSnapped: ballSnapped ?? this.ballSnapped,
        ballEdge: ballEdge ?? this.ballEdge,
        installAsService: installAsService ?? this.installAsService,
        updateCheckHours: updateCheckHours ?? this.updateCheckHours,
        lastUpdateCheckMs: lastUpdateCheckMs ?? this.lastUpdateCheckMs,
        walkthroughMask: walkthroughMask ?? this.walkthroughMask,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'alias': alias,
        'fingerprint': fingerprint,
        'deviceId': deviceId,
        'visible': visible,
        'encryption': encryption,
        'pinEnabled': pinEnabled,
        'pin': pin,
        'autoAccept': autoAccept,
        'receivePolicy': receivePolicy.name,
        'trustedFingerprints': trustedFingerprints,
        'saveDirectory': saveDirectory,
        'themeMode': themeMode.name,
        'density': density.name,
        'deviceKind': deviceKind.name,
        'username': username,
        'port': port,
        'networkInterface': networkInterface,
        'discoveryMode': discoveryMode.name,
        'scanIntervalSeconds': scanIntervalSeconds,
        'minimizeToTray': minimizeToTray,
        'silentStart': silentStart,
        'floatingBall': floatingBall,
        'ballShowDelayMs': ballShowDelayMs,
        'ballPosX': ballPosX,
        'ballPosY': ballPosY,
        'ballSnapped': ballSnapped,
        'ballEdge': ballEdge,
        'installAsService': installAsService,
        'updateCheckHours': updateCheckHours,
        'lastUpdateCheckMs': lastUpdateCheckMs,
        'walkthroughMask': walkthroughMask,
      };

  factory WispSettings.fromJson(Map<String, dynamic> json) {
    final String storedFingerprint = (json['fingerprint'] as String?) ?? '';
    final String storedDeviceId = (json['deviceId'] as String?) ?? '';
    // 升级迁移：2.6.x 及以前 `fingerprint` 存的是 32 位随机设备 ID。原值搬进
    // deviceId 留作内部标识；fingerprint 先留空，由启动流程按本机真实证书重算
    // （AppState.init → syncCertificateIdentity），不在这里猜。
    final String deviceId = storedDeviceId.trim().isNotEmpty
        ? storedDeviceId.trim()
        : (storedFingerprint.trim().isNotEmpty
            ? storedFingerprint.trim()
            : _randomFingerprint());
    final String fingerprint = isSha256Fingerprint(storedFingerprint)
        ? storedFingerprint.trim().toLowerCase()
        : '';
    return WispSettings(
        alias: (json['alias'] as String?) ?? '我的设备',
        fingerprint: fingerprint,
        deviceId: deviceId,
        visible: (json['visible'] as bool?) ?? true,
        encryption: (json['encryption'] as bool?) ?? true,
        pinEnabled: (json['pinEnabled'] as bool?) ?? false,
        pin: (json['pin'] as String?) ?? '',
        autoAccept: (json['autoAccept'] as bool?) ?? false,
        // 兼容老数据：没有 receivePolicy 键时按旧的 autoAccept 开关兜底；
        // 有该键但值无法识别就回落到最保守的 ask。
        receivePolicy: json.containsKey('receivePolicy')
            ? ReceivePolicy.values.firstWhere(
                (ReceivePolicy p) => p.name == json['receivePolicy'],
                orElse: () => ReceivePolicy.ask,
              )
            : ((json['autoAccept'] as bool?) ?? false
                ? ReceivePolicy.all
                : ReceivePolicy.ask),
        trustedFingerprints:
            (json['trustedFingerprints'] as List<dynamic>? ?? <dynamic>[])
                .map((dynamic e) => e.toString())
                .toList(),
        saveDirectory: json['saveDirectory'] as String?,
        themeMode: ThemeMode.values.firstWhere(
          (ThemeMode m) => m.name == json['themeMode'],
          orElse: () => ThemeMode.system,
        ),
        density: WispDensity.values.firstWhere(
          (WispDensity d) => d.name == json['density'],
          orElse: () => WispDensity.comfortable,
        ),
        deviceKind: DeviceKind.parse(json['deviceKind'] as String?),
        username: (json['username'] as String?) ?? '',
        port: (json['port'] as num?)?.toInt() ?? 53317,
        networkInterface: json['networkInterface'] as String?,
        discoveryMode: DiscoveryMode.parse(json['discoveryMode'] as String?),
        scanIntervalSeconds: (json['scanIntervalSeconds'] as num?)?.toInt() ?? 30,
        minimizeToTray: (json['minimizeToTray'] as bool?) ?? true,
        silentStart: (json['silentStart'] as bool?) ?? false,
        floatingBall: (json['floatingBall'] as bool?) ?? false,
        ballShowDelayMs: (json['ballShowDelayMs'] as num?)?.toInt() ?? 300,
        ballPosX: (json['ballPosX'] as num?)?.toInt(),
        ballPosY: (json['ballPosY'] as num?)?.toInt(),
        ballSnapped: (json['ballSnapped'] as bool?) ?? false,
        ballEdge: (json['ballEdge'] as num?)?.toInt() ?? -1,
        installAsService: (json['installAsService'] as bool?) ?? false,
        updateCheckHours:
            (json['updateCheckHours'] as num?)?.toInt() ?? WispUpdateCadence.defaultHours,
        lastUpdateCheckMs: (json['lastUpdateCheckMs'] as num?)?.toInt() ?? 0,
        walkthroughMask: (json['walkthroughMask'] as num?)?.toInt() ?? 0,
      );
  }

  static WispSettings defaults() => WispSettings(
        alias: _defaultAlias(),
        fingerprint: '',
        deviceId: _randomFingerprint(),
        deviceKind: _guessDeviceKind(),
      );

  static String _defaultAlias() {
    final String model = _platformLabel();
    return '$model 上的 Wisp';
  }

  static String _platformLabel() {
    if (Platform.isMacOS) return 'Mac';
    if (Platform.isWindows) return 'PC';
    if (Platform.isIOS) return 'iPhone';
    if (Platform.isAndroid) return 'Android';
    if (Platform.isLinux) return 'Linux';
    return '设备';
  }

  static DeviceKind _guessDeviceKind() {
    if (Platform.isAndroid || Platform.isIOS) return DeviceKind.mobile;
    return DeviceKind.desktop;
  }

  /// 32 位十六进制指纹。开启加密时，真实部署应换成证书 SHA-256。
  static String _randomFingerprint() {
    final Random random = Random.secure();
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}

class SettingsService {
  static const String _key = 'wisp.settings.v1';

  Future<WispSettings> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_key);
    if (raw == null) {
      final WispSettings fresh = WispSettings.defaults();
      await save(fresh);
      return fresh;
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return WispSettings.fromJson(decoded);
    } on FormatException {
      // noqa: SWALLOW 落盘数据损坏时不要崩，退回默认值。
    }
    return WispSettings.defaults();
  }

  Future<void> save(WispSettings settings) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(settings.toJson()));
  }
}
