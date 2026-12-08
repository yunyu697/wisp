import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/core/utils/format.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/services/draft_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';

/// 会话功能的四项打磨：列表时间口径、草稿、99+ 徽标、离底新消息提示。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  group('列表时间', () {
    test('今天只给时刻，昨天给字，7 天内给周几，更早给日期', () {
      final DateTime now = DateTime.now();
      final DateTime today = DateTime(now.year, now.month, now.day);

      expect(
        Format.listTime(today.add(const Duration(hours: 9, minutes: 5))),
        '09:05',
      );
      expect(Format.listTime(today.subtract(const Duration(days: 1))), '昨天');

      final DateTime threeDaysAgo = today.subtract(const Duration(days: 3));
      const List<String> names = <String>['一', '二', '三', '四', '五', '六', '日'];
      expect(
        Format.listTime(threeDaysAgo),
        '周${names[threeDaysAgo.weekday - 1]}',
      );

      final DateTime older = today.subtract(const Duration(days: 40));
      expect(
        Format.listTime(older),
        older.year == now.year
            ? '${older.month}月${older.day}日'
            : '${older.year}/${older.month}/${older.day}',
      );

      final DateTime lastYear = DateTime(now.year - 1, 12, 31, 8);
      expect(Format.listTime(lastYear), '${now.year - 1}/12/31');
    });

    test('未来时间按今天处理，不显示负数天', () {
      final DateTime now = DateTime.now();
      final DateTime ahead = now.add(const Duration(seconds: 30));
      expect(Format.listTime(ahead), matches(RegExp(r'^\d{2}:\d{2}$')));
    });
  });

  group('草稿存储', () {
    test('存了能读回来，空串不算草稿', () async {
      final DraftService service = DraftService();
      expect(await service.load(), isEmpty);

      await service.save(<String, String>{'peerA': '写了一半', 'peerB': '   '});
      final Map<String, String> loaded = await service.load();
      expect(loaded, <String, String>{'peerA': '写了一半'});
    });

    test('全空时把整条 key 删掉，不留空 JSON', () async {
      final DraftService service = DraftService();
      await service.save(<String, String>{'peerA': 'abc'});
      await service.save(<String, String>{});

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('wisp.drafts.v1'), isNull);
      expect(await service.load(), isEmpty);
    });

    test('只留最近 20 条，超长文本截到上限', () async {
      final DraftService service = DraftService();
      final Map<String, String> many = <String, String>{
        for (int i = 0; i < 25; i++) 'peer$i': 'd$i',
      };
      many['huge'] = 'x' * (DraftService.draftLimit + 500);
      await service.save(many);

      final Map<String, String> loaded = await service.load();
      expect(loaded.length, DraftService.keepLimit);
      // 最新的那条一定在：淘汰只从老的开始。
      expect(loaded['huge']?.length, DraftService.draftLimit);
      expect(loaded.containsKey('peer0'), isFalse);
    });

    test('存坏的 JSON 返回空表，不抛异常', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'wisp.drafts.v1': '{不是 json',
      });
      expect(await DraftService().load(), isEmpty);
    });
  });

  group('状态层草稿', () {
    test('写入立即可读，空串即清除', () async {
      final AppState state = AppState();
      expect(state.draftOf('peerA'), '');

      state.setMessageDraft('peerA', '你好');
      expect(state.draftOf('peerA'), '你好');

      state.setMessageDraft('peerA', '   ');
      expect(state.draftOf('peerA'), '');
      state.dispose();
    });

    test('删掉会话时草稿一起走', () async {
      final AppState state = AppState();
      state.seedConversationForTest(_conversation(_peerKey, 1));
      state.setMessageDraft(_peerKey, '草稿');

      state.deleteConversation(_peerKey);
      expect(state.draftOf(_peerKey), '');
      expect(state.conversationOf(_peerKey), isNull);
      state.dispose();

      // 落盘里也不能留着：否则重建会话时旧草稿会自己冒出来。
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString('wisp.drafts.v1');
      expect(raw == null || !raw.contains('草稿'), isTrue);
    });
  });

  testWidgets('会话行摘要显示「[草稿]」，没有草稿时显示原摘要', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 400);
    addTearDown(tester.view.reset);

    Future<void> pumpRow({String draft = ''}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: WispTheme.light(),
          home: Scaffold(
            body: ConversationRow(
              conversation: _conversation(_peerKey, 1),
              kind: DeviceKind.mobile,
              online: true,
              selected: false,
              height: 64,
              onTap: () {},
              onMenu: (Offset _) {},
              draft: draft,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pumpRow();
    expect(find.text('这条是我发出去的'), findsOneWidget);
    expect(find.textContaining('[草稿]'), findsNothing);

    await pumpRow(draft: '还没发出去的一句话');
    expect(find.text('[草稿] 还没发出去的一句话'), findsOneWidget);
  });

  testWidgets('未读超过 99 显示 99+，两位数撑成胶囊', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 400);
    addTearDown(tester.view.reset);

    Future<void> pumpRow(int unread) async {
      final Conversation conversation = _conversation(_peerKey, 1);
      conversation.unread = unread;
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
              onTap: () {},
              onMenu: (Offset _) {},
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pumpRow(7);
    expect(find.text('7'), findsOneWidget);

    await pumpRow(150);
    expect(find.text('99+'), findsOneWidget);
    expect(find.text('150'), findsNothing);
  });

  testWidgets('切走再回来，输入框里的草稿还在', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    // 在线才有可用的输入框：断网态下 TextField 是 disabled 的，打不进字。
    state.acceptDeviceForTest(_device(_peerKey));
    state.acceptDeviceForTest(_device(_otherKey));
    state.seedConversationForTest(_conversation(_peerKey, 1));
    state.seedConversationForTest(_conversation(_otherKey, 1));

    Future<void> pumpChat(String peerKey) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: WispTheme.light(),
            home: ChatPage(peerKey: peerKey),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    String inputText() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    await pumpChat(_peerKey);
    await tester.enterText(find.byType(TextField), '写了一半的话');
    await tester.pump(const Duration(milliseconds: 600));

    await pumpChat(_otherKey);
    expect(inputText(), '', reason: '另一个会话不该继承这段草稿');

    await pumpChat(_peerKey);
    expect(inputText(), '写了一半的话');
    expect(find.textContaining('[草稿]'), findsNothing, reason: '聊天页里没有列表摘要行');
  });

  testWidgets('滚离底部后来新消息，浮出「N 条新消息」，点了回底', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(700, 500);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    state.seedConversationForTest(_conversation(_peerKey, 30));

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          home: ChatPage(peerKey: _peerKey),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('条新消息'), findsNothing);

    // reverse 列表：手指往下拖 = 看更早的消息，offset 离开 0。
    await tester.drag(find.byType(ListView), const Offset(0, 260));
    await tester.pumpAndSettle();

    state.seedConversationForTest(_conversation(_peerKey, 31));
    await tester.pumpAndSettle();
    expect(find.text('1 条新消息'), findsOneWidget);

    await tester.tap(find.text('1 条新消息'));
    await tester.pumpAndSettle();
    expect(find.textContaining('条新消息'), findsNothing);

    final ScrollableState scrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).last);
    expect(scrollable.position.pixels, lessThan(1.0));
  });
}

const String _peerKey = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _otherKey = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

WispDevice _device(String peerKey) => WispDevice(
      alias: peerKey == _peerKey ? 'Tyler 的 iPhone' : '客厅的 Mac mini',
      ip: peerKey == _peerKey ? '192.168.1.31' : '192.168.1.32',
      fingerprint: peerKey,
      kind: peerKey == _peerKey ? DeviceKind.mobile : DeviceKind.desktop,
    );

Conversation _conversation(String peerKey, int count) => Conversation(
      peerKey: peerKey,
      peerAlias: peerKey == _peerKey ? 'Tyler 的 iPhone' : '客厅的 Mac mini',
      peerIp: peerKey == _peerKey ? '192.168.1.31' : '192.168.1.32',
      unread: 0,
      messages: <ChatMessage>[
        for (int i = 0; i < count; i++)
          ChatMessage(
            id: '$peerKey-$i',
            direction: i.isEven
                ? MessageDirection.incoming
                : MessageDirection.outgoing,
            text: i == count - 1 ? '这条是我发出去的' : '第 $i 条消息',
            time: DateTime.now().subtract(Duration(minutes: count - i)),
          ),
      ],
    );