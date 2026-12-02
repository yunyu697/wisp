// 同一网段里两台设备同时发是常态。旧实现只有一个 incoming 槽位：
// 后到的请求直接把前一条顶掉，前一条的 Completer 永远不 resolve，
// 对端就一直卡在"正在连接"，本机却像什么都没发生。这里锁住排队语义。
import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/state/app_state.dart';

IncomingRequest _request(String alias, String file) {
  return IncomingRequest(
    sender: WispDevice(
      alias: alias,
      ip: '127.0.0.1',
      fingerprint: 'fp-$alias',
      port: 53317,
      https: false,
    ),
    files: <TransferFile>[TransferFile(id: 'f1', name: file, size: 1024)],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('两台设备同时发：先到的先问，后到的不许被顶掉', () async {
    final AppState state = AppState();
    addTearDown(state.dispose);

    final IncomingRequest first = _request('PhoneA', 'a.bin');
    final IncomingRequest second = _request('PhoneB', 'b.bin');

    state.handleIncomingRequest(first);
    state.handleIncomingRequest(second);

    expect(state.incoming, same(first), reason: '弹层应该先问先到的那台');
    expect(state.incomingQueueLength, 2, reason: '第二条必须排队，不能丢');
    expect(second.isResolved, isFalse);
    expect(first.isResolved, isFalse);

    state.acceptIncoming();
    expect(first.isResolved, isTrue, reason: '第一条必须被 resolve，否则对端永远卡住');
    expect((await first.decision).rejected, isFalse);
    expect(state.incoming, same(second), reason: '第一条处理完，第二条要自动顶上来');

    state.rejectIncoming();
    expect(second.isResolved, isTrue);
    expect((await second.decision).rejected, isTrue);
    expect(state.incoming, isNull);
    expect(state.incomingQueueLength, 0);
  });

  test('队列空时点接受/拒绝不会炸，也不会误 resolve 别的东西', () async {
    final AppState state = AppState();
    addTearDown(state.dispose);

    state.acceptIncoming();
    state.rejectIncoming();
    expect(state.incoming, isNull);
    expect(state.incomingQueueLength, 0);
  });
}
