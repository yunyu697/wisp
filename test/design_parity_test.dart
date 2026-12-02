import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/contact.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/shell/home_shell.dart';
import 'package:wisp/ui/widgets/contact_inspector.dart';
import 'package:wisp/ui/widgets/wisp_bottom_nav.dart';

/// 合同同视口实测：Flutter 侧也按 1440 / 420 两档量关键几何，
/// 不靠手写期望值，也不让「稿子过了、实现没量」成为盲区。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Widget host(AppState state) => ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(theme: WispTheme.light(), home: const HomeShell()),
      );

  AppState seeded() {
    final AppState state = AppState();
    final List<List<String>> devices = <List<String>>[
      <String>['客厅的 Mac mini', '192.168.1.24'],
      <String>['Tyler 的 iPhone', '192.168.1.31'],
    ];
    for (final List<String> item in devices) {
      final WispDevice device = WispDevice(
        alias: item[0],
        ip: item[1],
        fingerprint: item[0] == '客厅的 Mac mini' ? 'b' * 32 : 'c' * 32,
        kind: DeviceKind.desktop,
      );
      state.acceptDeviceForTest(device);
      state.contacts.add(Contact(
        id: device.key,
        alias: device.alias,
        kind: device.kind,
        state: ContactState.kept,
      ));
      state.seedConversationForTest(Conversation(
        peerKey: device.key,
        peerAlias: device.alias,
        peerIp: device.ip,
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm-${device.key}',
            direction: MessageDirection.incoming,
            text: '收到，我这边已经跑起来了',
            time: DateTime(2026, 12, 2, 10),
          ),
        ],
      ));
    }
    return state;
  }

  void expectSize(WidgetTester tester, Finder finder, double w, double h,
      {String? reason}) {
    final Rect rect = tester.getRect(finder);
    expect(rect.width, closeTo(w, 1.0), reason: '${reason ?? finder} 宽');
    expect(rect.height, closeTo(h, 1.0), reason: '${reason ?? finder} 高');
  }

  testWidgets('1440：rail 72 / list 320 / inspector 280 / head 56 / send 36',
      (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('客厅的 Mac mini').first);
    await tester.pumpAndSettle();

    expectSize(tester, find.byType(WispNavRail), 72, 900, reason: '导航轨');
    expectSize(tester, find.byKey(const ValueKey<String>('messages-list')),
        320, 900, reason: '会话列表');
    expectSize(tester, find.byType(ContactInspector), 280, 900,
        reason: '资料栏');
    expectSize(tester, find.byKey(const ValueKey<String>('chat-head')), 768, 56,
        reason: '聊天头');
    expectSize(tester, find.byKey(const ValueKey<String>('send-button')), 36, 36,
        reason: '发送按钮');
    expect(find.byType(WispBottomNav), findsNothing);
  });

  testWidgets('420：底栏 56，列表满宽，聊天头 56 且底栏不消失',
      (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();

    expectSize(tester, find.byType(WispBottomNav), 420, 56, reason: '底栏');
    expectSize(tester, find.byKey(const ValueKey<String>('messages-list')),
        420, 844, reason: '单栏列表');
    expect(find.byType(WispNavRail), findsNothing);

    await tester.tap(find.text('客厅的 Mac mini').first);
    await tester.pumpAndSettle();

    expectSize(tester, find.byKey(const ValueKey<String>('chat-head')), 420, 56,
        reason: '单栏聊天头');
    expectSize(tester, find.byKey(const ValueKey<String>('send-button')), 36, 36,
        reason: '单栏发送按钮');
    expectSize(tester, find.byType(WispBottomNav), 420, 56,
        reason: '聊天时底栏仍在');
  });
}
