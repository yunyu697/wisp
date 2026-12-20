import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/history_page.dart';

/// 「继续传输」的判定与还原。
///
/// 这条入口只在一种记录上出现：发出去过、没传完、源文件还在、对端此刻在线。
/// 少一个条件就会给用户一个点了没反应的菜单项，所以四个条件逐一盯住。
void main() {
  late Directory root;
  late File a;
  late File b;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wisp_continue');
    a = File('${root.path}${Platform.pathSeparator}a.bin');
    b = File('${root.path}${Platform.pathSeparator}b.bin');
    await a.writeAsBytes(List<int>.filled(64, 1));
    await b.writeAsBytes(List<int>.filled(32, 2));
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  TransferRecord record({
    bool success = false,
    TransferDirection direction = TransferDirection.outgoing,
    List<String>? paths,
    String? peerIp = '192.168.1.20',
    List<String>? names,
  }) =>
      TransferRecord(
        id: 'r-${paths?.length ?? 0}-$success',
        peerAlias: '客厅桌面',
        direction: direction,
        fileNames: names ?? <String>['a.bin', 'b.bin'],
        bytes: 96,
        time: DateTime(2026, 12, 20, 10),
        success: success,
        paths: paths ?? <String>[a.path, b.path],
        peerIp: peerIp,
      );

  WispDevice peer({String ip = '192.168.1.20', String alias = '客厅桌面'}) =>
      WispDevice(alias: alias, ip: ip, fingerprint: 'f' * 64);

  group('canContinueRecord', () {
    test('断在半路的出站记录 + 对端在线 = 可以继续', () {
      final AppState state = AppState();
      state.acceptDeviceForTest(peer());
      expect(state.canContinueRecord(record()), isTrue);
    });

    test('已经传成功的记录不给「继续」——没有东西可续', () {
      final AppState state = AppState();
      state.acceptDeviceForTest(peer());
      expect(state.canContinueRecord(record(success: true)), isFalse);
    });

    test('对端不在附近就不给入口，避免点了只弹一句"不在线"', () {
      final AppState state = AppState();
      expect(state.canContinueRecord(record()), isFalse);
    });

    test('IP 变了但别名对得上，仍然算同一台（换 Wi-Fi 后 IP 会变）', () {
      final AppState state = AppState();
      state.acceptDeviceForTest(peer(ip: '10.0.0.7'));
      expect(state.canContinueRecord(record(peerIp: '192.168.1.20')), isTrue);
    });

    test('源文件全没了就没有可续的字节', () {
      final AppState state = AppState();
      state.acceptDeviceForTest(peer());
      expect(
        state.canContinueRecord(record(paths: <String>['${root.path}/gone.bin'])),
        isFalse,
      );
    });

    test('入站记录永远没有「继续传输」：源文件在对端手上', () {
      final AppState state = AppState();
      state.acceptDeviceForTest(peer());
      expect(
        state.canContinueRecord(record(direction: TransferDirection.incoming)),
        isFalse,
      );
    });
  });

  group('filesFromRecord', () {
    test('名字用记录里那份，路径用真实路径，大小按磁盘现读', () {
      final AppState state = AppState();
      final List<TransferFile> files = state.filesFromRecord(
        record(names: <String>['游戏包/a.bin', 'b.bin']),
      );

      expect(files.length, 2);
      expect(files[0].name, '游戏包/a.bin', reason: '丢了层级接收端就还原不出目录');
      expect(files[0].path, a.path);
      expect(files[0].size, 64);
      expect(files[0].mtimeMs, greaterThan(0), reason: '续传靠 mtime 认同一个文件');
      expect(files[1].size, 32);
    });

    test('只剩一个文件时照样能发，缺的不占位', () async {
      final AppState state = AppState();
      await b.delete();
      final List<TransferFile> files = state.filesFromRecord(record());
      expect(files.length, 1);
      expect(files.single.name, 'a.bin');
    });
  });

  group('continueRecord', () {
    test('对端不在时就地给出能照做的提示，不发半截请求', () async {
      final AppState state = AppState();
      final String? error = await state.continueRecord(record());
      expect(error, contains('不在附近'));
      expect(state.sessions, isEmpty);
    });

    test('源文件被移走时也先说清楚，不建空会话', () async {
      final AppState state = AppState();
      state.acceptDeviceForTest(peer());
      await a.delete();
      await b.delete();
      final String? error = await state.continueRecord(record());
      expect(error, contains('不在原来的位置'));
      expect(state.sessions, isEmpty);
    });
  });

  group('记录动作菜单里的入口', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    Future<void> pumpHistory(WidgetTester tester, AppState state) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1300, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: WispTheme.light(),
            home: Scaffold(body: const HistoryPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('失败记录 + 对端在线：菜单第一项就是「继续传输」', (WidgetTester tester) async {
      final AppState state = AppState();
      state.acceptDeviceForTest(peer());
      state.history.add(record());
      await pumpHistory(tester, state);

      await tester.tap(find.textContaining('a.bin'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();

      expect(find.text('继续传输'), findsOneWidget);
      // 说清"从哪儿接着传"，别让用户以为是对端重新收一遍。
      expect(find.textContaining('客厅桌面 收下的地方接着传'), findsOneWidget);
    });

    testWidgets('成功记录没有「继续传输」，菜单长度不变', (WidgetTester tester) async {
      final AppState state = AppState();
      state.acceptDeviceForTest(peer());
      state.history.add(record(success: true));
      await pumpHistory(tester, state);

      await tester.tap(find.textContaining('a.bin'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();

      expect(find.text('继续传输'), findsNothing);
      expect(find.text('再次发送'), findsOneWidget);
    });

    testWidgets('对端离线时也不给「继续传输」', (WidgetTester tester) async {
      final AppState state = AppState();
      state.history.add(record());
      await pumpHistory(tester, state);

      await tester.tap(find.textContaining('a.bin'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();

      expect(find.text('继续传输'), findsNothing);
    });
  });
}
