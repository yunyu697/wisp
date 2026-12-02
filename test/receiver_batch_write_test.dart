// 端到端回归：大文件必须逐字节落盘。
//
// 接收端改成「攒 1MB 再写」之后，攒批边界是最容易出错的地方：少写一段、
// 多写一段、最后一块没交出去，都会得到大小不对或内容被悄悄截断的文件。
// 这条用例真的起 ReceiverService、真的走 TCP、真的落盘，再用 sha256 比对，
// 而不是只看「有没有报错」。
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/services/sender_service.dart';
import 'package:wisp/services/settings_service.dart';

class _BatchTask {
  const _BatchTask({required this.port, required this.path});

  final int port;
  final String path;
}

/// 发送端放在无绑定 isolate 里：flutter_test 的绑定会把 HttpClient 换成假桩。
Future<String?> _sendFile(_BatchTask task) {
  return Isolate.run(() async {
    final SenderService sender = SenderService(
      alias: 'BatchSender',
      fingerprint: 'batch-fp',
      deviceKind: 'desktop',
      port: task.port,
      secure: false,
    );
    final WispDevice peer = WispDevice(
      alias: 'BatchPeer',
      ip: '127.0.0.1',
      fingerprint: '',
      port: task.port,
      https: false,
    );
    final File source = File(task.path);
    final TransferSession session = TransferSession(
      id: 'batch-1',
      peerAlias: peer.alias,
      peerIp: peer.ip,
      direction: TransferDirection.outgoing,
      files: <TransferFile>[
        TransferFile(
          id: 'f1',
          name: source.uri.pathSegments.last,
          size: source.lengthSync(),
          path: task.path,
        ),
      ],
    );
    try {
      await sender.prepare(session, peer).timeout(const Duration(seconds: 20));
      await sender.uploadAll(session, peer).timeout(const Duration(seconds: 60));
      return null;
    } catch (e) {
      return '$e';
    }
  });
}

void main() {
  test('6MB 文件跨多个写盘批次后内容一致', () async {
    final Directory root = await Directory.systemTemp.createTemp('wisp-batch');
    addTearDown(() => root.delete(recursive: true));

    final Directory saveDir =
        await Directory('${root.path}${Platform.pathSeparator}inbox')
            .create(recursive: true);
    final String sep = Platform.pathSeparator;

    // 6MB：跨 6 个 1MB 批次，且末尾不满一批，顺手覆盖「最后一块也要交出去」。
    const int size = 6 * 1024 * 1024 + 12345;
    final List<int> block = List<int>.generate(8192, (int i) => (i * 31 + 7) % 256);
    final File payload = File('${root.path}${sep}big.bin');
    final IOSink sink = payload.openWrite();
    int written = 0;
    while (written < size) {
      final int remain = size - written;
      if (remain >= block.length) {
        sink.add(block);
        written += block.length;
      } else {
        sink.add(block.sublist(0, remain));
        written += remain;
      }
    }
    await sink.flush();
    await sink.close();
    expect(await payload.length(), size);
    final List<int> sourceBytes = await payload.readAsBytes();
    final String sourceDigest = sha256.convert(sourceBytes).toString();

    final List<String> logs = <String>[];
    final List<TransferSession> received = <TransferSession>[];
    final ReceiverService receiver = ReceiverService(
      settings: WispSettings(
        alias: 'BatchPeer',
        fingerprint: 'batch-fp',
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

    final String? sendError = await _sendFile(
      _BatchTask(port: receiver.boundPort!, path: payload.path),
    );
    expect(sendError, isNull,
        reason: '发送端报错：$sendError\n接收端日志：\n${logs.join('\n')}');

    for (int i = 0; i < 100 && received.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    expect(received, hasLength(1), reason: '接收端应回报 onFinished');
    expect(received.first.status, TransferStatus.completed,
        reason: logs.join('\n'));

    final File landed = File('${saveDir.path}${sep}big.bin');
    expect(await landed.exists(), isTrue,
        reason: '文件应落在 ${saveDir.path}，日志：\n${logs.join('\n')}');
    expect(await landed.length(), size, reason: '落盘大小必须与源文件一致');
    final String landedDigest =
        sha256.convert(await landed.readAsBytes()).toString();
    expect(landedDigest, sourceDigest, reason: '落盘内容必须逐字节一致');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
