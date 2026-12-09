import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/core/ime_text.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';

/// 输入法还在拼（拼音没上屏）时，不能拿那半截拼音去当搜索词。
///
/// 这是中文输入最常见的路径：敲 `baobiao` 打到第三个字母时，`onChanged`
/// 已经拿着 `bao` 触发了。不处理的话，用户还在挑字，列表就已经按
/// 一个不存在的词筛过一遍——「没有匹配的会话」一路闪，命中数也跟着乱跳。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  group('摘掉没上屏的那一段', () {
    test('没在拼：原样返回', () {
      expect(
        committedText(const TextEditingValue(text: '报表')),
        '报表',
        reason: 'composing 折叠时整串都已上屏',
      );
    });

    test('整串都在拼：摘完是空', () {
      expect(
        committedText(const TextEditingValue(
          text: 'baobiao',
          composing: TextRange(start: 0, end: 7),
        )),
        '',
        reason: '拼音还没选字，等于没有搜索词',
      );
    });

    test('拼在后面：只留前面已上屏的字', () {
      expect(
        committedText(const TextEditingValue(
          text: '报表baobiao',
          composing: TextRange(start: 2, end: 9),
        )),
        '报表',
      );
    });

    test('范围越界时不崩，按已上屏算', () {
      expect(
        committedText(const TextEditingValue(
          text: 'ab',
          composing: TextRange(start: 0, end: 99),
        )),
        'ab',
      );
    });
  });

  testWidgets('列表搜索：拼字期间列表不动，上屏后才筛', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 420);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    state.acceptDeviceForTest(_device());
    state.seedConversationForTest(_hitConversation());
    state.seedConversationForTest(_otherConversation());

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
    expect(find.text('客厅的消息'), findsOneWidget);

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();

    // 拼音敲到第三、第七个字母的两个中间态。
    for (final String preedit in <String>['bao', 'baobiao']) {
      tester.testTextInput.updateEditingValue(TextEditingValue(
        text: preedit,
        selection: TextSelection.collapsed(offset: preedit.length),
        composing: TextRange(start: 0, end: preedit.length),
      ));
      await tester.pump();
      expect(find.text('没有匹配的会话'), findsNothing,
          reason: '拼到「$preedit」时不该按拼音去筛');
      expect(find.text('客厅的消息'), findsOneWidget, reason: '列表内容不该动');
    }

    // 上屏：这一刻才真的换词。
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '报表',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('客厅的消息'), findsNothing, reason: '上屏后要按词筛');
    expect(find.textContaining('这个月的报表'), findsOneWidget);
  });

  testWidgets('会话内搜索：拼字期间不筛，命中数不乱跳', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(700, 500);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    state.seedConversationForTest(_chatConversation());

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          home: const ChatPage(peerKey: _peerKey, initialQuery: '补丁'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('命中 1 条'), findsOneWidget);

    final Finder field = find.descendant(
      of: find.byKey(const ValueKey<String>('chat-search-bar')),
      matching: find.byType(TextField),
    );
    expect(field, findsOneWidget);
    await tester.tap(field);
    await tester.pumpAndSettle();

    // 换词：先把整串换成还在拼的拼音，这时一个词都还没上屏。
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: 'buding',
      selection: TextSelection.collapsed(offset: 6),
      composing: TextRange(start: 0, end: 6),
    ));
    await tester.pumpAndSettle();
    expect(find.text('全部命中'), findsOneWidget,
        reason: '拼字期间等于没有搜索词，三条都要在');
    expect(find.text('无关内容一'), findsOneWidget);

    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '补丁',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('命中 1 条'), findsOneWidget, reason: '上屏后才真的筛');
    expect(find.text('无关内容一'), findsNothing);
  });
}

const String _peerKey = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

WispDevice _device() => WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: _peerKey,
      kind: DeviceKind.mobile,
    );

Conversation _hitConversation() => Conversation(
      peerKey: _peerKey,
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          direction: MessageDirection.incoming,
          text: '这个月的报表我发你了',
          time: DateTime(2026, 3, 4, 9, 5),
        ),
      ],
    );

Conversation _otherConversation() => Conversation(
      peerKey: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      peerAlias: '客厅的 Mac mini',
      peerIp: '192.168.1.32',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'o1',
          direction: MessageDirection.incoming,
          text: '客厅的消息',
          time: DateTime(2026, 3, 4, 9, 6),
        ),
      ],
    );

Conversation _chatConversation() => Conversation(
      peerKey: _peerKey,
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'c1',
          direction: MessageDirection.incoming,
          text: '无关内容一',
          time: DateTime(2026, 3, 4, 9, 1),
        ),
        ChatMessage(
          id: 'c2',
          direction: MessageDirection.outgoing,
          text: '这里有一条补丁说明',
          time: DateTime(2026, 3, 4, 9, 2),
        ),
        ChatMessage(
          id: 'c3',
          direction: MessageDirection.incoming,
          text: '无关内容二',
          time: DateTime(2026, 3, 4, 9, 3),
        ),
      ],
    );