import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_service.dart';

/// TOFU（首次连接固定）的一条记录：某台设备第一次成功握手时是哪张证书。
@immutable
class PinnedPeer {
  const PinnedPeer({
    required this.alias,
    required this.ip,
    required this.fingerprint,
    required this.pinnedAtMs,
  });

  final String alias;
  final String ip;

  /// 64 位小写十六进制的证书 SHA-256。
  final String fingerprint;
  final int pinnedAtMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'alias': alias,
        'ip': ip,
        'fingerprint': fingerprint,
        'pinnedAtMs': pinnedAtMs,
      };

  static PinnedPeer? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final String fp = (raw['fingerprint'] as String?) ?? '';
    if (!WispSettings.isSha256Fingerprint(fp)) return null;
    return PinnedPeer(
      alias: (raw['alias'] as String?) ?? '',
      ip: (raw['ip'] as String?) ?? '',
      fingerprint: fp.trim().toLowerCase(),
      pinnedAtMs: (raw['pinnedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 一次握手的信任结论。
///
/// * [unknown]：从没见过这台设备，或对方没给出证书形状的指纹（老版本）。
///   此时放行，成功之后才固定——这就是"首次使用即信任"。
/// * [trusted]：与固定值一致。
/// * [changed]：同一个位置（别名 + IP）换了证书。发送前必须让用户确认：
///   可能是对方重装，也可能是有人在冒充。
enum TrustVerdict { unknown, trusted, changed }

@immutable
class TrustCheck {
  const TrustCheck(this.verdict, {this.pinned});

  final TrustVerdict verdict;
  final PinnedPeer? pinned;
}

/// 纯函数层：判定规则集中在这里，便于单元测试逐条钉住。
class PeerTrust {
  const PeerTrust._();

  /// 固定表的键：**别名 + IP**。
  ///
  /// 为什么不用指纹本身当键：那样永远"一致"，TOFU 就成了摆设。也不能只用
  /// IP（DHCP 会把地址发给另一台机器），或只用别名（用户可以随便改）。
  /// 两个一起用，误报只会出现在"同一网段、同名设备抢了同一个地址"这种
  /// 极端情况，而那时停下来问一句本来也合理。
  static String keyOf(String alias, String ip) =>
      '${alias.trim().toLowerCase()}@${ip.trim()}';

  static TrustCheck check({
    required String alias,
    required String ip,
    required String claimed,
    required Map<String, PinnedPeer> pins,
  }) {
    final PinnedPeer? pinned = pins[keyOf(alias, ip)];
    final String claim = claimed.trim().toLowerCase();
    if (!WispSettings.isSha256Fingerprint(claim)) {
      // 老客户端上报的不是证书指纹（协议允许随机串），无从比对。
      return TrustCheck(
        pinned == null ? TrustVerdict.unknown : TrustVerdict.trusted,
        pinned: pinned,
      );
    }
    if (pinned == null) return const TrustCheck(TrustVerdict.unknown);
    return TrustCheck(
      pinned.fingerprint == claim ? TrustVerdict.trusted : TrustVerdict.changed,
      pinned: pinned,
    );
  }
}

/// 固定表的持久化。单独一个 key，不塞进 settings：它随每次传输变化，
/// 而 settings 是用户偏好，两者混在一起会让"改个开关"也要重写整张表。
class TrustStore {
  static const String _key = 'wisp.trust.v1';

  Future<Map<String, PinnedPeer>> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_key);
    if (raw == null) return <String, PinnedPeer>{};
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final Map<String, PinnedPeer> result = <String, PinnedPeer>{};
        for (final MapEntry<String, dynamic> e in decoded.entries) {
          final PinnedPeer? peer = PinnedPeer.fromJson(e.value);
          if (peer != null) result[e.key] = peer;
        }
        return result;
      }
    } on FormatException {
      // noqa: SWALLOW 落盘损坏时退回空表：下一次握手会重新固定，不会误拦。
    }
    return <String, PinnedPeer>{};
  }

  Future<void> save(Map<String, PinnedPeer> pins) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(<String, dynamic>{
        for (final MapEntry<String, PinnedPeer> e in pins.entries)
          e.key: e.value.toJson(),
      }),
    );
  }
}
