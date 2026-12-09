import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/core/hotkeys.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';
import 'package:wisp/ui/widgets/find_hotkeys.dart';

/// Ctrl/Cmd+F 是应用级快捷键：焦点掉到根 scope（窄窗口进来不抢焦点、
/// 关掉弹层之后、点了空白处）也必须按得动。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    WispFind.resetForTest();
  });

  tearDown(WispFind.resetForTest);

  AppState seed() {
    final AppState state = AppState();
    final WispDevice device = WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.42',
      fingerprint: 'b' * 32,
      kind: DeviceKind.desktop,
    );
    state.acceptDeviceForTest(device);
    state.seedConversationForTest(Conversation(
      peerKey: device.key,
      peerAlias: device.alias,
      peerIp: device.ip,
      messages: <ChatMessage>[
        ChatMessage(
          id: 'a1',
          direction: MessageDirection.incoming,
          text: '这句话里有密钥这个词',
          time: DateTime(2026, 3, 4, 10),
        ),
        ChatMessage(
          id: 'a2',
          direction: MessageDirection.outgoing,
          text: '收下了',
          time: DateTime(2026, 3, 4, 10, 1),
        ),
      ],
    ));
    return state;
  }

  Future<void> pressCtrlF(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  String? focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;

  testWidgets('焦点不在任何控件上（窄窗口进来不抢输入框），Ctrl+F 仍进会话搜索',
      (WidgetTester tester) async {
    // 移动平台 + 窄窗口：进会话刻意不聚焦输入框，焦点停在根 scope。
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(700, 800);
    addTearDown(tester.view.reset);

    try {
      final AppState state = seed();
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: WispTheme.light(),
            builder: (BuildContext context, Widget? child) =>
                FindHotkeyScope(child: child ?? const SizedBox.shrink()),
            home: Scaffold(body: ChatPage(peerKey: state.conversations.first.peerKey)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(focusLabel(), isNot('chat-input'), reason: '窄窗口不该抢焦点，这正是原来按不动的原因');

      await pressCtrlF(tester);

      expect(find.text('取消'), findsOneWidget, reason: 'Ctrl+F 要能进搜索态');
      expect(focusLabel(), 'chat-search');
    } finally {
      // 必须在本体内复位：addTearDown 跑在 debug 变量校验之后，会被判"改了全局变量"。
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('列表上按 Ctrl+F，光标落到会话搜索框', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(700, 800);
    addTearDown(tester.view.reset);

    final AppState state = seed();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          builder: (BuildContext context, Widget? child) =>
              FindHotkeyScope(child: child ?? const SizedBox.shrink()),
          home: const Scaffold(body: MessagesPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(focusLabel(), isNot('list-search'));

    await pressCtrlF(tester);

    expect(focusLabel(), 'list-search', reason: '列表的搜索框一直摊在顶上，Ctrl+F 就是把光标送进去');
  });

  testWidgets('被壳藏起来的页不接 Ctrl+F', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(700, 800);
    addTearDown(tester.view.reset);

    final AppState state = seed();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          builder: (BuildContext context, Widget? child) =>
              FindHotkeyScope(child: child ?? const SizedBox.shrink()),
          // 壳里四页常驻、非当前页 Offstage + TickerMode(false)，这里照抄这个形状。
          home: Scaffold(
            body: Stack(
              children: <Widget>[
                const Offstage(
                  offstage: true,
                  child: TickerMode(enabled: false, child: MessagesPage()),
                ),
                Center(
                  child: Text(
                    '设置页',
                    style: TextStyle(fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await pressCtrlF(tester);

    expect(
      focusLabel(),
      isNot('list-search'),
      reason: '藏起来的页还接着快捷键，焦点会被扔进看不见的搜索框，接着敲的字全进了搜索词',
    );
  });

  test('登记表按优先级取落点，同一个按键事件只派发一次', () {
    int listHits = 0;
    int chatHits = 0;
    final Object list = Object();
    final Object chat = Object();
    WispFind.register(list, () => listHits++, priority: 10);
    WispFind.register(chat, () => chatHits++, priority: 20);

    final KeyDownEvent event = KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.keyF,
      logicalKey: LogicalKeyboardKey.keyF,
      timeStamp: Duration.zero,
    );

    expect(WispFind.send(event), isTrue);
    // 页面焦点链和应用根部会各收到一次同一个事件对象，第二次是重复投递。
    expect(WispFind.send(event), isTrue);
    expect(chatHits, 1, reason: '会话里 Ctrl+F 指的是「搜这段对话」，压过列表');
    expect(listHits, 0);

    // 另一个事件对象（用户又按了一次）照常派发。
    WispFind.send(KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.keyF,
      logicalKey: LogicalKeyboardKey.keyF,
      timeStamp: Duration.zero,
    ));
    expect(chatHits, 2);

    WispFind.unregister(chat);
    WispFind.send();
    expect(listHits, 1, reason: '会话没了，落点回到列表');
  });
}