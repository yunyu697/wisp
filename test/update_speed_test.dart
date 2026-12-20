// 线路测速（2.11.0）。
//
// 守的是三件容易糊在一起的事：
// * 「测到数字」「超时」「连不上」是三种结论，不能都写成 0 ms 或空白；
// * 测速只量首包——响应头到手就停表并断开，不把整份清单读下来；
// * 结论有缓存，但缓存可以被「重测」冲掉。
//
// 这里必须跑真 socket：flutter_test 的假 HttpClient 对任何地址都回 400，
// 那样连「通了没有」都分不出来，等于什么都没测。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/services/update_service.dart';

/// 一个只回响应头的本地服务端：记录被敲了几次，用来验证缓存。
class _ProbeServer {
  _ProbeServer(this.server) {
    server.listen((HttpRequest request) async {
      hits++;
      // 立刻回一个 206：测速只看首包时间，不看正文。
      request.response.statusCode = HttpStatus.partialContent;
      request.response.headers.contentLength = 0;
      await request.response.close();
    });
  }

  final HttpServer server;
  int hits = 0;

  int get port => server.port;

  WispUpdateSourceOption get source => WispUpdateSourceOption(
        label: 'local',
        prefix: 'http://127.0.0.1:$port/',
      );

  static Future<_ProbeServer> start() async =>
      _ProbeServer(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
}

void main() {
  setUp(WispSourceProbe.forget);
  tearDown(WispSourceProbe.forget);

  group('测速结论的写法', () {
    test('测到数字就写毫秒；三种没测通各写各的原因', () {
      expect(const WispSourceSpeed(null, WispSpeedVerdict.ok, 96).label, '96 ms');
      expect(const WispSourceSpeed(null, WispSpeedVerdict.ok, 1280).label,
          '1280 ms');
      expect(const WispSourceSpeed.pending(null).label, '测速中');
      expect(
          const WispSourceSpeed(null, WispSpeedVerdict.timeout).label, '超时');
      expect(const WispSourceSpeed(null, WispSpeedVerdict.failed).label, '连不上');
    });

    test('只有 ok 算测通，其余都不是', () {
      expect(const WispSourceSpeed(null, WispSpeedVerdict.ok, 1).isOk, isTrue);
      expect(const WispSourceSpeed.pending(null).isOk, isFalse);
      expect(const WispSourceSpeed(null, WispSpeedVerdict.timeout).isOk, isFalse);
      expect(const WispSourceSpeed(null, WispSpeedVerdict.failed).isOk, isFalse);
    });
  });

  group('真链路测速', () {
    test('能连通：拿到毫秒数，结论进缓存后不再重复敲', () async {
      final _ProbeServer peer = await _ProbeServer.start();
      addTearDown(() => peer.server.close(force: true));

      final WispSourceSpeed first = await WispSourceProbe.measureOne(peer.source);
      expect(first.verdict, WispSpeedVerdict.ok);
      expect(first.ms, isNotNull);
      expect(first.ms! >= 0, isTrue);
      expect(peer.hits, 1);

      // 单条测速不写缓存；measure() 才落表，所以这一次是真测。
      final Map<String?, WispSourceSpeed> measured = await WispSourceProbe.measure(
        sources: <WispUpdateSourceOption>[peer.source],
      );
      expect(measured[peer.source.prefix]!.isOk, isTrue);
      expect(WispSourceProbe.isFresh, isTrue);
      expect(peer.hits, 2);

      // 缓存命中：再测一次不会多敲一次。
      await WispSourceProbe.measure(
        sources: <WispUpdateSourceOption>[peer.source],
      );
      expect(peer.hits, 2);
    });

    test('force 会绕开缓存，重测就是真的又敲一次', () async {
      final _ProbeServer peer = await _ProbeServer.start();
      addTearDown(() => peer.server.close(force: true));

      await WispSourceProbe.measure(sources: <WispUpdateSourceOption>[peer.source]);
      await WispSourceProbe.measure(
        sources: <WispUpdateSourceOption>[peer.source],
        force: true,
      );
      expect(peer.hits, 2);
    });

    test('端口关门算「连不上」，不能算 0 ms', () async {
      final _ProbeServer peer = await _ProbeServer.start();
      final int deadPort = peer.port;
      await peer.server.close(force: true);

      final WispSourceSpeed speed = await WispSourceProbe.measureOne(
        WispUpdateSourceOption(
          label: 'dead',
          prefix: 'http://127.0.0.1:$deadPort/',
        ),
      );
      expect(speed.isOk, isFalse);
      expect(speed.ms, isNull);
      expect(speed.label, isNot(contains('ms')));
    });
  });
}
