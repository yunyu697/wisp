// 入站身份：回连核对证书（2.10.0）。
//
// 这一组守的是一句承诺：「接收端现在能验证发送方说的就是它」。
// 承诺靠的是回连——拿对方声明的指纹，回头连一次它的 info，比那边端上
// 摆出来的证书哈希。所以用例必须跑真 socket、真 TLS 握手，
// flutter_test 的假 HttpClient（只回 400）在这里等于什么都没测。
//
// 另外三条同样重要：
// * 对不上必须**拒**，而且拒的理由要能和"连不上"分开；
// * 连不上必须**放行**但标成未核对，不能把"不知道"写成"通过"；
// * 明文/老版本随机串没有可比的，不许假装比过。
import 'dart:convert';
import 'dart:io';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/core/constants.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/services/inbound_identity.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/services/settings_service.dart';
import 'package:wisp/services/trust_store.dart';

/// 一张现场生成的自签证书 + 它的紧凑指纹（= 协议里的 fingerprint 形状）。
class _Cert {
  _Cert(this.pem, this.key, this.fingerprint);

  final String pem;
  final String key;
  final String fingerprint;

  static Future<_Cert> make() async {
    final AsymmetricKeyPair pair = CryptoUtils.generateRSAKeyPair();
    final RSAPrivateKey priv = pair.privateKey as RSAPrivateKey;
    final RSAPublicKey pub = pair.publicKey as RSAPublicKey;
    final String csr = X509Utils.generateRsaCsrPem(
      <String, String>{'CN': 'Wisp Test', 'O': 'Wisp'},
      priv,
      pub,
      san: <String>['localhost', '127.0.0.1'],
    );
    final String cert = X509Utils.generateSelfSignedCertificate(
      priv,
      csr,
      30,
      sans: <String>['localhost', '127.0.0.1'],
    );
    final String key = CryptoUtils.encodeRSAPrivateKeyToPem(priv);
    final String body = cert
        .split(RegExp(r'\r?\n'))
        .map((String l) => l.trim())
        .where((String l) => !l.startsWith('-----') && l.isNotEmpty)
        .join();
    final String fp = sha256.convert(base64Decode(body)).toString().toLowerCase();
    return _Cert(cert, key, fp);
  }
}

/// 一台真的在应答 info 的对端。
class _PeerServer {
  _PeerServer(this.server, this.cert);

  final HttpServer server;
  final _Cert cert;

  int get port => server.port;

  static Future<_PeerServer> start(_Cert cert) async {
    final SecurityContext ctx = SecurityContext(withTrustedRoots: false)
      ..useCertificateChainBytes(utf8.encode(cert.pem))
      ..usePrivateKeyBytes(utf8.encode(cert.key));
    final HttpServer server =
        await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, ctx);
    server.listen((HttpRequest req) {
      req.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(<String, dynamic>{'alias': 'peer', 'version': '2.2'}));
      req.response.close();
    });
    return _PeerServer(server, cert);
  }

  Future<void> stop() => server.close(force: true);
}

WispDevice _sender({required String fp, int port = 53317, bool https = true}) =>
    WispDevice(
      alias: 'MacBook',
      ip: '127.0.0.1',
      fingerprint: fp,
      port: port,
      https: https,
      kind: DeviceKind.desktop,
    );

/// 找一个"确实没人监听"的端口：先绑再放，端口短时间内不会被别人抢走。
Future<int> _closedPort() async {
  final ServerSocket probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final int port = probe.port;
  await probe.close();
  return port;
}

void main() {
  group('回连核对', () {
    test('证书哈希与声明一致：verified，可以继续收', () async {
      final _Cert cert = await _Cert.make();
      final _PeerServer peer = await _PeerServer.start(cert);
      addTearDown(peer.stop);

      final InboundIdentity id = await const InboundIdentityProbe()
          .verify(_sender(fp: cert.fingerprint, port: peer.port));

      expect(id.verdict, IdentityVerdict.verified);
      expect(id.basis, IdentityBasis.matched);
      expect(id.allowsTransfer, isTrue);
      expect(id.isVerified, isTrue);
      expect(id.badge, '已核对');
      expect(id.actual, cert.fingerprint);
      // 弹层上那行字必须说"核对过"，不能只是"看起来没问题"。
      expect(id.summary, contains('已核对'));
    });

    test('地址上的证书不是它声明的指纹：mismatch，必须拒', () async {
      final _Cert mine = await _Cert.make();
      final _Cert other = await _Cert.make();
      final _PeerServer peer = await _PeerServer.start(mine);
      addTearDown(peer.stop);

      // 声明的是另一张证书的指纹——正是"有人拿别人的指纹冒充"的样子。
      final InboundIdentity id = await const InboundIdentityProbe()
          .verify(_sender(fp: other.fingerprint, port: peer.port));

      expect(id.verdict, IdentityVerdict.mismatch);
      expect(id.basis, IdentityBasis.certMismatch);
      expect(id.allowsTransfer, isFalse);
      expect(id.actual, mine.fingerprint);
      expect(id.badge, '冒充');
    });

    test('连不上：unreachable，放行但标成未核对', () async {
      final int port = await _closedPort();
      final InboundIdentity id = await const InboundIdentityProbe(
        timeout: Duration(milliseconds: 400),
      ).verify(_sender(fp: 'a' * 64, port: port));

      expect(id.verdict, IdentityVerdict.unreachable);
      expect(id.basis, IdentityBasis.noAnswer);
      // 关键：不能因为没核对成就不让人收东西。
      expect(id.allowsTransfer, isTrue);
      expect(id.isVerified, isFalse);
      expect(id.badge, '未核对');
    });

    test('明文连接与老版本随机串：没有可比的，标 unchecked', () async {
      final InboundIdentity plain = await const InboundIdentityProbe()
          .verify(_sender(fp: 'a' * 64, https: false));
      expect(plain.verdict, IdentityVerdict.unchecked);
      expect(plain.basis, IdentityBasis.plainHttp);
      expect(plain.badge, '无证书');

      final InboundIdentity old = await const InboundIdentityProbe()
          .verify(_sender(fp: '0123456789abcdef0123456789abcdef'));
      expect(old.verdict, IdentityVerdict.unchecked);
      expect(old.basis, IdentityBasis.notAFingerprint);

      final InboundIdentity broadcast = await const InboundIdentityProbe()
          .verify(WispDevice(alias: 'x', ip: '0.0.0.0', fingerprint: 'a' * 64));
      expect(broadcast.verdict, IdentityVerdict.unchecked);
      expect(broadcast.basis, IdentityBasis.badAddress);
    });

    test('同一台设备连发几条：核对一次就够，连不上不缓存', () async {
      final _Cert cert = await _Cert.make();
      final _PeerServer peer = await _PeerServer.start(cert);
      addTearDown(peer.stop);

      int calls = 0;
      final IdentityCache cache = IdentityCache();
      final WispDevice sender = _sender(fp: cert.fingerprint, port: peer.port);

      final InboundIdentity first = await cache.check(sender, (WispDevice s) {
        calls++;
        return const InboundIdentityProbe().verify(s);
      });
      final InboundIdentity second = await cache.check(sender, (WispDevice s) {
        calls++;
        return const InboundIdentityProbe().verify(s);
      });
      expect(first.verdict, IdentityVerdict.verified);
      expect(second.verdict, IdentityVerdict.verified);
      expect(calls, 1);

      // 换了证书的声明 → 换 key → 必须重新核对（这正是要防的那件事）。
      final InboundIdentity changed = await cache.check(
        _sender(fp: 'b' * 64, port: peer.port),
        (WispDevice s) {
          calls++;
          return const InboundIdentityProbe().verify(s);
        },
      );
      expect(changed.verdict, IdentityVerdict.mismatch);
      expect(calls, 2);

      final int closed = await _closedPort();
      int unreachableCalls = 0;
      final IdentityCache cache2 = IdentityCache();
      for (int i = 0; i < 2; i++) {
        await cache2.check(_sender(fp: 'c' * 64, port: closed), (WispDevice s) {
          unreachableCalls++;
          return const InboundIdentityProbe(timeout: Duration(milliseconds: 300))
              .verify(s);
        });
      }
      expect(unreachableCalls, 2);
    });
  });

  group('接收端接线', () {
    Future<ReceiverService> startReceiver({
      required Future<InboundIdentity> Function(WispDevice) probe,
      TrustCheck Function(WispDevice, String)? trust,
      required void Function(String) log,
    }) async {
      final Directory dir =
          await Directory.systemTemp.createTemp('wisp-inbound');
      final ReceiverService receiver = ReceiverService(
        settings: WispSettings(
          alias: '本机',
          fingerprint: 'f' * 64,
          encryption: false,
          saveDirectory: dir.path,
          receivePolicy: ReceivePolicy.ask,
          // 端口交给系统挑：53317 可能正被本机装着的 Wisp 占着。
          port: 0,
        ),
        onIncoming: (IncomingRequest r) => r.decision,
        onProgress: (Object _) {},
        onFinished: (Object _) {},
        onLog: log,
        onMessage: (Object _) {},
        onTrustCheck: trust,
        identityProbe: _StubProbe(probe),
      );
      await receiver.start();
      addTearDown(() async {
        await receiver.dispose();
        await dir.delete(recursive: true);
      });
      return receiver;
    }

    test('回连判定为冒充：prepare 直接 403，一条会话都不建', () async {
      final List<String> logs = <String>[];
      final ReceiverService receiver = await startReceiver(
        probe: (WispDevice _) async => InboundIdentity(
          verdict: IdentityVerdict.mismatch,
          basis: IdentityBasis.certMismatch,
          declared: 'a' * 64,
          actual: 'b' * 64,
        ),
        log: logs.add,
      );

      final Map<String, dynamic> body = <String, dynamic>{
        'info': <String, dynamic>{
          'alias': '冒名者',
          'version': '2.2',
          'deviceModel': 'desktop',
          'deviceType': 'desktop',
          'fingerprint': 'a' * 64,
          'port': 53317,
          'protocol': 'http',
          'download': false,
        },
        'files': <String, dynamic>{
          'f1': <String, dynamic>{
            'id': 'f1',
            'fileName': 'x.bin',
            'size': 10,
            'fileType': 'application/octet-stream',
          },
        },
      };
      final HttpClient client = HttpClient();
      final HttpClientRequest req = await client.postUrl(Uri.parse(
          'http://127.0.0.1:${receiver.boundPort}${WispProtocol.prepareUploadPath}'));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
      final HttpClientResponse res = await req.close();
      expect(res.statusCode, 403);
      final String text = await utf8.decoder.bind(res).join();
      expect(text, contains('identity mismatch'));
      expect(logs.any((String l) => l.contains('不是它声明的指纹')), isTrue);
      client.close(force: true);
    });

    test('回连判定为未核对：照收，但结论带进弹层', () async {
      final List<String> logs = <String>[];
      IncomingRequest? seen;
      final Directory dir =
          await Directory.systemTemp.createTemp('wisp-inbound2');
      final ReceiverService receiver = ReceiverService(
        settings: WispSettings(
          alias: '本机',
          fingerprint: 'f' * 64,
          encryption: false,
          saveDirectory: dir.path,
          receivePolicy: ReceivePolicy.ask,
          port: 0,
        ),
        onIncoming: (IncomingRequest r) {
          seen = r;
          return r.decision;
        },
        onProgress: (Object _) {},
        onFinished: (Object _) {},
        onLog: logs.add,
        onMessage: (Object _) {},
        onTrustCheck: (WispDevice s, String declared) => TrustCheck(
          TrustVerdict.changed,
          pinned: PinnedPeer(
            alias: '笔电',
            ip: '127.0.0.1',
            fingerprint: 'c' * 64,
            pinnedAtMs: 0,
          ),
        ),
        identityProbe: _StubProbe((WispDevice _) async => InboundIdentity(
              verdict: IdentityVerdict.unreachable,
              basis: IdentityBasis.noAnswer,
              declared: 'a' * 64,
            )),
      );
      await receiver.start();
      addTearDown(() async {
        await receiver.dispose();
        await dir.delete(recursive: true);
      });

      final HttpClient client = HttpClient();
      final HttpClientRequest req = await client.postUrl(Uri.parse(
          'http://127.0.0.1:${receiver.boundPort}${WispProtocol.prepareUploadPath}'));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(<String, dynamic>{
        'info': <String, dynamic>{
          'alias': '笔电',
          'version': '2.2',
          'deviceModel': 'desktop',
          'deviceType': 'desktop',
          'fingerprint': 'a' * 64,
          'port': 53317,
          'protocol': 'http',
          'download': false,
        },
        'files': <String, dynamic>{
          'f1': <String, dynamic>{
            'id': 'f1',
            'fileName': 'x.bin',
            'size': 10,
            'fileType': 'application/octet-stream',
          },
        },
      }));
      final Future<HttpClientResponse> pending = req.close();

      // 弹层把结论带上了：没核对 + 换了证书。
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(seen, isNotNull);
      expect(seen!.identity.verdict, IdentityVerdict.unreachable);
      expect(seen!.identityChanged, isTrue);

      seen!.resolve(const ReceiveDecision.reject());
      final HttpClientResponse res = await pending;
      expect(res.statusCode, 403);
      client.close(force: true);
    });
  });
}

/// 把"回连"这件事换成可控结论：接收端接线用例不该再开真 socket。
class _StubProbe implements InboundIdentityProbe {
  _StubProbe(this._impl);

  final Future<InboundIdentity> Function(WispDevice sender) _impl;

  @override
  Duration get timeout => const Duration(milliseconds: 10);

  @override
  Future<InboundIdentity> verify(WispDevice sender) => _impl(sender);
}
