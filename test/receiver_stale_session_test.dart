// 对端只 prepare 不上传（断网、被杀、切 WiFi）时留下的僵死会话必须被清掉。
// 老版本里这些会话只会等应用重启才消失：_sessions 与 _tokenIndex 单调变大，
// 界面上还挂着一条永远不动的传输——典型的"越用越怪"。
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/services/sender_service.dart';
import 'package:wisp/services/settings_service.dart';

class _PrepareOnly {
  const _PrepareOnly({required this.port, required this.path});

  final int port;
  final String path;
}

/// 只做 prepare-upload，拿到 token 就停手——模拟对端准备完就消失。
Future<(String, String)> _prepareOnly(_PrepareOnly task) {
  return Isolate.run(() async {
    final SenderService sender = SenderService(
      alias: 'GhostSender',
      fingerprint: 'ghost-fp',
      deviceKind: 'desktop',
      port: 0,
      secure: false,
    );
    final WispDevice peer = WispDevice(
      alias: 'GhostPeer',
      ip: '127.0.0.1',
      fingerprint: '',
      port: task.port,
      https: false,
    );
    final TransferSession session = TransferSession(
      id: 'ghost-1',
      peerAlias: peer.alias,
      peerIp: peer.ip,
      direction: TransferDirection.outgoing,
      files: <TransferFile>[
        TransferFile(
          id: 'f1',
          name: 'ghost.bin',
          size: await File(task.path).length(),
          path: task.path,
        ),
      ],
    );
    await sender.prepare(session, peer);
    return (session.remoteSessionId ?? '', session.tokens['f1'] ?? '');
  });
}

void main() {
  test('只 prepare 不上传的会话，连续三轮无进展后必须清掉并落定失败', () async {
    final Directory root = await Directory.systemTemp.createTemp('wisp-ghost');
    addTearDown(() => root.delete(recursive: true));
    final Directory saveDir =
        await Directory('${root.path}${Platform.pathSeparator}inbox')
            .create(recursive: true);
    final File payload = File('${root.path}${Platform.pathSeparator}ghost.bin');
    await payload.writeAsBytes(List<int>.filled(2048, 1));

    final List<String> logs = <String>[];
    final List<TransferSession> finished = <TransferSession>[];
    final ReceiverService receiver = ReceiverService(
      settings: WispSettings(
        alias: 'GhostPeer',
        fingerprint: 'ghost-fp',
        encryption: false,
        saveDirectory: saveDir.path,
        port: 0,
      ),
      onIncoming: (IncomingRequest request) async =>
          const ReceiveDecision.accept(),
      onProgress: (TransferSession session) {},
      onFinished: (TransferSession session) => finished.add(session),
      onLog: (String message) => logs.add(message),
      onMessage: (IncomingMessage message) {},
    );
    await receiver.start();
    addTearDown(receiver.stop);

    final (String sessionId, String token) = await _prepareOnly(
      _PrepareOnly(port: receiver.boundPort!, path: payload.path),
    );
    expect(sessionId, isNotEmpty, reason: 'prepare 应当拿到会话号');

    // 前两轮还不该动手：万一对端只是慢。
    receiver.debugSweepStaleSessions();
    receiver.debugSweepStaleSessions();
    expect(finished, isEmpty, reason: '两轮只有约 2 分钟，慢设备可能还在准备');

    receiver.debugSweepStaleSessions();
    expect(finished, hasLength(1), reason: '第三轮必须判死，否则会话永远挂着');
    expect(finished.first.status, TransferStatus.failed);
    expect(finished.first.error, contains('没有任何进展'));

    // 会话已经不在表里：拿旧 token 再传应当被 403 挡掉，而不是写进一个死会话。
    final _FakeUploader uploader = _FakeUploader();
    final int status = await uploader.send(
      port: receiver.boundPort!,
      sessionId: sessionId,
      token: token,
    );
    expect(status, 403, reason: '会话清掉后旧 token 必须失效');
    expect(logs.where((String l) => l.contains('僵死会话')), isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));
}

class _FakeUploader {
  Future<int> send({
    required int port,
    required String sessionId,
    required String token,
  }) async {
    final HttpClient client = HttpClient();
    try {
      final Uri uri = Uri.parse('http://127.0.0.1:$port/api/localsend/v2/upload')
          .replace(queryParameters: <String, String>{
        'sessionId': sessionId,
        'fileId': 'f1',
        'token': token,
      });
      final HttpClientRequest request = await client.postUrl(uri);
      request.headers.contentType = ContentType.binary;
      request.add(List<int>.filled(64, 7));
      final HttpClientResponse response = await request.close();
      final int code = response.statusCode;
      await response.drain<void>();
      return code;
    } finally {
      client.close(force: true);
    }
  }
}
