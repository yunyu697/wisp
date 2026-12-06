import 'dart:convert';

/// 设备类型，只影响图标，不参与协议逻辑。
enum DeviceKind {
  mobile,
  desktop,
  web,
  headless,
  server,
  unknown;

  String get wire => name;

  /// 类型的中文短名：界面上只作为名字后面的后缀（`· 手机`），不进头像。
  /// 类型是固定的六种，两三个字比 12px 的设备图标清楚得多。
  String get label => switch (this) {
        DeviceKind.mobile => '手机',
        DeviceKind.desktop => '电脑',
        DeviceKind.web => '网页',
        DeviceKind.headless => '终端',
        DeviceKind.server => '服务器',
        DeviceKind.unknown => '设备',
      };

  static DeviceKind parse(String? value) {
    switch (value) {
      case 'mobile':
        return DeviceKind.mobile;
      case 'desktop':
        return DeviceKind.desktop;
      case 'web':
        return DeviceKind.web;
      case 'headless':
        return DeviceKind.headless;
      case 'server':
        return DeviceKind.server;
      default:
        return DeviceKind.unknown;
    }
  }
}

/// 局域网里发现的一台设备。
class WispDevice {
  WispDevice({
    required this.alias,
    required this.ip,
    required this.fingerprint,
    this.version = '2.2',
    this.deviceModel,
    this.kind = DeviceKind.unknown,
    this.port = 53317,
    this.https = true,
    this.download = false,
    this.username = '',
    this.lastSeen,
  });

  final String alias;
  final String ip;
  final String fingerprint;
  final String version;
  final String? deviceModel;
  final DeviceKind kind;
  final int port;
  final bool https;
  final bool download;

  /// 对方的识别用户名（扩展字段，官方客户端不会带）。
  final String username;

  DateTime? lastSeen;

  /// 稳定的唯一键：指纹优先，没有指纹时退回 IP。
  String get key => fingerprint.isNotEmpty ? fingerprint : ip;

  String get baseUrl => '${https ? 'https' : 'http'}://$ip:$port';

  String get shortFingerprint =>
      fingerprint.length <= 8 ? fingerprint : fingerprint.substring(0, 8).toUpperCase();

  String get modelLabel {
    if (deviceModel != null && deviceModel!.isNotEmpty) return deviceModel!;
    switch (kind) {
      case DeviceKind.mobile:
        return '移动设备';
      case DeviceKind.desktop:
        return '桌面设备';
      case DeviceKind.web:
        return '浏览器';
      case DeviceKind.headless:
        return '命令行';
      case DeviceKind.server:
        return '服务器';
      case DeviceKind.unknown:
        return '未知设备';
    }
  }

  WispDevice copyWith({String? alias, int? port, DateTime? lastSeen}) => WispDevice(
        alias: alias ?? this.alias,
        ip: ip,
        fingerprint: fingerprint,
        version: version,
        deviceModel: deviceModel,
        kind: kind,
        port: port ?? this.port,
        https: https,
        download: download,
        username: username,
        lastSeen: lastSeen ?? this.lastSeen,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'alias': alias,
        'version': version,
        'deviceModel': deviceModel,
        'deviceType': kind.wire,
        'fingerprint': fingerprint,
        'port': port,
        'protocol': https ? 'https' : 'http',
        'download': download,
        if (username.isNotEmpty) 'username': username,
      };

  factory WispDevice.fromJson(Map<String, dynamic> json, {required String ip}) => WispDevice(
        alias: (json['alias'] as String?)?.trim().isNotEmpty == true
            ? json['alias'] as String
            : '未命名设备',
        ip: ip,
        fingerprint: (json['fingerprint'] as String?) ?? '',
        version: (json['version'] as String?) ?? '2.2',
        deviceModel: json['deviceModel'] as String?,
        kind: DeviceKind.parse(json['deviceType'] as String?),
        port: (json['port'] as num?)?.toInt() ?? 53317,
        https: (json['protocol'] as String?) != 'http',
        download: (json['download'] as bool?) ?? false,
        username: (json['username'] as String?) ?? '',
        lastSeen: DateTime.now(),
      );

  static WispDevice? tryParse(String raw, String ip) {
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return WispDevice.fromJson(decoded, ip: ip);
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
