import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';

/// 会话搜索：命中消息正文时列出命中摘录，点进去只显示命中的那几条。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('命中摘录取代最新消息，并在命中词前后截断', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 200);
    addTearDown(tester.view.reset);

    final Conversation conversation = Conversation(
      peerKey: _peerKey,
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          direction: MessageDirection.incoming,
          text: '${'前缀' * 20}关键的词${'后缀' * 20}',
          time: DateTime(2026, 3, 4, 9, 5),
        ),
      ],
    );

    final String snippet = _snippetOf('前缀' * 20, '后缀' * 20);
    await tester.pumpWidget(
      MaterialApp(
        theme: WispTheme.light(),
        home: Scaffold(
          body: ConversationRow(
            conversation: conversation,
            kind: DeviceKind.mobile,
            online: true,
            selected: false,
            height: 64,
            hitSnippet: snippet,
            hitCount: 1,
            onTap: () {},
            onMenu: (Offset _) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text(snippet), findsOneWidget);
    expect(snippet.startsWith('…'), isTrue, reason: '前面还有字，要给省略号');
    expect(snippet.endsWith('…'), isTrue);
    expect(snippet.contains('关键的词'), isTrue, reason: '截断不能把命中词切掉');
    expect(find.text(conversation.preview), findsNothing, reason: '命中摘录要顶掉最新消息');
  });

  testWidgets('搜到正文后点行进入，会话内只列命中消息，取消后回到全部', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    state.acceptDeviceForTest(_device());
    state.seedConversationForTest(_conversation());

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

    await tester.enterText(find.byType(TextField).first, '补丁');
    await tester.pumpAndSettle();

    expect(find.textContaining('关于补丁的说明'), findsOneWidget);
    expect(find.text('最后一条无关内容'), findsNothing, reason: '摘录顶掉了最新消息');

    await tester.tap(find.textContaining('关于补丁的说明'));
    await tester.pumpAndSettle();

    expect(find.text('命中 1 条'), findsOneWidget, reason: '三条里只有一条命中');
    expect(find.text('第一条无关内容'), findsNothing);
    expect(find.text('最后一条无关内容'), findsNothing);

    // 命中词就地标出来：气泡成了富文本，带底色的那一段正是「补丁」。
    final Text bubble = tester
        .widgetList<Text>(find.byType(Text))
        .firstWhere((Text t) =>
            t.textSpan != null &&
            t.textSpan!.toPlainText().contains('关于补丁的说明'));
    final List<InlineSpan> spans = (bubble.textSpan! as TextSpan).children!;
    final List<String> marked = spans
        .where((InlineSpan s) =>
            (s.style?.backgroundColor ?? Colors.transparent) !=
            Colors.transparent)
        .map((InlineSpan s) => s.toPlainText())
        .toList();
    expect(marked, <String>['补丁']);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('第一条无关内容'), findsOneWidget);
    expect(find.text('最后一条无关内容'), findsOneWidget);
    // 退出搜索就回到普通 Text：标记只在"正在找它"的时候亮着。
    final Text plain = tester
        .widgetList<Text>(find.byType(Text))
        .firstWhere((Text t) => t.data == '这里有一段关于补丁的说明');
    expect(plain.textSpan, isNull);
  });

  testWidgets('只命中别名时不带搜索词进会话', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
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
    state.acceptDeviceForTest(_device());
    state.seedConversationForTest(_conversation());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'iPhone');
    await tester.pumpAndSettle();
    expect(find.text('最后一条无关内容'), findsOneWidget, reason: '没命中正文，照旧显示最新消息');

    await tester.tap(find.text('最后一条无关内容'));
    await tester.pumpAndSettle();

    expect(find.text('取消'), findsNothing, reason: '不该把别名当搜索词带进会话');
    expect(find.text('第一条无关内容'), findsOneWidget);
    // 列表摘要 + 会话气泡各一处：三条都进来了，没被当成搜索态过滤。
    expect(find.text('最后一条无关内容'), findsNWidgets(2));
  });

  testWidgets('命中之间逐条跳，跳到的气泡会落在视口里', (WidgetTester tester) async {
    // 命中多到一屏放不下，"上一条"才有意义；视口压到 400 让 12 条命中装不完。
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 400);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    state.acceptDeviceForTest(_device());
    state.seedConversationForTest(_manyHits());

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

    // 从会话列表搜进来：摘要取的是最新那条命中。
    await tester.enterText(find.byType(TextField).first, '补丁');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('第 22 条补丁'));
    await tester.pumpAndSettle();

    expect(find.text('命中 12 条'), findsOneWidget);
    expect(find.byTooltip('上一条命中'), findsOneWidget);
    expect(find.byTooltip('下一条命中'), findsOneWidget);

    // 气泡文案在会话列表的摘要里也有一份，量坐标要限定在聊天页里找。
    Finder bubble(String text) =>
        find.descendant(of: find.byType(ChatPage), matching: find.text(text));

    final Finder sixth = bubble('第 12 条补丁');
    expect(tester.getRect(sixth).top, lessThan(0),
        reason: '默认停在底部，第 12 条命中还在视口上方');

    // 第一次不给方向也先落到最新的一条命中。
    await tester.tap(find.byTooltip('上一条命中'));
    await tester.pumpAndSettle();
    expect(find.text('第 12 / 12 条'), findsOneWidget);

    for (int i = 0; i < 5; i++) {
      await tester.tap(find.byTooltip('上一条命中'));
      await tester.pumpAndSettle();
    }
    expect(find.text('第 7 / 12 条'), findsOneWidget);

    final Rect rect = tester.getRect(sixth);
    expect(rect.top, greaterThanOrEqualTo(0), reason: '跳过去之后要真的在视口里');
    expect(rect.bottom, lessThanOrEqualTo(400));
    expect(tester.getRect(bubble('第 22 条补丁')).top, greaterThan(400),
        reason: '越跳越往上，最新那条已经滚出视口');
  });

  testWidgets('命中超过上限只铺最近一批，并在最老那端说明截断', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    state.acceptDeviceForTest(_device());
    state.seedConversationForTest(_bulkHits(400));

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

    await tester.enterText(find.byType(TextField).first, '补丁');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('398 条补丁'));
    await tester.pumpAndSettle();

    expect(find.text('命中 300 条'), findsOneWidget, reason: '计数说真话');
    expect(find.text('只显示最近 200 条命中（共 300 条）'), findsOneWidget);

    Finder bubble(String text) =>
        find.descendant(of: find.byType(ChatPage), matching: find.text(text));
    expect(bubble('第 398 条补丁'), findsOneWidget, reason: '最新那条命中在');
    expect(bubble('第 0 条补丁'), findsNothing, reason: '最老的命中被上限挡掉，省下构建成本');

    await tester.tap(find.byTooltip('上一条命中'));
    await tester.pumpAndSettle();
    expect(find.text('第 200 / 200 条'), findsOneWidget, reason: '分母是屏幕上这批');

    await tester.tap(find.byTooltip('上一条命中'));
    await tester.pumpAndSettle();
    expect(find.text('第 199 / 200 条'), findsOneWidget);
  });
}

/// 用与实现同口径的规则算出期望摘录：命中词前留 6、后留 14，两端有内容才加省略号。
String _snippetOf(String before, String after) {
  const String keyword = '关键的词';
  final String flat = '$before$keyword$after';
  final int at = flat.indexOf(keyword);
  final int start = at - 6;
  final int end = at + keyword.length + 14;
  return '…${flat.substring(start, end)}…';
}

const String _peerKey = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

WispDevice _device() => WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: _peerKey,
      kind: DeviceKind.mobile,
    );

Conversation _conversation() => Conversation(
      peerKey: _peerKey,
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'a',
          direction: MessageDirection.incoming,
          text: '第一条无关内容',
          time: DateTime(2026, 3, 4, 9, 1),
        ),
        ChatMessage(
          id: 'b',
          direction: MessageDirection.incoming,
          text: '这里有一段关于补丁的说明',
          time: DateTime(2026, 3, 4, 9, 2),
        ),
        ChatMessage(
          id: 'c',
          direction: MessageDirection.incoming,
          text: '最后一条无关内容',
          time: DateTime(2026, 3, 4, 9, 3),
        ),
      ],
    );

/// 24 条里 12 条命中「补丁」：不是"全部命中"，且一屏放不下，
/// 才能验「上一条 / 下一条」真的在滚。
Conversation _manyHits() => Conversation(
      peerKey: _peerKey,
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        for (int i = 0; i < 24; i++)
          ChatMessage(
            id: 'm$i',
            direction: i.isEven
                ? MessageDirection.incoming
                : MessageDirection.outgoing,
            text: i.isEven ? '第 $i 条补丁' : '第 $i 条闲聊',
            time: DateTime(2026, 3, 4, 9, i),
          ),
      ],
    );

/// 400 条里 300 条命中「补丁」（每 4 条歇一条，免得变成"全部命中"），
/// 用来跨过渲染上限。
Conversation _bulkHits(int count) => Conversation(
      peerKey: _peerKey,
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        for (int i = 0; i < count; i++)
          ChatMessage(
            id: 'b$i',
            direction: i.isEven
                ? MessageDirection.incoming
                : MessageDirection.outgoing,
            text: i % 4 == 3 ? '第 $i 条闲聊' : '第 $i 条补丁',
            time: DateTime(2026, 3, 4, 9).add(Duration(minutes: i)),
          ),
      ],
    );

