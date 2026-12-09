import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/services/search_history_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';

/// 最近搜索：词表本身、落盘、以及列表页搜索框聚焦时的内联块。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  group('词表', () {
    test('新的在最前，同一个词不重复（大小写与首尾空格不敏感）', () {
      final AppState state = AppState();
      state.rememberSearch('  照片 ');
      state.rememberSearch('报表');
      state.rememberSearch('照片');

      expect(state.searchHistory, <String>['照片', '报表']);
    });

    test('最多留 8 条，超出把最旧的挤掉', () {
      final AppState state = AppState();
      for (int i = 0; i < 12; i++) {
        state.rememberSearch('词$i');
      }
      expect(state.searchHistory.length, SearchHistoryService.keepLimit);
      expect(state.searchHistory.first, '词11');
      expect(state.searchHistory.last, '词4');
    });

    test('空白词不记', () {
      final AppState state = AppState();
      state.rememberSearch('   ');
      expect(state.searchHistory, isEmpty);
    });

    test('清空后一条不剩', () {
      final AppState state = AppState();
      state.rememberSearch('照片');
      state.clearSearchHistory();
      expect(state.searchHistory, isEmpty);
    });

    test('删一条只动那一条，其余顺序不变', () {
      final AppState state = AppState();
      state.rememberSearch('报表');
      state.rememberSearch('照片');
      state.rememberSearch('明天');
      expect(state.searchHistory, <String>['明天', '照片', '报表']);

      state.removeSearch('照片');
      expect(state.searchHistory, <String>['明天', '报表'],
          reason: '只删指定的那一条，别把整块历史带走');

      state.removeSearch('不存在的词');
      expect(state.searchHistory, <String>['明天', '报表'], reason: '删不存在的词不该有副作用');

      state.removeSearch('   ');
      expect(state.searchHistory, <String>['明天', '报表'], reason: '空白词不算一次删除');
    });

    test('删一条后落盘，读回来还是删过的样子', () async {
      final AppState state = AppState();
      state.rememberSearch('报表');
      state.rememberSearch('照片');
      state.removeSearch('报表');
      // 落盘是 fire-and-forget，等一轮事件循环再读。
      await Future<void>.delayed(Duration.zero);
      expect(await SearchHistoryService().load(), <String>['照片']);
    });
  });

  group('存储', () {
    test('存了能读回来，顺序不变', () async {
      final SearchHistoryService service = SearchHistoryService();
      await service.save(<String>['照片', '补丁记录']);
      expect(await service.load(), <String>['照片', '补丁记录']);
    });

    test('存坏了当没有，不抛异常', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'wisp.search.history.v1': '{不是数组',
      });
      expect(await SearchHistoryService().load(), isEmpty);
    });

    test('空表写盘等于删 key', () async {
      final SearchHistoryService service = SearchHistoryService();
      await service.save(<String>['照片']);
      await service.save(<String>[]);
      expect(await service.load(), isEmpty);
    });
  });

  testWidgets('聚焦空搜索框才显示历史，点一条直接搜，清除后收起', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 420);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    state.acceptDeviceForTest(_device());
    state.seedConversationForTest(_conversation());
    state.rememberSearch('报表');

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

    expect(find.text('最近搜索'), findsNothing, reason: '没聚焦就不该占位');

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsOneWidget);
    expect(find.text('报表'), findsOneWidget);

    await tester.tap(find.text('报表'));
    await tester.pumpAndSettle();
    expect(find.text('没有匹配的会话'), findsOneWidget, reason: '点历史词要真的搜');
    expect(find.text('最近搜索'), findsNothing, reason: '有查询词后历史块收起');

    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsOneWidget, reason: '清空查询词后历史回来');

    await tester.tap(find.text('清除'));
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsNothing);
    expect(state.searchHistory, isEmpty);
  });

  // 最近搜索跨会话共用一份：换个人再回来，刚搜过的词还在，也不按会话分家。
  // 之所以这么定：列表搜索本身就是跨会话的（一次搜的是所有会话），
  // 把历史按人切开，等于把"我刚搜过"这件事绑在某个会话上，反而更难重复用。
  testWidgets('最近搜索全局一份：换会话不清空、不按人分家', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 420);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    state.acceptDeviceForTest(_device());
    state.seedConversationForTest(_conversation());
    state.seedConversationForTest(_otherConversation());
    state.rememberSearch('报表');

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

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    expect(find.text('报表'), findsOneWidget);

    // 进另一个会话再看：词表既没被清空，也没被"当前会话"吃掉。
    await tester.tap(find.text('客厅的 Mac mini'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget, reason: '点行要进得去');
    expect(state.searchHistory, <String>['报表']);

    state.rememberSearch('明天');
    expect(state.searchHistory, <String>['明天', '报表'],
        reason: '两个会话共用同一个词表，不按会话分家');
  });

  testWidgets('悬停才露 ×，点 × 只删那一条，不去搜', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 420);
    addTearDown(tester.view.reset);

    final AppState state = _stateWithWords();

    await tester.pumpWidget(_harness(state));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsOneWidget);

    expect(find.byKey(const ValueKey<String>('history-remove-照片')), findsNothing,
        reason: '指针没进来就不该常驻一排 ×，那会把这一栏变成图标墙');

    final TestGesture mouse =
        await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await tester.pump();
    await mouse.moveTo(tester.getCenter(find.text('照片')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('history-remove-照片')), findsOneWidget,
        reason: '停在那一行才露 ×');
    expect(find.byKey(const ValueKey<String>('history-remove-报表')), findsNothing,
        reason: '没停的行不该跟着露');

    await tester.tap(find.byKey(const ValueKey<String>('history-remove-照片')));
    await tester.pumpAndSettle();

    expect(state.searchHistory, <String>['明天', '报表'],
        reason: '点 × 只该删这一条，别像「清除」一样把历史全抹了');
    expect(find.text('照片'), findsNothing);
    expect(find.text('明天'), findsOneWidget, reason: '别的词还在');
    expect(find.text('最近搜索'), findsOneWidget,
        reason: '点 × 不能顺手把这一行当成"用这个词去搜"');
  });

  testWidgets('键盘落到词行也能删，删完焦点回搜索框', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 420);
    addTearDown(tester.view.reset);

    final AppState state = _stateWithWords();

    await tester.pumpWidget(_harness(state));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();

    // 模拟 Tab 把焦点挪到第一行：块原本只看搜索框焦点，一挪就会整块消失。
    _historyFocus(tester, '报表').requestFocus();
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsOneWidget,
        reason: '焦点在词行上时历史块必须站得住，不然 Tab 过去目标当场没了');
    expect(find.byKey(const ValueKey<String>('history-remove-报表')), findsOneWidget,
        reason: '键盘落上来也要有可删的入口');

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();

    expect(state.searchHistory, <String>['明天', '照片'], reason: 'Delete 删掉聚焦的那一条');
    expect(find.text('报表'), findsNothing);
    expect(tester.widget<EditableText>(find.byType(EditableText).first).focusNode.hasFocus,
        isTrue, reason: '删完焦点该回搜索框，接着还能搜');

    // Esc 也从词行退回搜索框，不穿透到"清空查询词"那一级。
    _historyFocus(tester, '照片').requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(find.byType(EditableText).first).focusNode.hasFocus,
        isTrue);
    expect(find.text('最近搜索'), findsOneWidget, reason: 'Esc 只退一层，不该把历史块也关掉');
  });

  testWidgets('回车/Space 能用词行，和鼠标点一样', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 420);
    addTearDown(tester.view.reset);

    final AppState state = _stateWithWords();

    await tester.pumpWidget(_harness(state));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();

    _historyFocus(tester, '报表').requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('没有匹配的会话'), findsOneWidget,
        reason: '按回车要真的拿这个词去搜，不是只有鼠标点才算数');
    expect(find.text('最近搜索'), findsNothing, reason: '有查询词后历史块收起');
    expect(state.searchHistory, contains('报表'), reason: '用词不等于删词');
  });
}

/// 取某个历史词行自己的焦点节点。
///
/// 不用 `Focus.of(...)`：那会拿到行外面的一个不可聚焦祖先（canRequestFocus=false），
/// 请求过去等于没动，用例会误报成"× 没出现"。
FocusNode _historyFocus(WidgetTester tester, String word) => tester
    .widget<Focus>(find
        .descendant(
          of: find.byKey(ValueKey<String>('history-word-$word')),
          matching: find.byType(Focus),
        )
        .first)
    .focusNode!;

AppState _stateWithWords() {
  final AppState state = AppState();
  state.acceptDeviceForTest(_device());
  state.seedConversationForTest(_conversation());
  state.rememberSearch('报表');
  state.rememberSearch('照片');
  state.rememberSearch('明天');
  return state;
}

Widget _harness(AppState state) => ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        theme: WispTheme.light(),
        home: const Scaffold(body: MessagesPage()),
      ),
    );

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
          id: 'm1',
          direction: MessageDirection.incoming,
          text: '文件已经发过去了',
          time: DateTime(2026, 3, 4, 9, 5),
        ),
      ],
    );

const String _peerKey = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

Conversation _otherConversation() => Conversation(
      peerKey: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      peerAlias: '客厅的 Mac mini',
      peerIp: '192.168.1.32',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'o1',
          direction: MessageDirection.incoming,
          text: '客厅这边的文件也到了',
          time: DateTime(2026, 3, 4, 9, 6),
        ),
      ],
    );