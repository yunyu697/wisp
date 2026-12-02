// 反复启停接收服务（改端口、切换加密、托盘里停掉再开）之后还能不能正常监听。
// 绑不上端口时 start() 只会写一行日志就静默返回，用户体验就是"点了几次以后
// 再也收不到东西了"——这类退化只能靠反复启停压出来。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/services/settings_service.dart';

Future<int> _freePort() async {
  final ServerSocket probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final int port = probe.port;
  await probe.close();
  return port;
}

Future<int> _infoStatus(int port) async {
  final HttpClient client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5);
  try {
    final HttpClientRequest request =
        await client.getUrl(Uri.parse('http://127.0.0.1:$port/api/localsend/v2/info'));
    final HttpClientResponse response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  } finally {
    client.close(force: true);
  }
}

void main() {
  test('同一个端口连续启停 10 次，每次都要真的能应答', () async {
    final Directory root = await Directory.systemTemp.createTemp('wisp-restart');
    addTearDown(() => root.delete(recursive: true));
    final int port = await _freePort();

    final List<String> logs = <String>[];
    final ReceiverService receiver = ReceiverService(
      settings: WispSettings(
        alias: 'RestartPeer',
        fingerprint: 'restart-fp',
        encryption: false,
        saveDirectory: root.path,
        port: port,
      ),
      onIncoming: (IncomingRequest request) async =>
          const ReceiveDecision.accept(),
      onProgress: (TransferSession session) {},
      onFinished: (TransferSession session) {},
      onLog: (String message) => logs.add(message),
      onMessage: (IncomingMessage message) {},
    );
    addTearDown(receiver.stop);

    for (int i = 1; i <= 10; i++) {
      await receiver.start();
      expect(receiver.isRunning, isTrue, reason: '第 $i 次启动后应当处于运行态');
      expect(await _infoStatus(port), 200,
          reason: '第 $i 次启动后 /info 必须能应答\n日志：\n${logs.join('\n')}');
      await receiver.stop();
      expect(receiver.isRunning, isFalse, reason: '第 $i 次停止后不该还占着端口');
    }

    expect(logs.where((String l) => l.contains('启动失败')), isEmpty,
        reason: '反复启停不该出现绑定失败：\n${logs.join('\n')}');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
