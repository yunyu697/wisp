import 'dart:io';
import 'dart:ui' show Offset, Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/models/device.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/drop_targets.dart';
import 'package:wisp/state/app_state.dart';

/// 文件拖到"某台设备"上（会话行 / 联系人卡）：应该打开它的会话并直接发。
///
/// 这条链路没有经过 Flutter 的手势系统，靠 [WispDropTargets] 按松手坐标命中，
/// 所以测试也只能从"坐标 → 命中 → 发送"这条真实路径进。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    WispDropTargets.reset();
  });
  tearDown(() => WispDropTargets.reset());

  File tempFile(String name) => File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}$name',
      )..writeAsStringSync('hello');

  test('落在设备行上：打开它的会话并直接发，不动待发清单', () async {
    final AppState state = AppState();
    final WispDevice device = WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.42',
      fingerprint: 'c' * 64,
      kind: DeviceKind.desktop,
    );
    state.acceptDeviceForTest(device);
    WispDropTargets.register(
      Object(),
      device.key,
      () => Rect.fromLTWH(20, 100, 320, 68),
    );

    final File file = tempFile('wisp_drop_onto.txt');
    int sends = 0;
    WispDevice? sentTo;

    // 松手点在那一行内部（逻辑坐标）。
    await state.addDroppedPaths(
      <String>[file.path],
      dropPoint: const Offset(120, 120),
      sendOverride: (WispDevice target, List<TransferFile> files) async {
        sends++;
        sentTo = target;
        return null;
      },
    );
    await Future<void>.delayed(Duration.zero);

    expect(sends, 1);
    expect(sentTo?.key, device.key);
    expect(state.draft, isEmpty, reason: '直发不能污染待发清单');
    expect(state.composeTick, 0, reason: '不该再去弹「发给谁」');
    expect(state.activeChatKey, device.key, reason: '会话要被打开');
    expect(state.banner, contains('已把 1 个文件发给'));

    file.deleteSync();
  });

  test('聊天页开着 A 时拖到 B 的行上：发给 B，不是 A', () async {
    final AppState state = AppState();
    final WispDevice a = WispDevice(
      alias: '工作机',
      ip: '192.168.1.10',
      fingerprint: 'a' * 64,
      kind: DeviceKind.desktop,
    );
    final WispDevice b = WispDevice(
      alias: '客厅平板',
      ip: '192.168.1.11',
      fingerprint: 'b' * 64,
      kind: DeviceKind.desktop,
    );
    state.acceptDeviceForTest(a);
    state.acceptDeviceForTest(b);
    // 当前正看着 A 的会话——这正是早期版本劫持落点的条件。
    state.openChat(a);
    expect(state.activeChatKey, a.key);

    WispDropTargets.register(
      Object(),
      b.key,
      () => Rect.fromLTWH(20, 300, 320, 68),
    );

    final File file = tempFile('wisp_drop_while_chat_open.txt');
    final List<String> sentTo = <String>[];
    await state.addDroppedPaths(
      <String>[file.path],
      dropPoint: const Offset(120, 320), // B 的行内
      sendOverride: (WispDevice target, List<TransferFile> files) async {
        sentTo.add(target.key);
        return null;
      },
    );
    await Future<void>.delayed(Duration.zero);

    expect(sentTo, <String>[b.key], reason: '落点优先于当前打开的会话');
    expect(state.activeChatKey, b.key, reason: '会话应该切到落点那台设备');
    expect(state.draft, isEmpty);

    file.deleteSync();
  });

  test('拖到自己正开着的会话行上：照发，但不重开会话', () async {
    final AppState state = AppState();
    final WispDevice a = WispDevice(
      alias: '工作机',
      ip: '192.168.1.10',
      fingerprint: 'a' * 64,
      kind: DeviceKind.desktop,
    );
    state.acceptDeviceForTest(a);
    state.openChat(a);
    final int tick = state.openConversationTick;

    WispDropTargets.register(
      Object(),
      a.key,
      () => Rect.fromLTWH(20, 300, 320, 68),
    );

    final File file = tempFile('wisp_drop_same_row.txt');
    int sends = 0;
    await state.addDroppedPaths(
      <String>[file.path],
      dropPoint: const Offset(120, 320),
      sendOverride: (WispDevice target, List<TransferFile> files) async {
        sends++;
        return null;
      },
    );
    await Future<void>.delayed(Duration.zero);

    expect(sends, 1);
    expect(state.activeChatKey, a.key);
    expect(state.openConversationTick, tick,
        reason: '已经开着的会话不要再走一次进入动画');

    file.deleteSync();
  });

  test('落点不在任何一行：退回待发清单 + 发送页', () async {
    final AppState state = AppState();
    final WispDevice device = WispDevice(
      alias: '书房 PC',
      ip: '192.168.1.50',
      fingerprint: 'd' * 64,
      kind: DeviceKind.desktop,
    );
    state.acceptDeviceForTest(device);
    WispDropTargets.register(
      Object(),
      device.key,
      () => Rect.fromLTWH(20, 100, 320, 68),
    );

    final File file = tempFile('wisp_drop_miss.txt');
    int sends = 0;
    await state.addDroppedPaths(
      <String>[file.path],
      dropPoint: const Offset(600, 600), // 空白处
      sendOverride: (WispDevice target, List<TransferFile> files) async {
        sends++;
        return null;
      },
    );

    expect(sends, 0);
    expect(state.draft.length, 1);
    expect(state.composeTick, 1);

    file.deleteSync();
  });

  test('落点是一台已离线的设备：只开会话，不假装发出去', () async {
    final AppState state = AppState();
    final String offlineKey = 'e' * 64;
    WispDropTargets.register(
      Object(),
      offlineKey,
      () => Rect.fromLTWH(20, 100, 320, 68),
    );

    final File file = tempFile('wisp_drop_offline.txt');
    int sends = 0;
    await state.addDroppedPaths(
      <String>[file.path],
      dropPoint: const Offset(60, 140),
      sendOverride: (WispDevice target, List<TransferFile> files) async {
        sends++;
        return null;
      },
    );

    expect(sends, 0, reason: '对方不在附近，不能假装发送成功');
    expect(state.banner, contains('不在附近'));
    expect(state.activeChatKey, offlineKey);
    expect(state.conversationOf(offlineKey), isNotNull);
    expect(state.draft, isEmpty, reason: '也不该偷偷塞进待发清单');

    file.deleteSync();
  });

  test('嵌套登记时命中最靠里的那块', () {
    WispDropTargets.register(
      Object(),
      'outer',
      () => Rect.fromLTWH(0, 0, 400, 400),
    );
    WispDropTargets.register(
      Object(),
      'inner',
      () => Rect.fromLTWH(20, 20, 100, 60),
    );

    expect(WispDropTargets.hitTest(const Offset(40, 40)), 'inner');
    expect(WispDropTargets.hitTest(const Offset(300, 300)), 'outer');
    expect(WispDropTargets.hitTest(const Offset(500, 500)), isNull);
  });

  test('注销后不再命中（行被销毁不该留下幽灵投放区）', () {
    final Object token = Object();
    WispDropTargets.register(
      token,
      'gone',
      () => Rect.fromLTWH(0, 0, 100, 100),
    );
    expect(WispDropTargets.hitTest(const Offset(10, 10)), 'gone');
    WispDropTargets.unregister(token);
    expect(WispDropTargets.hitTest(const Offset(10, 10)), isNull);
    expect(WispDropTargets.registeredCount, 0);
  });
}
