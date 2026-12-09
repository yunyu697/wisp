import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_colors.dart';
import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';

/// 搜索模式的来去：搜完退出要回到原来的阅读位置，焦点也要还回输入框。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Future<(AppState, String)> pumpChat(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    final WispDevice device = WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.42',
      fingerprint: 'b' * 32,
      kind: DeviceKind.desktop,
    );
    state.acceptDeviceForTest(device);

    final List<ChatMessage> messages = <ChatMessage>[];
    for (int i = 0; i < 30; i++) {
      messages.add(ChatMessage(
        id: 'm$i',
        direction: i.isEven ? MessageDirection.incoming : MessageDirection.outgoing,
        text: '第 $i 条记录，这一行写得长一点，好让列表真的能滚起来。',
        time: DateTime(2026, 3, 4, 9).add(Duration(minutes: i)),
      ));
    }
    messages.add(ChatMessage(
      id: 'kw1',
      direction: MessageDirection.outgoing,
      text: '这句话里有密钥这个词',
      time: DateTime(2026, 3, 4, 10),
    ));
    state.seedConversationForTest(Conversation(
      peerKey: device.key,
      peerAlias: device.alias,
      peerIp: device.ip,
      messages: messages,
    ));

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          home: Scaffold(body: ChatPage(peerKey: device.key)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (state, device.key);
  }

  /// 完整消息流（ListView）自己的滚动位置；reverse 列表里 0 是最底部。
  double listOffset(WidgetTester tester) {
    final Finder scrollable = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    return tester.state<ScrollableState>(scrollable.first).position.pixels;
  }

  Finder searchField() => find
      .descendant(of: find.byType(ChatPage), matching: find.byType(TextField))
      .first;

  String? focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;

  testWidgets('搜完点「取消」，列表回到进搜索前读到的位置', (WidgetTester tester) async {
    await pumpChat(tester);
    expect(listOffset(tester), 0, reason: '刚进来贴在最新一条');

    await tester.drag(find.byType(ListView), const Offset(0, 420));
    await tester.pumpAndSettle();
    final double readAt = listOffset(tester);
    expect(readAt, greaterThan(150), reason: '先真的滚上去一段');

    await tester.tap(find.byTooltip('搜索这段对话'));
    await tester.pumpAndSettle();
    await tester.enterText(searchField(), '密钥');
    await tester.pumpAndSettle();
    expect(find.text('取消'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('取消'), findsNothing);
    expect(
      (listOffset(tester) - readAt).abs(),
      lessThan(2),
      reason: '搜完退出来还把人扔在命中的位置，等于要重新找刚才读到哪',
    );
    expect(focusLabel(), 'chat-input', reason: '「取消」和 Esc 收尾要一致，焦点回输入框');
  });

  testWidgets('搜索态按 Esc：退出搜索、焦点回输入框', (WidgetTester tester) async {
    await pumpChat(tester);
    await tester.tap(find.byTooltip('搜索这段对话'));
    await tester.pumpAndSettle();
    await tester.enterText(searchField(), '密钥');
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('取消'), findsNothing);
    expect(focusLabel(), 'chat-input');
  });

  testWidgets('搜索框里再按一次 Ctrl+F 换词，退出后仍回原来那一段',
      (WidgetTester tester) async {
    await pumpChat(tester);
    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle();
    final double readAt = listOffset(tester);
    expect(readAt, greaterThan(100));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(searchField(), '记录');
    await tester.pumpAndSettle();

    // 换一个词重搜：这一步不该把「进来时在哪」覆盖成搜索态里的位置。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(searchField(), '密钥');
    await tester.pumpAndSettle();

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect((listOffset(tester) - readAt).abs(), lessThan(2));
  });

  testWidgets('会话内搜索框聚焦时挂一层底，焦点一走就撤掉', (WidgetTester tester) async {
    await pumpChat(tester);
    final Finder bar = find.byKey(const ValueKey<String>('chat-search-bar'));

    Color? fill() {
      final Container box = tester.widget<Container>(bar);
      return (box.decoration as BoxDecoration?)?.color;
    }

    await tester.tap(find.byTooltip('搜索这段对话'));
    await tester.pumpAndSettle();

    final BuildContext context = tester.element(bar);
    expect(fill(), WispColors.sunken(context),
        reason: '头栏搜索框聚焦要有和聊天输入框一样的底色，否则看不出字打去哪了');

    // 焦点移到下面的输入框：搜索条还在，但那层底要撤掉，不能两个框同时"亮着"。
    await tester.tap(find.byType(TextField).last);
    await tester.pumpAndSettle();
    expect(fill(), Colors.transparent);
  });
}