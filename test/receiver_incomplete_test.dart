// 端到端回归：对端半路断开，接收端不能把半截文件当成功留下。
//
// 触发条件很现实：手机锁屏、切 WiFi、应用被系统杀掉，都会让 TCP 连接在
// 数据传输中途结束。HTTP 流在这种情况里是「正常结束」的，如果只靠对端声明
// 的 sha256 校验，不带哈希的老客户端就会得到一个静默截断的文件。
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/core/constants.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/services/sender_service.dart';
import 'package:wisp/services/settings_service.dart';

class _AbortTask {
  const _AbortTask({
    required this.port,
    required this.path,
    required this.declaredSize,
    required this.sendBytes,
  });

  final int port;
  final String path;
  final int declaredSize;
  final int sendBytes;
}

/// 返回 (HTTP 状态码, 错误信息)。
Future<(int, String?)> _sendTruncated(_AbortTask task) {
  return Isolate.run(() async {
    final SenderService sender = SenderService(
      alias: 'AbortSender',
      fingerprint: 'abort-fp',
      deviceKind: 'desktop',
      port: task.port,
      secure: false,
    );
    final WispDevice peer = WispDevice(
      alias: 'AbortPeer',
      ip: '127.0.0.1',
      fingerprint: '',
      port: task.port,
      https: false,
    );
    final TransferSession session = TransferSession(
      id: 'abort-1',
      peerAlias: peer.alias,
      peerIp: peer.ip,
      direction: TransferDirection.outgoing,
      files: <TransferFile>[
        TransferFile(
          id: 'f1',
          name: 'half.bin',
          // 声明 1MB，实际只发一部分：正是「对端中途死掉」的形态。
          size: task.declaredSize,
          path: task.path,
        ),
      ],
    );
    try {
      await sender.prepare(session, peer).timeout(const Duration(seconds: 20));
      final String sid = session.remoteSessionId ?? session.id;
      final String token = session.tokens['f1'] ?? '';
      final HttpClient client = HttpClient();
      final Uri uri = Uri.parse(
              'http://127.0.0.1:${task.port}${WispProtocol.uploadPath}')
          .replace(queryParameters: <String, String>{
        'sessionId': sid,
        'fileId': 'f1',
        'token': token,
      });
      final HttpClientRequest request = await client.postUrl(uri);
      request.headers.contentType = ContentType.binary;
      // 不设 contentLength：走 chunked，才能"只发一部分就结束"。
      request.add(List<int>.filled(task.sendBytes, 9));
      // 必须把响应读回来，否则发送方法会挂住。对端在判定失败后会直接断开，
      // 读 body 可能抛错，但状态码此时已经拿到了，以状态码为准。
      int status;
      try {
        final HttpClientResponse response = await request.close();
        status = response.statusCode;
        try {
          await response.drain<void>();
        } catch (_) {}
      } catch (e) {
        client.close(force: true);
        return (-1, 'close() 失败：$e');
      }
      client.close(force: true);
      return (status, null);
    } catch (e) {
      return (-1, '$e');
    }
  });
}

void main() {
  test('只发出一半就断开：半截文件必须删掉、会话必须落定为失败', () async {
    final Directory root = await Directory.systemTemp.createTemp('wisp-abort');
    addTearDown(() => root.delete(recursive: true));
    final Directory saveDir =
        await Directory('${root.path}${Platform.pathSeparator}inbox')
            .create(recursive: true);
    final String sep = Platform.pathSeparator;

    const int declaredSize = 1024 * 1024;
    final File payload = File('${root.path}${sep}half.bin');
    await payload.writeAsBytes(List<int>.filled(declaredSize, 7));

    final List<String> logs = <String>[];
    final List<TransferSession> received = <TransferSession>[];
    final ReceiverService receiver = ReceiverService(
      settings: WispSettings(
        alias: 'AbortPeer',
        fingerprint: 'abort-fp',
        encryption: false,
        saveDirectory: saveDir.path,
        port: 0,
      ),
      onIncoming: (IncomingRequest request) async =>
          const ReceiveDecision.accept(),
      onProgress: (TransferSession session) {},
      onFinished: (TransferSession session) => received.add(session),
      onLog: (String message) => logs.add(message),
      onMessage: (IncomingMessage message) {},
    );
    await receiver.start();
    addTearDown(receiver.stop);

    final (int status, String? error) = await _sendTruncated(_AbortTask(
      port: receiver.boundPort!,
      path: payload.path,
      declaredSize: declaredSize,
      sendBytes: 96 * 1024,
    ));
    expect(error, isNull, reason: '本机发送侧出错：$error');
    expect(status, 400,
        reason: '长度不够必须回 400，实际 $status\n接收端日志：\n${logs.join('\n')}');

    for (int i = 0; i < 50 && received.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(received, hasLength(1), reason: '失败也必须回报 onFinished，否则界面永远停在传输中');
    expect(received.first.status, TransferStatus.failed);
    expect(await File('${saveDir.path}${sep}half.bin').exists(), isFalse,
        reason: '半截文件不能留在下载目录里');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
