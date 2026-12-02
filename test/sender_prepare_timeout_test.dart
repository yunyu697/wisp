// 对方弹窗没人点、手机锁屏、应用被系统压到后台时，/prepare-upload 的响应
// 可以永远不来。以前这里没有任何超时，发送方就永远停在"等待对方接收"：
// 用户既不知道发生了什么，也不知道该不该重试——比直接报错更糟。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/sender_service.dart';

/// 只收请求、永不回应的假接收端：模拟"对方压根没点接收"。
class _SilentPeer {
  late HttpServer _server;

  int get port => _server.port;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((HttpRequest request) {
      // 刻意 drain 完就不管：响应永不发出。
      request.drain<void>();
    });
  }

  Future<void> stop() => _server.close(force: true);
}

SenderService _sender() => SenderService(
      alias: 'WaitSender',
      fingerprint: 'wait-fp',
      deviceKind: 'desktop',
      port: 0,
      secure: false,
    );

void main() {
  test('对方不确认接收时必须自己收手，并说清「没确认」而不是含糊的网络错误', () async {
    final _SilentPeer peer = _SilentPeer();
    await peer.start();
    addTearDown(peer.stop);

    final Directory root = await Directory.systemTemp.createTemp('wisp-wait');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final File payload = File('${root.path}${Platform.pathSeparator}wait.bin');
    await payload.writeAsBytes(List<int>.filled(2048, 7));

    final WispDevice device = WispDevice(
      alias: 'SilentPeer',
      ip: '127.0.0.1',
      fingerprint: '',
      port: peer.port,
      https: false,
    );
    final TransferSession session = TransferSession(
      id: 'wait-1',
      peerAlias: device.alias,
      peerIp: device.ip,
      direction: TransferDirection.outgoing,
      files: <TransferFile>[
        TransferFile(
          id: 'f1',
          name: 'wait.bin',
          size: await payload.length(),
          path: payload.path,
        ),
      ],
    );

    final Stopwatch watch = Stopwatch()..start();
    Object? caught;
    try {
      // 真实默认值是 180 秒，测试里压到 400ms 验证同一条路径。
      await _sender().prepare(
        session,
        device,
        decisionTimeout: const Duration(milliseconds: 400),
      );
    } catch (e) {
      caught = e;
    }
    watch.stop();

    expect(caught, isA<SendFailure>(),
        reason: '不确认接收必须以发送失败收尾，实际：$caught');
    final String message = (caught! as SendFailure).message;
    expect(message, contains('没确认接收'),
        reason: '必须点明是"没人确认"，否则用户会去查网络，实际：$message');
    expect(message, contains('打开 Wisp'),
        reason: '文案要给一个能照做的动作，实际：$message');
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)),
        reason: '超时必须真的生效，不能继续挂着');
  });
}
