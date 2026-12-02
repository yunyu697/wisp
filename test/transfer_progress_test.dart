import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';
import 'package:wisp/ui/widgets/transfer_banner.dart';

/// 进度观感统一：接收方向在应用内以前完全看不到进度（只有桌面通知卡），
/// 收发两条路也不在同一种界面元素上。这组测试盯住"进度挂在会话上"。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  TransferSession session({
    String key = 'abc',
    TransferDirection direction = TransferDirection.incoming,
    String alias = '客厅的 Mac mini',
    int sent = 40,
  }) {
    final TransferFile file = TransferFile(id: 'f1', name: 'a.bin', size: 100)
      ..sent = sent;
    return TransferSession(
      id: 's1',
      peerAlias: alias,
      peerIp: '192.168.1.24',
      direction: direction,
      files: <TransferFile>[file],
      status: TransferStatus.active,
      peerFingerprint: key,
    );
  }

  Future<void> pump(
    WidgetTester tester,
    AppState state,
    Widget page, {
    Size size = const Size(1200, 800),
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          home: Scaffold(body: page),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('接收方向的进度条说的是「正在接收」，不显示取消',
      (WidgetTester tester) async {
    await pump(tester, AppState(), TransferBanner(session: session()));

    expect(find.text('正在接收 客厅的 Mac mini 的文件'), findsOneWidget);
    expect(find.textContaining('40%'), findsOneWidget);
    expect(find.byTooltip('取消传输'), findsNothing);
  });

  testWidgets('发送方向的进度条带取消按钮', (WidgetTester tester) async {
    await pump(
      tester,
      AppState(),
      TransferBanner(
        session: session(direction: TransferDirection.outgoing),
        onCancel: () {},
      ),
    );

    expect(find.text('正在发给 客厅的 Mac mini'), findsOneWidget);
    expect(find.byTooltip('取消传输'), findsOneWidget);
  });

  testWidgets('聊天页把收到的传输挂在会话顶部', (WidgetTester tester) async {
    final AppState state = AppState();
    state.seedConversationForTest(Conversation(
      peerKey: 'k' * 64,
      peerAlias: '客厅的 Mac mini',
      peerIp: '192.168.1.24',
    ));
    state.sessions.add(session(key: 'k' * 64));

    await pump(tester, state, ChatPage(peerKey: 'k' * 64, embedded: true));

    expect(find.byType(TransferBanner), findsOneWidget);
    expect(find.text('正在接收 客厅的 Mac mini 的文件'), findsOneWidget);
  });

  testWidgets('会话列表副标题换成进度，一眼看得到在收东西',
      (WidgetTester tester) async {
    final AppState state = AppState();
    state.seedConversationForTest(Conversation(
      peerKey: 'k' * 64,
      peerAlias: '客厅的 Mac mini',
      peerIp: '192.168.1.24',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          direction: MessageDirection.incoming,
          text: '早',
          time: DateTime(2026, 12, 2, 9),
        ),
      ],
    ));
    state.sessions.add(session(key: 'k' * 64));

    await pump(tester, state, const MessagesPage());

    expect(find.text('正在接收 · 40%'), findsOneWidget);
  });
}
