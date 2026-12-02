// 两台设备同时发同名文件（照片都叫 IMG_0001.jpg 是日常），接收端必须给它们
// 分到两个不同的落盘名。只看 `File.exists()` 不够：两份都还没落地时会查到
// "不存在"，于是拿到同一个名字互相覆盖——一方校验不过、目录里还留半截文件。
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

class _Task {
  const _Task({required this.port, required this.path, required this.alias});

  final int port;
  final String path;
  final String alias;
}

/// 每个发送端跑在独立 isolate 里：flutter_test 的绑定会把 HttpClient 换成
/// 假桩，只有独立 isolate 才是真的 dart:io。
Future<bool> _send(_Task task) {
  return Isolate.run(() async {
    final SenderService sender = SenderService(
      alias: task.alias,
      fingerprint: 'fp-${task.alias}',
      deviceKind: 'desktop',
      port: 0,
      secure: false,
    );
    final WispDevice peer = WispDevice(
      alias: 'ConcurrentPeer',
      ip: '127.0.0.1',
      fingerprint: '',
      port: task.port,
      https: false,
    );
    final File file = File(task.path);
    final TransferSession session = TransferSession(
      id: 'c-${task.alias}',
      peerAlias: peer.alias,
      peerIp: peer.ip,
      direction: TransferDirection.outgoing,
      files: <TransferFile>[
        TransferFile(
          id: 'f1',
          name: 'same.bin',
          size: await file.length(),
          path: task.path,
        ),
      ],
    );
    // 必须先 prepare 换到对端签发的 sessionId 与 token，否则上传会被 403 挡掉。
    await sender.prepare(session, peer);
    await sender.uploadAll(session, peer);
    return session.status == TransferStatus.completed;
  });
}

void main() {
  test('两台设备同时发同名文件：必须落成两个不同名字、内容各自正确', () async {
    final Directory root = await Directory.systemTemp.createTemp('wisp-conc');
    addTearDown(() => root.delete(recursive: true));
    final String sep = Platform.pathSeparator;
    final Directory saveDir =
        await Directory('${root.path}${sep}inbox').create(recursive: true);

    // 两个内容不同、但同名的源文件。
    final File a = File('${root.path}${sep}a${sep}same.bin');
    final File b = File('${root.path}${sep}b${sep}same.bin');
    await a.parent.create(recursive: true);
    await b.parent.create(recursive: true);
    await a.writeAsBytes(List<int>.filled(3 * 1024 * 1024, 1));
    await b.writeAsBytes(List<int>.filled(3 * 1024 * 1024, 2));

    final List<TransferSession> finished = <TransferSession>[];
    final ReceiverService receiver = ReceiverService(
      settings: WispSettings(
        alias: 'ConcurrentPeer',
        fingerprint: 'conc-fp',
        encryption: false,
        saveDirectory: saveDir.path,
        port: 0,
      ),
      onIncoming: (IncomingRequest request) async =>
          const ReceiveDecision.accept(),
      onProgress: (TransferSession session) {},
      onFinished: (TransferSession session) => finished.add(session),
      onLog: (String message) {},
      onMessage: (IncomingMessage message) {},
    );
    await receiver.start();
    addTearDown(receiver.stop);

    final List<bool> results = await Future.wait(<Future<bool>>[
      _send(_Task(port: receiver.boundPort!, path: a.path, alias: 'SenderA')),
      _send(_Task(port: receiver.boundPort!, path: b.path, alias: 'SenderB')),
    ]);
    expect(results, everyElement(isTrue), reason: '两端都应当传完');

    final List<File> landed = saveDir
        .listSync()
        .whereType<File>()
        .where((File f) => f.path.endsWith('.bin'))
        .toList();
    expect(landed, hasLength(2),
        reason: '同名文件必须落成两份，实际：${landed.map((File f) => f.uri.pathSegments.last).toList()}');

    final Set<String> names =
        landed.map((File f) => f.uri.pathSegments.last).toSet();
    expect(names, containsAll(<String>['same.bin', 'same (1).bin']));

    final Set<String> digests = landed
        .map((File f) => sha256.convert(f.readAsBytesSync()).toString())
        .toSet();
    final Set<String> expected = <String>{
      sha256.convert(a.readAsBytesSync()).toString(),
      sha256.convert(b.readAsBytesSync()).toString(),
    };
    expect(digests, expected, reason: '两份内容都必须完整，不能互相覆盖');

    expect(finished, hasLength(2));
    expect(finished.every((TransferSession s) => s.status == TransferStatus.completed),
        isTrue);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
