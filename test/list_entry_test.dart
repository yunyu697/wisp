import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/contact.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/contacts_page.dart';
import 'package:wisp/ui/pages/history_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';

/// 自查里挖出来的三处"入口/展示名不副实"：
/// 1. 文件页那三个数字长得像统计，点不动——现在必须是筛选入口；
/// 2. 会话页搜索框写着"搜索联系人、文件或内容"，只搜别名就名不副实；
/// 3. 联系人页只有"一个联系人都没有"时才看得到「立即扫描」。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Future<void> pumpPage(
    WidgetTester tester,
    AppState state,
    Widget page,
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
          home: Scaffold(body: page),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  TransferRecord record({
    required String id,
    required String name,
    required TransferDirection direction,
  }) =>
      TransferRecord(
        id: id,
        peerAlias: direction == TransferDirection.outgoing ? '客厅的 Mac mini' : 'Tyler 的 iPhone',
        direction: direction,
        fileNames: <String>[name],
        bytes: 1024,
        time: DateTime(2026, 12, 2, 10),
        success: true,
      );

  group('文件页统计块当筛选入口', () {
    AppState seeded() {
      final AppState state = AppState();
      state.history.addAll(<TransferRecord>[
        record(
            id: 'r1',
            name: '报告.pdf',
            direction: TransferDirection.outgoing),
        record(
            id: 'r2', name: '截图.png', direction: TransferDirection.incoming),
      ]);
      return state;
    }

    testWidgets('点「发送」只看发出去的，点「接收」只看收到的，再点「全部」复原',
        (WidgetTester tester) async {
      await pumpPage(
          tester, seeded(), const HistoryPage(), const Size(1300, 800));

      expect(find.textContaining('报告.pdf'), findsOneWidget);
      expect(find.textContaining('截图.png'), findsOneWidget);

      await tester.tap(find.text('发送'));
      await tester.pumpAndSettle();
      expect(find.textContaining('报告.pdf'), findsOneWidget);
      expect(find.textContaining('截图.png'), findsNothing);
      expect(find.text('只看我发出去的'), findsOneWidget);

      await tester.tap(find.text('接收'));
      await tester.pumpAndSettle();
      expect(find.textContaining('报告.pdf'), findsNothing);
      expect(find.textContaining('截图.png'), findsOneWidget);
      expect(find.text('只看我收到的'), findsOneWidget);

      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      expect(find.textContaining('报告.pdf'), findsOneWidget);
      expect(find.textContaining('截图.png'), findsOneWidget);
      expect(find.text('按天分组'), findsOneWidget);
    });

    testWidgets('筛选后没有这一类记录时给出明确的空态，而不是一片空白',
        (WidgetTester tester) async {
      final AppState state = AppState();
      state.history.add(record(
          id: 'r1', name: '报告.pdf', direction: TransferDirection.outgoing));
      await pumpPage(tester, state, const HistoryPage(), const Size(1300, 800));

      await tester.tap(find.text('接收'));
      await tester.pumpAndSettle();
      expect(find.text('还没有接收记录'), findsOneWidget);
    });

    testWidgets('窄屏同样有统计块，点得动', (WidgetTester tester) async {
      await pumpPage(
          tester, seeded(), const HistoryPage(), const Size(390, 844));

      await tester.tap(find.text('接收'));
      await tester.pumpAndSettle();
      expect(find.textContaining('截图.png'), findsOneWidget);
      expect(find.textContaining('报告.pdf'), findsNothing);
    });
  });

  group('会话页搜索真的搜内容', () {
    AppState seeded() {
      final AppState state = AppState();
      state.seedConversationForTest(Conversation(
        peerKey: 'a' * 64,
        peerAlias: '阿尔法',
        peerIp: '192.168.1.10',
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm1',
            direction: MessageDirection.outgoing,
            text: '季度报表放这了',
            time: DateTime(2026, 12, 1, 9),
          ),
        ],
      ));
      state.seedConversationForTest(Conversation(
        peerKey: 'b' * 64,
        peerAlias: '贝塔',
        peerIp: '192.168.1.11',
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm2',
            direction: MessageDirection.incoming,
            text: '',
            time: DateTime(2026, 12, 1, 10),
            attachments: <ChatAttachment>[
              ChatAttachment(name: '封面图.png', size: 2048, path: ''),
            ],
          ),
        ],
      ));
      return state;
    }

    testWidgets('按消息正文搜得到，按附件名也搜得到', (WidgetTester tester) async {
      await pumpPage(
          tester, seeded(), const MessagesPage(), const Size(1200, 800));

      expect(find.text('阿尔法'), findsOneWidget);
      expect(find.text('贝塔'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '报表');
      await tester.pumpAndSettle();
      expect(find.text('阿尔法'), findsOneWidget);
      expect(find.text('贝塔'), findsNothing);

      await tester.enterText(find.byType(TextField).first, '封面');
      await tester.pumpAndSettle();
      expect(find.text('阿尔法'), findsNothing);
      expect(find.text('贝塔'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '不存在的东西');
      await tester.pumpAndSettle();
      expect(find.text('阿尔法'), findsNothing);
      expect(find.text('贝塔'), findsNothing);
    });
  });

  group('桌面右键等同长按', () {
    testWidgets('右键会话行弹出「打开会话 / 删除会话」', (WidgetTester tester) async {
      final AppState state = AppState();
      state.seedConversationForTest(Conversation(
        peerKey: 'd' * 64,
        peerAlias: '伽马',
        peerIp: '192.168.1.12',
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm3',
            direction: MessageDirection.outgoing,
            text: '在吗',
            time: DateTime(2026, 12, 1, 11),
          ),
        ],
      ));
      await pumpPage(
          tester, state, const MessagesPage(), const Size(1200, 800));

      await tester.tap(find.text('伽马'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();

      expect(find.text('打开会话'), findsOneWidget);
      expect(find.text('删除会话'), findsOneWidget);
    });

    testWidgets('右键历史记录打开操作面板', (WidgetTester tester) async {
      final AppState state = AppState();
      state.history.add(record(
          id: 'r9', name: '报告.pdf', direction: TransferDirection.outgoing));
      await pumpPage(tester, state, const HistoryPage(), const Size(1300, 800));

      await tester.tap(find.textContaining('报告.pdf'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();

      expect(find.text('再次发送'), findsOneWidget);
      expect(find.text('打开所在目录'), findsOneWidget);
    });
  });

  group('会话分组只按保留状态', () {
    AppState seeded() {
      final AppState state = AppState();
      String key(int i) => String.fromCharCode(0x61 + i) * 64;
      Conversation conv(int i, String alias) => Conversation(
            peerKey: key(i),
            peerAlias: alias,
            peerIp: '192.168.1.${20 + i}',
            messages: <ChatMessage>[
              ChatMessage(
                id: 'm$i',
                direction: MessageDirection.outgoing,
                text: '刚发的第一条',
                time: DateTime(2026, 12, 2, 9 + i),
              ),
            ],
          );

      // 用户明确保留过的熟人。
      state.contacts.add(Contact(
        id: key(0),
        alias: '熟人甲',
        kind: DeviceKind.desktop,
        state: ContactState.kept,
      ));
      state.seedConversationForTest(conv(0, '熟人甲'));
      // 归档的联系人单独一组。
      state.contacts.add(Contact(
        id: key(1),
        alias: '归档乙',
        kind: DeviceKind.mobile,
        state: ContactState.archived,
      ));
      state.seedConversationForTest(conv(1, '归档乙'));
      // 有过往来但没保留：联系人条目在，状态是 temporary。
      state.contacts.add(Contact(
        id: key(2),
        alias: '未保留丙',
        kind: DeviceKind.desktop,
        state: ContactState.temporary,
      ));
      state.seedConversationForTest(conv(2, '未保留丙'));
      // 没有 fingerprint 的老设备：不入簿，也不能掉出列表。
      state.seedConversationForTest(conv(3, '老设备丁'));
      return state;
    }

    testWidgets('列表是一条连续的流：不分三组、每个会话只出现一次', (WidgetTester tester) async {
      await pumpPage(
          tester, seeded(), const MessagesPage(), const Size(1200, 800));

      // 对照稿 `Frame 9` 从 y=142 直接起排，没有分组标题行。
      expect(find.text('保留'), findsNothing);
      expect(find.text('未保留'), findsNothing);
      expect(find.text('已归档'), findsNothing);
      expect(find.text('最近会话'), findsNothing,
          reason: '「最近会话」和「未保留」是同一批人，留两组就是同一状态两种口径');
      // 每个会话只出现一次：归档的仍然在列表里，只是压暗。
      expect(find.text('熟人甲'), findsOneWidget);
      expect(find.text('归档乙'), findsOneWidget);
      expect(find.text('未保留丙'), findsOneWidget);
      expect(find.text('老设备丁'), findsOneWidget);
    });
  });

  group('发送不再跳全屏传输页', () {
    test('send_flow 不再引用 TransferPage', () {
      final String source = File(
        'lib/ui/flows/send_flow.dart',
      ).readAsStringSync();
      expect(source.contains('TransferPage'), isFalse,
          reason: 'Wisp 是聊天形态：进度留在会话里，发送不该把用户拽到全屏页');
    });
  });

  group('联系人页常驻扫描入口', () {    testWidgets('有联系人也看得到「立即扫描网段」', (WidgetTester tester) async {
      final AppState state = AppState();
      state.contacts.add(Contact(
        id: 'c' * 64,
        alias: '客厅的 Mac mini',
        kind: DeviceKind.desktop,
      ));

      await pumpPage(
          tester, state, const ContactsPage(), const Size(1300, 800));

      expect(find.byTooltip('立即扫描网段'), findsOneWidget);
    });
  });
}
