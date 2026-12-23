import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/services/desktop_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';

/// 聊天页的键盘闭环：进会话焦点落在输入框、Ctrl/Cmd+F 进搜索、Esc 分级退出。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Future<AppState> pumpMessages(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    int count = 4,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    for (int i = 0; i < count; i++) {
      final WispDevice device = WispDevice(
        alias: '设备 $i',
        ip: '192.168.1.${10 + i}',
        fingerprint: '$i'.padLeft(32, '0'),
        kind: DeviceKind.mobile,
      );
      state.acceptDeviceForTest(device);
      state.seedConversationForTest(Conversation(
        peerKey: device.key,
        peerAlias: device.alias,
        peerIp: device.ip,
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm$i',
            direction: MessageDirection.incoming,
            text: '第 $i 条记录',
            time: DateTime(2026, 3, 4, 9).add(Duration(minutes: i)),
          ),
        ],
      ));
    }

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          home: const Scaffold(body: MessagesPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return state;
  }

  Future<void> openFirstConversation(WidgetTester tester) async {
    // 点行里的别名文字：行的正中没有可点区域，点中心会打空。
    await tester.tap(
      find
          .descendant(
            of: find.byType(ConversationRow).first,
            matching: find.byType(Text),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  String? focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;

  testWidgets('桌面宽度进会话，输入框直接拿到焦点', (WidgetTester tester) async {
    await pumpMessages(tester);
    expect(focusLabel(), isNot('chat-input'), reason: '还没进会话呢');

    await openFirstConversation(tester);
    expect(find.byType(ChatPage), findsOneWidget);
    expect(focusLabel(), 'chat-input',
        reason: '进会话还要先点一下输入框才能打字，等于多一步');
  });

  testWidgets('窄窗口进会话不抢焦点（免得一进去就弹软键盘）',
      (WidgetTester tester) async {
    // 软键盘只有移动端有，所以"让位"这条只在移动平台上成立。
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    try {
      await pumpMessages(tester, size: const Size(640, 800));
      await openFirstConversation(tester);

      expect(find.byType(ChatPage), findsOneWidget);
      expect(focusLabel(), isNot('chat-input'), reason: '手机宽度下抢焦点就是弹键盘');
    } finally {
      // 必须在本体内复位：addTearDown 跑在 debug 变量校验之后，会被判"改了全局变量"。
      DesktopService.debugSetDesktopPlatform(null);
    }
  });

  testWidgets('桌面窗口拉窄到手机宽度，进会话照样直接能打字',
      (WidgetTester tester) async {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.windows);
    try {
      // 640 < 900：老实现按窗口宽度判，这里会被当成手机、不抢焦点——
      // 但桌面根本不弹软键盘，这条让位没有任何理由。
      await pumpMessages(tester, size: const Size(640, 800));
      await openFirstConversation(tester);

      expect(find.byType(ChatPage), findsOneWidget);
      expect(focusLabel(), 'chat-input',
          reason: '桌面窄窗也是一样的软件，没软键盘可弹，凭什么少一步');
    } finally {
      DesktopService.debugSetDesktopPlatform(null);
    }
  });

  testWidgets('单栏里从会话退回列表，焦点回到刚才那一行',
      (WidgetTester tester) async {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    try {
      await pumpMessages(tester, size: const Size(640, 800));
      await openFirstConversation(tester);
      expect(find.byType(ChatPage), findsOneWidget);

      await tester.tap(find.byTooltip('返回会话列表'));
      await tester.pumpAndSettle();

      expect(find.byType(ChatPage), findsNothing);
      expect(focusLabel(), 'conversation-row',
          reason: '退回列表焦点落在根 scope 上，等于让键盘用户从零开始找刚才那一行');
    } finally {
      DesktopService.debugSetDesktopPlatform(null);
    }
  });

  testWidgets('Ctrl+F 打开会话内搜索并把焦点送进搜索框',
      (WidgetTester tester) async {
    await pumpMessages(tester);
    await openFirstConversation(tester);
    expect(focusLabel(), 'chat-input');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.text('取消'), findsOneWidget, reason: '切到搜索态');
    expect(focusLabel(), 'chat-search', reason: '光标要落在会话内搜索框');
  });

  testWidgets('Esc 先松输入框焦点，再按一次回到列表原来那一行',
      (WidgetTester tester) async {
    await pumpMessages(tester);
    await openFirstConversation(tester);
    final FocusNode rowNode = tester
        .widget<ConversationRow>(find.byType(ConversationRow).first)
        .focusNode!;
    expect(focusLabel(), 'chat-input');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(focusLabel(), 'chat-page', reason: '第一下只把光标从输入框收走');
    expect(find.byType(ChatPage), findsOneWidget, reason: '会话还在，别一下退出');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(rowNode.hasFocus, isTrue, reason: '退出来要站在刚才那一行上');
    expect(focusLabel(), 'conversation-row');
  });

  testWidgets('单栏窄窗口 Esc 两下退回列表', (WidgetTester tester) async {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
    await pumpMessages(tester, size: const Size(640, 800));
    await openFirstConversation(tester);
    expect(find.byType(ChatPage), findsOneWidget);

    // 窄窗口进会话不抢焦点，先在输入框里点一下，走同一条两级 Esc。
    await tester.tap(find.descendant(
      of: find.byType(ChatPage),
      matching: find.byType(TextField),
    ).last);
    await tester.pumpAndSettle();
    expect(focusLabel(), 'chat-input');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(focusLabel(), 'chat-page');
    expect(find.byType(ChatPage), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsNothing, reason: '窄窗口没有列表行可回，就是退出会话');
    expect(find.byType(ConversationRow), findsWidgets);
  });
}