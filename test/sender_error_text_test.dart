// 403 是协议里的"万能筐"：对方拒收、会话失效、token 不对、证书不符都回 403。
// 早先发送端只看状态码，于是"对方重启过一次"被说成"对方拒绝了你"——用户会
// 立刻去质问对方。这里锁住按 message 细分之后的文案。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/core/constants.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/sender_service.dart';

/// 一个只会回固定结果的假接收端。
class _FakePeer {
  _FakePeer(this.status, this.message);

  final int status;
  final String message;
  late HttpServer _server;

  int get port => _server.port;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((HttpRequest request) async {
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith(WispProtocol.prepareUploadPath) ||
          request.uri.path.endsWith('/prepare-upload')) {
        request.response.statusCode = 200;
        request.response.write(jsonEncode(<String, dynamic>{
          'sessionId': 'peer-session',
          'files': <String, dynamic>{'f1': 'peer-token'},
        }));
        await request.response.close();
        return;
      }
      request.response.statusCode = status;
      request.response.write(jsonEncode(<String, dynamic>{'message': message}));
      await request.response.close();
    });
  }

  Future<void> stop() => _server.close(force: true);
}

Future<String> _failureMessage(_FakePeer peer, File payload) async {
  final SenderService sender = SenderService(
    alias: 'MsgSender',
    fingerprint: 'msg-fp',
    deviceKind: 'desktop',
    port: 0,
    secure: false,
  );
  final WispDevice device = WispDevice(
    alias: 'MsgPeer',
    ip: '127.0.0.1',
    fingerprint: '',
    port: peer.port,
    https: false,
  );
  final TransferSession session = TransferSession(
    id: 'msg-1',
    peerAlias: device.alias,
    peerIp: device.ip,
    direction: TransferDirection.outgoing,
    files: <TransferFile>[
      TransferFile(
        id: 'f1',
        name: 'note.bin',
        size: await payload.length(),
        path: payload.path,
      ),
    ],
  );
  try {
    await sender.uploadAll(session, device);
    return '<没有失败>';
  } on SendFailure catch (e) {
    return e.message;
  }
}

void main() {
  late Directory root;
  late File payload;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wisp-msg');
    payload = File('${root.path}${Platform.pathSeparator}note.bin');
    await payload.writeAsBytes(List<int>.filled(4096, 3));
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('会话已失效的 403 不能说成「对方拒绝了你」', () async {
    final _FakePeer peer = _FakePeer(403, 'invalid session');
    await peer.start();
    addTearDown(peer.stop);

    final String message = await _failureMessage(peer, payload);
    expect(message, contains('重新发一次'),
        reason: '会话失效是可以自己解决的，文案必须给出这个动作，实际：$message');
    expect(message, isNot(contains('拒绝')),
        reason: '对方根本没点拒绝，说成拒绝会让用户去质问对方，实际：$message');
  });

  test('真的一点拒绝，仍然要说是拒绝', () async {
    final _FakePeer peer = _FakePeer(403, 'rejected');
    await peer.start();
    addTearDown(peer.stop);

    final String message = await _failureMessage(peer, payload);
    expect(message, contains('拒绝了这次传输'));
  });

  test('对方证书指纹不符要指向「重装过」，而不是含糊的拒绝', () async {
    final _FakePeer peer = _FakePeer(403, 'certificate mismatch');
    await peer.start();
    addTearDown(peer.stop);

    final String message = await _failureMessage(peer, payload);
    expect(message, contains('指纹'));
    expect(message, contains('重装'));
  });

  test('对方写盘失败要说存储/权限，别让用户反复重试网络', () async {
    final _FakePeer peer = _FakePeer(500, 'write failed');
    await peer.start();
    addTearDown(peer.stop);

    final String message = await _failureMessage(peer, payload);
    expect(message, anyOf(contains('存储'), contains('权限')));
  });

  group('原始网络异常不许直接甩给用户', () {
    String describe(Object error) => SenderService.describeFailure(error);

    test('连接被拒绝 → 指向「对方没在接收」', () {
      final SocketException e = SocketException(
        'Connection refused',
        osError: const OSError('Connection refused', 10061),
      );
      final String message = describe(e);
      expect(message, contains('没有在接收'));
      expect(message, isNot(contains('OS Error')));
      expect(message, isNot(contains('SocketException')));
    });

    test('Windows 的 1225 也是连接被拒绝', () {
      // Dart 在 Windows 上透出的是 Win32 码，不是 WSA 的 10061。
      final String message = describe(SocketException(
        'Connection refused',
        osError: const OSError('远程计算机拒绝网络连接。', 1225),
      ));
      expect(message, contains('没有在接收'),
          reason: 'Windows 上拒绝连接不能落到"网络层连不上对方"的兜底里，实际：$message');
    });

    test('连接超时 → 提到客户端隔离这一常见原因', () {
      final String message = describe(SocketException(
        'Connection timed out',
        osError: const OSError('Connection timed out', 10060),
      ));
      expect(message, contains('超时'));
      expect(message, contains('互访'));
    });

    test('没有路由 → 说清网段/隔离，而不是笼统的「网络错误」', () {
      final String message = describe(SocketException(
        'Network is unreachable',
        osError: const OSError('Network is unreachable', 10051),
      ));
      expect(message, anyOf(contains('路由'), contains('隔离')));
    });

    test('超时异常同样能翻成中文', () {
      expect(describe(TimeoutException('boom')), contains('超时'));
    });

    test('已经是 SendFailure 的文案原样透出，不要被二次包装', () {
      expect(describe(SendFailure('对方拒绝了这次传输')),
          '对方拒绝了这次传输');
    });
  });
}
