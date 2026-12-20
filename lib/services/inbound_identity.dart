import 'dart:async';
import 'dart:io';

import '../core/constants.dart';
import '../models/device.dart';
import 'settings_service.dart';
import 'tls_service.dart';

/// 一条入站请求的身份结论。
///
/// 2.7.0 之前接收端**没法**验证发送方：入站请求里的 `request.certificate`
/// 恒为 null（Dart 的 HttpClient 不支持客户端证书），发送方在报文里报的
/// `fingerprint` 只是"它说它是谁"。2.10.0 换了一条路——**回连核对**：
/// 接收端拿着对方声明的指纹，回头连一次对方的 `info`，看那边端上摆出来的
/// 证书哈希是不是同一个。要冒充就得在对方地址上出示对方的私钥，做不到。
///
/// 结论只有四种，缺一种就会把"不知道"说成"通过"：
/// * [verified]：回连拿到的证书哈希 == 它声明的指纹。
/// * [mismatch]：对得上地址、对不上证书 —— 有人在冒充，直接拒。
/// * [unreachable]：连不上（关端口、防火墙、刚从后台被叫醒）。**不拒**，
///   但要如实标成"没核对"，别让它看起来和 verified 一样。
/// * [unchecked]：压根没有可比的东西 —— 明文 HTTP，或对方报的是老版本的
///   32 位随机串（不是证书指纹形状）。
enum IdentityVerdict { verified, mismatch, unreachable, unchecked }

/// 为什么没核对成。界面上要说得具体，用户才知道该不该担心。
enum IdentityBasis {
  /// 核对通过。
  matched,

  /// 地址上的证书不是它声明的指纹。
  certMismatch,

  /// 对方没开 HTTPS（或本机没证书退回了明文），没有证书可比。
  plainHttp,

  /// 对方报的不是证书指纹（老版本 Wisp / 官方客户端的随机串）。
  notAFingerprint,

  /// 回连超时、被拒、或对方那个端口没有 HTTP 服务在应答。
  noAnswer,

  /// 对方地址不是可回连的地址（如组播报文的 0.0.0.0）。
  badAddress,
}

/// 一次核对的结果。纯数据，不带 I/O，方便逐条断言。
class InboundIdentity {
  const InboundIdentity({
    required this.verdict,
    required this.basis,
    required this.declared,
    this.actual,
  });

  const InboundIdentity.unchecked(this.basis)
      : verdict = IdentityVerdict.unchecked,
        declared = '',
        actual = null;

  final IdentityVerdict verdict;
  final IdentityBasis basis;

  /// 对方在报文里声明的指纹（已归一化成 64 位小写十六进制，非指纹形状时为空）。
  final String declared;

  /// 回连取到的真实证书哈希（归一化）。只有 [IdentityVerdict.verified] 与
  /// [IdentityVerdict.mismatch] 有值。
  final String? actual;

  bool get isVerified => verdict == IdentityVerdict.verified;

  /// 能不能继续收这份内容。冒充（[IdentityVerdict.mismatch]）一律不收；
  /// 其余三种都放行，只是"没核对"要如实告诉用户。
  bool get allowsTransfer => verdict != IdentityVerdict.mismatch;

  /// 弹层上那一行字。短、说结论、不吓人也不粉饰。
  String get summary {
    switch (verdict) {
      case IdentityVerdict.verified:
        return '证书已核对：这个地址上跑的确实是对方那把证书';
      case IdentityVerdict.mismatch:
        return '这个地址上的证书不是它声明的指纹，已拦下';
      case IdentityVerdict.unreachable:
        return '没能核对证书：对方没应答回查（关端口、防火墙，或刚从后台被叫醒）';
      case IdentityVerdict.unchecked:
        return switch (basis) {
          IdentityBasis.plainHttp => '明文连接，没有证书可核对',
          IdentityBasis.notAFingerprint => '对方报的不是证书指纹，无法核对',
          _ => '没有可核对的信息',
        };
    }
  }

  /// 界面上的短标签：一眼分清"核对过"和"没核对"。
  String get badge => switch (verdict) {
        IdentityVerdict.verified => '已核对',
        IdentityVerdict.mismatch => '冒充',
        IdentityVerdict.unreachable => '未核对',
        IdentityVerdict.unchecked => '无证书',
      };
}

/// 回连核对的执行者。
///
/// 为什么是"回连"而不是"让它出示证书"：mTLS 在 Dart 的 HttpClient 侧做不到
/// （见 README §八.2），而回连只用一个普通 GET，不需要对端配合——对方跑的
/// 是本机版本就该有 `info` 端点，跑的是老版本或官方客户端时会落到
/// [IdentityVerdict.unreachable]，我们照样收，只是标成没核对。
class InboundIdentityProbe {
  const InboundIdentityProbe({this.timeout = const Duration(milliseconds: 1200)});

  /// 回连给多少时间。这个时间会直接加在"对方点发送"到"弹层出现"之间，
  /// 所以宁可短：局域网里一次 GET 通常几十毫秒，1.2 秒还没回就是没开。
  final Duration timeout;

  Future<InboundIdentity> verify(WispDevice sender) async {
    final String declared = WispTls.normalizeFingerprint(sender.fingerprint);
    if (!WispSettings.isSha256Fingerprint(declared)) {
      return const InboundIdentity.unchecked(IdentityBasis.notAFingerprint);
    }
    if (!sender.https) {
      return const InboundIdentity.unchecked(IdentityBasis.plainHttp);
    }
    final String ip = sender.ip.trim();
    if (ip.isEmpty || ip == '0.0.0.0' || ip == '::') {
      return const InboundIdentity.unchecked(IdentityBasis.badAddress);
    }

    X509Certificate? seen;
    final HttpClient client = HttpClient()
      ..connectionTimeout = timeout
      ..idleTimeout = const Duration(seconds: 5)
      // 自签证书本来就不会过校验链；握手要不要继续由我们自己判——先收下
      // 证书，再拿哈希去比它声明的指纹。这里返回 false 只会得到一句
      // "certificate verify failed"，拿不到哈希就没法说清是谁。
      ..badCertificateCallback = (X509Certificate cert, String host, int port) {
        seen ??= cert;
        return true;
      };

    try {
      final Uri uri = Uri.parse(
          'https://$ip:${sender.port}${WispProtocol.infoPath}');
      final HttpClientRequest request = await client.getUrl(uri).timeout(timeout);
      final HttpClientResponse response = await request.close().timeout(timeout);
      await response.drain<void>().timeout(timeout);
      final X509Certificate? cert = seen;
      if (cert == null) {
        // 连上了却没拿到证书：只可能是对端在这个端口上跑的是明文 HTTP。
        return InboundIdentity(
          verdict: IdentityVerdict.unreachable,
          basis: IdentityBasis.noAnswer,
          declared: declared,
        );
      }
      final String actual = WispTls.compactFingerprint(cert);
      return InboundIdentity(
        verdict: actual == declared
            ? IdentityVerdict.verified
            : IdentityVerdict.mismatch,
        basis: actual == declared
            ? IdentityBasis.matched
            : IdentityBasis.certMismatch,
        declared: declared,
        actual: actual,
      );
    } on TimeoutException {
      return InboundIdentity(
        verdict: IdentityVerdict.unreachable,
        basis: IdentityBasis.noAnswer,
        declared: declared,
      );
    } on SocketException {
      return InboundIdentity(
        verdict: IdentityVerdict.unreachable,
        basis: IdentityBasis.noAnswer,
        declared: declared,
      );
    } on HandshakeException {
      // 握手在拿到证书前就断了：对端那个端口不是 TLS，或密钥没就绪。
      return InboundIdentity(
        verdict: IdentityVerdict.unreachable,
        basis: IdentityBasis.noAnswer,
        declared: declared,
      );
    } on HttpException {
      return InboundIdentity(
        verdict: IdentityVerdict.unreachable,
        basis: IdentityBasis.noAnswer,
        declared: declared,
      );
    } catch (_) {
      // 兜底同样走"没核对"，绝不把异常当成核对通过。
      return InboundIdentity(
        verdict: IdentityVerdict.unreachable,
        basis: IdentityBasis.noAnswer,
        declared: declared,
      );
    } finally {
      client.close(force: true);
    }
  }
}

/// 回连结果的短时缓存：同一台设备连发几条消息时不该每条都多等一次。
///
/// 键是"地址 + 它声明的指纹"：任一变化就必须重新核对——这正是我们要防的
/// 那种变化。缓存 5 分钟，够一个会话用，也不会让"对方重装了"这件事被
/// 旧结论盖住太久。
class IdentityCache {
  IdentityCache({this.ttl = const Duration(minutes: 5)});

  final Duration ttl;
  final Map<String, _CachedIdentity> _entries = <String, _CachedIdentity>{};

  Future<InboundIdentity> check(
    WispDevice sender,
    Future<InboundIdentity> Function(WispDevice sender) probe,
  ) async {
    final String key = '${sender.ip.trim()}|${sender.port}|'
        '${WispTls.normalizeFingerprint(sender.fingerprint)}';
    final _CachedIdentity? hit = _entries[key];
    final DateTime now = DateTime.now();
    if (hit != null && now.difference(hit.at) < ttl) return hit.value;
    final InboundIdentity value = await probe(sender);
    // 只缓存"有结论"的两种。连不上是瞬时状态（防火墙拦了回连、对方刚切到
    // 后台），缓存它等于把"下次能核对"也一起关掉。
    if (value.verdict == IdentityVerdict.verified ||
        value.verdict == IdentityVerdict.mismatch) {
      _entries[key] = _CachedIdentity(value, now);
      if (_entries.length > 32) {
        // 小表，满了先清最老的：这里存的是局域网内的几台设备，不追求 LRU。
        final List<String> keys = _entries.keys.toList();
        keys.sort((String a, String b) =>
            _entries[a]!.at.compareTo(_entries[b]!.at));
        _entries.remove(keys.first);
      }
    }
    return value;
  }

  void clear() => _entries.clear();
}

class _CachedIdentity {
  const _CachedIdentity(this.value, this.at);

  final InboundIdentity value;
  final DateTime at;
}
