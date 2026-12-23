// WA-34：会话列表的失败态不能只靠颜色。
//
// 红字与黑字对色觉障碍用户只差明度，摘要是整行唯一的状态位——所以失败行
// 必须在文字里写出「失败」，而正常行不能被带上这个前缀。前缀还要放在最
// 前面：窄列里先截消息正文，状态得留住。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/services/desktop_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/messages_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  ChatMessage message(
    String id, {
    required MessageStatus status,
    required String text,
  }) =>
      ChatMessage(
        id: id,
        direction: MessageDirection.outgoing,
        text: text,
        time: DateTime(2026, 12, 19, 10, 30),
        status: status,
      );

  AppState seeded() {
    final AppState state = AppState();
    state.seedConversationForTest(Conversation(
      peerKey: 'f' * 64,
      peerAlias: 'Travis Barker',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        message('m1', status: MessageStatus.sent, text: '收到，我看一下'),
        message('m2', status: MessageStatus.failed, text: '这版图层我拆开了'),
      ],
    ));
    state.seedConversationForTest(Conversation(
      peerKey: 'g' * 64,
      peerAlias: '客厅的 Mac mini',
      peerIp: '192.168.1.20',
      messages: <ChatMessage>[
        message('m3', status: MessageStatus.sent, text: '晚上的录屏发我'),
      ],
    ));
    return state;
  }

  Future<void> pumpList(
    WidgetTester tester,
    AppState state,
    Size logical,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = logical;
    addTearDown(tester.view.reset);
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
  }

  testWidgets('失败会话在摘要前写出「[发送失败]」，正常的会话不带前缀',
      (WidgetTester tester) async {
    await pumpList(tester, seeded(), const Size(1440, 900));

    final Finder failed = find.textContaining('[发送失败]');
    expect(failed, findsOneWidget, reason: '失败行没有文字状态，等于只靠颜色标');

    final Text row = tester.widget<Text>(failed);
    expect(row.data, startsWith('[发送失败] '),
        reason: '前缀要在最前面，窄列截断时才先截消息正文；实际：${row.data}');
    expect(row.data, contains('这版图层我拆开了'),
        reason: '状态之外还得看得见是哪条消息没发出去；实际：${row.data}');

    expect(find.textContaining('[发送失败] 晚上的录屏发我'), findsNothing,
        reason: '正常会话不该被带上失败前缀');
    expect(find.text('晚上的录屏发我'), findsOneWidget,
        reason: '正常会话的摘要保持原样');
  });

  testWidgets('420 手机档窄列下，状态前缀仍完整显示', (WidgetTester tester) async {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
    await pumpList(tester, seeded(), const Size(420, 900));

    final Finder failed = find.textContaining('[发送失败]');
    expect(failed, findsOneWidget, reason: '手机档也必须有文字状态');

    final Text row = tester.widget<Text>(failed);
    expect(row.data, startsWith('[发送失败] '),
        reason: '窄列先截消息正文，状态要留住；实际：${row.data}');
    expect(row.overflow, TextOverflow.ellipsis,
        reason: '窄列只能省略，不能硬切（探针 J9 同口径）');
  });
}
