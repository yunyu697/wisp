import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';

/// 会话列表的键盘手感：换词回顶、Esc 清词/退出搜索、回车开第一条、↑↓ 换行。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Future<AppState> pumpList(WidgetTester tester, {int count = 12}) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 420);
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

  ScrollPosition listPosition(WidgetTester tester) {
    final Finder list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    return tester.state<ScrollableState>(list.first).position;
  }

  testWidgets('滚到下面再换搜索词，列表回到第一条', (WidgetTester tester) async {
    await pumpList(tester);
    expect(listPosition(tester).pixels, 0);

    await tester.drag(find.byType(ListView), const Offset(0, -260));
    await tester.pumpAndSettle();
    expect(listPosition(tester).pixels, greaterThan(100));

    await tester.enterText(find.byType(TextField).first, '记录');
    await tester.pumpAndSettle();
    expect(listPosition(tester).pixels, 0, reason: '换了词还停在旧位置，等于展示"结果中间某一段"');
  });

  testWidgets('Esc 先清词、再按一次退出搜索', (WidgetTester tester) async {
    final AppState state = await pumpList(tester, count: 3);
    state.rememberSearch('记录');
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsOneWidget, reason: '聚焦且没词时历史可见');

    await tester.enterText(find.byType(TextField).first, '记录');
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '',
      reason: '第一次 Esc 清词',
    );
    expect(find.text('最近搜索'), findsOneWidget, reason: '清词后焦点还在，接着能换个词搜');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsNothing, reason: '词已空，再按 Esc 才是退出搜索');
  });

  testWidgets('搜索框回车直接打开第一条结果，并带上搜索词', (WidgetTester tester) async {
    final AppState state = await pumpList(tester, count: 4);

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    // 只有「设备 3」命中，回车不该还要人再点一下。
    await tester.enterText(find.byType(TextField).first, '第 3 条');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.byType(ChatPage), findsOneWidget);
    expect(find.text('取消'), findsOneWidget, reason: '带着搜索词进了搜索态');
    expect(state.searchHistory.first, '第 3 条');
  });

  testWidgets('Tab 进入结果行后 ↑↓ 换行、Enter 打开、Esc 回搜索框',
      (WidgetTester tester) async {
    await pumpList(tester, count: 4);

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '记录');
    await tester.pumpAndSettle();

    // 一次 Tab 就该进列表：新增钮排在搜索框前面，中间没有别的落脚点。
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final FocusNode? first = FocusManager.instance.primaryFocus;
    expect(first?.debugLabel, 'conversation-row', reason: 'Tab 一下就到第一行');
    // 焦点本身得有画面反馈：没监听 hasFocus 时这条带子根本不会重画。
    expect(
      find.descendant(
        of: find.byType(ConversationRow).first,
        matching: find.byType(ColoredBox),
      ),
      findsWidgets,
      reason: '焦点行该亮出选中/悬停那条底带',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    final FocusNode? second = FocusManager.instance.primaryFocus;
    expect(second?.debugLabel, 'conversation-row');
    expect(identical(second, first), isFalse, reason: '↓ 要换到下一行');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(identical(FocusManager.instance.primaryFocus, first), isTrue,
        reason: '↑ 回到上一行');

    // 行里按 Esc 回搜索框，焦点落在输入框本身。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    final EditableText field =
        tester.widget<EditableText>(find.byType(EditableText).first);
    expect(field.focusNode.hasFocus, isTrue, reason: 'Esc 该把焦点还给搜索框');

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '记录');
    await tester.pumpAndSettle();
    // 4 条结果：连按 Tab 应当逐行往下走，到底才离开列表。
    for (int i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'conversation-row',
          reason: '第 ${i + 1} 次 Tab 还该在行里');
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel,
        isNot('conversation-row'), reason: '走到最后一行，再按 Tab 才离开列表');

    // 回到第一行用 Enter 打开（Shift+Tab 退 4 次到首行）。
    for (int i = 0; i < 4; i++) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
    }
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'conversation-row');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget, reason: 'Enter 打开焦点所在那行');
  });
}