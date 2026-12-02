// 每收到一个 announce 都要回一次单播 register，而每次回都要新建 HttpClient
// 走一遍握手。没有节流时，一个每 200ms 广播一次的对端就能让本机每秒建几十个
// 客户端、反复握手，主 isolate 被拖住，正在传的文件跟着掉速。
import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/services/discovery_service.dart';
import 'package:wisp/services/settings_service.dart';

void main() {
  test('同一台设备 2 秒内只回一次 register，别的设备不受影响', () {
    final DiscoveryService discovery = DiscoveryService(
      settings: const WispSettings(alias: 'Throttle', fingerprint: 'throttle-fp'),
      onDevice: (_) {},
      onError: (_) {},
    );
    final DateTime t0 = DateTime(2026, 1, 1, 12);
    const String peer = '192.168.1.10';
    const String other = '192.168.1.11';

    expect(discovery.debugAllowReply(peer, t0), isTrue, reason: '第一包必须回');

    // 一秒钟内又来了 20 包：只可能被挡掉。
    for (int i = 1; i <= 20; i++) {
      expect(discovery.debugAllowReply(peer, t0.add(Duration(milliseconds: 50 * i))),
          isFalse,
          reason: '第 $i 包不该再触发一次握手');
    }

    // 另一台设备完全不受这台的影响。
    expect(discovery.debugAllowReply(other, t0.add(const Duration(milliseconds: 500))),
        isTrue);

    // 过了冷却期，恢复正常心跳。
    expect(discovery.debugAllowReply(peer, t0.add(const Duration(seconds: 3))), isTrue);
  });
}
