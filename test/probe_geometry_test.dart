@Tags(<String>['shot'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/services/settings_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';
import 'package:wisp/ui/shell/home_shell.dart';
import 'package:wisp/ui/widgets/wisp_bottom_nav.dart';

import 'support/test_fonts.dart';

/// 把渲染出来的几何逐条打出来，和 `.fig` 读数比，避免靠截图目测。
/// 跑法：flutter test test/probe_geometry_test.dart -r expanded
void main() {
  late String fontFamily;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fontFamily = await loadTestFonts();
  });

  Widget host(AppState state) => ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: WispTheme.light(fontFamily: fontFamily),
          home: const Scaffold(body: HomeShell()),
        ),
      );

  AppState build() {
    final AppState state = AppState()
      ..settings = const WispSettings(
        alias: 'Tyler 的 MacBook',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.desktop,
      );
    final WispDevice peer = WispDevice(
      alias: 'Travis Barker',
      ip: '192.168.1.31',
      fingerprint: 'a' * 32,
      kind: DeviceKind.mobile,
    );
    state.acceptDeviceForTest(peer);
    state.seedConversationForTest(Conversation(
      peerKey: peer.key,
      peerAlias: peer.alias,
      peerIp: peer.ip,
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          direction: MessageDirection.incoming,
          text: 'Hey! Just finished the new backpack design.',
          time: DateTime(2026, 12, 6, 15, 42),
        ),
      ],
    ));
    return state;
  }

  testWidgets('probe', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1112, 690);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final AppState state = build();
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();

    void p(String label, Rect r) => debugPrint(
        'GEOM $label  x=${r.left.toStringAsFixed(1)} y=${r.top.toStringAsFixed(1)} '
        'w=${r.width.toStringAsFixed(1)} h=${r.height.toStringAsFixed(1)}');

    final Rect shell = tester.getRect(find.byType(HomeShell));
    p('shell', shell);

    final Finder rail = find.byType(WispNavRail);
    p('rail', tester.getRect(rail));

    final Finder list = find.byType(MessagesPage);
    p('list', tester.getRect(list));

    // 栏头元素
    final Finder title = find.text('会话');
    if (title.evaluate().isNotEmpty) p('title', tester.getRect(title.first));
    final Finder search = find.byType(TextField);
    if (search.evaluate().isNotEmpty) p('search', tester.getRect(search.first));
    final Finder sortTxt = find.text('排序');
    if (sortTxt.evaluate().isNotEmpty) p('sortLabel', tester.getRect(sortTxt.first));
    final Finder newest = find.text('最新');
    if (newest.evaluate().isNotEmpty) p('sortValue', tester.getRect(newest.first));
    final Finder row = find.text('Travis Barker');
    if (row.evaluate().isNotEmpty) p('rowName', tester.getRect(row.first));
    final Finder summary = find.text('Hey! Just finished the new backpack des…');
    if (summary.evaluate().isNotEmpty) p('rowSummary', tester.getRect(summary.first));

    await tester.tap(find.text('Travis Barker').first);
    await tester.pumpAndSettle();

    p('chatPage', tester.getRect(find.byType(ChatPage)));
    final Finder name = find.text('Travis Barker');
    if (name.evaluate().isNotEmpty) p('chatName', tester.getRect(name.last));
    final Finder status = find.textContaining('在线');
    if (status.evaluate().isNotEmpty) p('chatStatus', tester.getRect(status.first));
    final Finder bubble = find.text('Hey! Just finished the new backpack design.');
    if (bubble.evaluate().isNotEmpty) p('bubbleText', tester.getRect(bubble.first));
    final Finder input = find.byType(TextField);
    if (input.evaluate().isNotEmpty) p('composerField', tester.getRect(input.first));
    final Finder send = find.text('发送');
    if (send.evaluate().isNotEmpty) p('send', tester.getRect(send.first));

    debugPrint('GEOM done');
  });
}
