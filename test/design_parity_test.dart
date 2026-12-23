import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/contact.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/services/desktop_service.dart';
import 'package:wisp/ui/pages/send_page.dart';
import 'package:wisp/ui/shell/home_shell.dart';
import 'package:wisp/ui/ant_metrics.dart';
import 'package:wisp/ui/widgets/contact_inspector.dart';
import 'package:wisp/ui/widgets/target_row.dart';
import 'package:wisp/ui/widgets/wisp_bottom_nav.dart';
import 'package:wisp/ui/widgets/wisp_title_bar.dart';

/// 合同同视口实测：Flutter 侧也按 1440 / 420 两档量关键几何，
/// 不靠手写期望值，也不让「稿子过了、实现没量」成为盲区。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Widget host(AppState state) => ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(theme: WispTheme.light(), home: const HomeShell()),
      );

  AppState seeded() {
    final AppState state = AppState();
    final List<List<String>> devices = <List<String>>[
      <String>['客厅的 Mac mini', '192.168.1.24'],
      <String>['Tyler 的 iPhone', '192.168.1.31'],
    ];
    for (final List<String> item in devices) {
      final WispDevice device = WispDevice(
        alias: item[0],
        ip: item[1],
        fingerprint: item[0] == '客厅的 Mac mini' ? 'b' * 32 : 'c' * 32,
        kind: DeviceKind.desktop,
      );
      state.acceptDeviceForTest(device);
      state.contacts.add(Contact(
        id: device.key,
        alias: device.alias,
        kind: device.kind,
        state: ContactState.kept,
      ));
      state.seedConversationForTest(Conversation(
        peerKey: device.key,
        peerAlias: device.alias,
        peerIp: device.ip,
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm-${device.key}',
            direction: MessageDirection.incoming,
            text: '收到，我这边已经跑起来了',
            time: DateTime(2026, 12, 2, 10),
          ),
        ],
      ));
    }
    return state;
  }

  void expectSize(WidgetTester tester, Finder finder, double w, double h,
      {String? reason}) {
    final Rect rect = tester.getRect(finder);
    expect(rect.width, closeTo(w, 1.0), reason: '${reason ?? finder} 宽');
    expect(rect.height, closeTo(h, 1.0), reason: '${reason ?? finder} 高');
  }

  /// 平台判定单一源头是 [DesktopService.platform]：模拟手机档在这里注入 mobile。
  void emulateMobile() {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
  }

  /// 自绘标题栏仅 Windows 渲染；非 Windows 宿主（CI ubuntu）上它收缩成 0 高，
  /// 这条 Windows 几何用例必须显式注入 windows，标题栏才会按 Windows 路径占 32px。
  void emulateWindows() {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.windows);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
  }

  testWidgets('1440：rail 54 / list 337 / 无资料栏 / head 61 / 发送为文字',
      (WidgetTester tester) async {
    emulateWindows();
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('客厅的 Mac mini').first);
    await tester.pumpAndSettle();

    expectSize(tester, find.byType(WispNavRail), AntMetrics.rail,
        900 - WispTitleBar.kTitleBarHeight, reason: '导航轨');
    expectSize(tester, find.byKey(const ValueKey<String>('messages-list')),
        AntMetrics.chatList, 900 - WispTitleBar.kTitleBarHeight,
        reason: '会话列表');
    // 对照稿 1112 = 54 + 337 + 721：桌面不常驻资料栏。
    expect(find.byType(ContactInspector), findsNothing);
    const double headWidth =
        1440 - AntMetrics.rail - AntMetrics.chatList;
    expectSize(tester, find.byKey(const ValueKey<String>('chat-head')),
        headWidth, AntMetrics.chatHead, reason: '聊天头');
    // 稿 `Send message` 是文字，不是方块按钮：36 高、宽度随字号。
    final Rect send =
        tester.getRect(find.byKey(const ValueKey<String>('send-button')));
    expect(send.height, closeTo(36, 1), reason: '发送文字高');
    expect(send.width, greaterThan(24), reason: '发送文字宽');
    expect(find.byType(WispBottomNav), findsNothing);
  });

  testWidgets('1440：联系人列表与会话列表同宽 337 贴轨，标题栏 32，轨内无头像/品牌圆标',
      (WidgetTester tester) async {
    emulateWindows();
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();

    // 自绘标题栏：32 高、贴顶、满宽。
    expectSize(tester, find.byType(WispTitleBar), 1440,
        WispTitleBar.kTitleBarHeight, reason: '标题栏');

    await tester.tap(find.byTooltip('联系人'));
    await tester.pumpAndSettle();

    expectSize(tester, find.byType(WispNavRail), AntMetrics.rail,
        900 - WispTitleBar.kTitleBarHeight, reason: '导航轨');
    final Rect contactsList =
        tester.getRect(find.byKey(const ValueKey<String>('contacts-list')));
    expect(contactsList.width, closeTo(AntMetrics.chatList, 1.0),
        reason: '联系人列表宽');
    expect(contactsList.left, closeTo(AntMetrics.rail, 1.0),
        reason: '联系人列表贴轨左缘');
    expect(contactsList.top, closeTo(WispTitleBar.kTitleBarHeight, 1.0),
        reason: '联系人列表顶缘');

    // 轨内只剩四个导航项（会话 / 联系人 / 文件 / 设置）：品牌圆标与个人头像已删。
    expect(find.byTooltip('会话'), findsOneWidget);
    expect(find.byTooltip('联系人'), findsOneWidget);
    expect(find.byTooltip('文件'), findsOneWidget);
    expect(find.byTooltip('设置'), findsOneWidget);
  });

  testWidgets('1440：设置分类栏贴轨左缘，与会话/联系人列表同一左缘',
      (WidgetTester tester) async {
    emulateWindows();
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();

    final Rect sider =
        tester.getRect(find.byKey(const ValueKey<String>('settings-sider')));
    expect(sider.left, closeTo(AntMetrics.rail, 1.0),
        reason: '设置分类栏贴轨左缘');
    expect(sider.width, closeTo(AntMetrics.settingsRail, 1.0),
        reason: '设置分类栏宽');
  });

  testWidgets('420：底栏 50，列表满宽，聊天头 44 且底栏不消失',
      (WidgetTester tester) async {
    emulateMobile();
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();

    expectSize(tester, find.byType(WispBottomNav), 420,
        AntMetrics.tabBar, reason: '底栏');
    expectSize(tester, find.byKey(const ValueKey<String>('messages-list')),
        420, 900 - AntMetrics.tabBar, reason: '单栏列表');
    expect(find.byType(WispNavRail), findsNothing);

    await tester.tap(find.text('客厅的 Mac mini').first);
    await tester.pumpAndSettle();

    expectSize(tester, find.byKey(const ValueKey<String>('chat-head')), 420,
        AntMetrics.mobileHead, reason: '单栏聊天头');
    final Rect send =
        tester.getRect(find.byKey(const ValueKey<String>('send-button')));
    expect(send.height, closeTo(36, 1), reason: '单栏发送文字高');
    expect(send.width, greaterThan(24), reason: '单栏发送文字宽');
    expectSize(tester, find.byType(WispBottomNav), 420,
        AntMetrics.tabBar, reason: '聊天时底栏仍在');
  });

  testWidgets('900：资料是右侧 320 浮层，可关闭、Esc 可退',
      (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('客厅的 Mac mini').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('联系人资料'));
    await tester.pumpAndSettle();

    final Rect panel = tester.getRect(find.byType(ContactInspector));
    expect(panel.width, closeTo(320, 1));
    expect(panel.right, closeTo(900, 1));
    expect(find.byTooltip('关闭资料'), findsOneWidget);

    await tester.tap(find.byTooltip('关闭资料'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactInspector), findsNothing);

    await tester.tap(find.byTooltip('联系人资料'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ContactInspector), findsNothing);
  });

  testWidgets('420：资料是右侧 340 抽屉，不压成底部弹层',
      (WidgetTester tester) async {
    emulateMobile();
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('客厅的 Mac mini').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('联系人资料'));
    await tester.pumpAndSettle();

    final Rect panel = tester.getRect(find.byType(ContactInspector));
    expect(panel.width, closeTo(340, 1));
    expect(panel.right, closeTo(420, 1));
  });

  testWidgets('搜索 0 命中：显示无匹配并清除搜索，不冒充空库',
      (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'zzz-no-match');
    await tester.pumpAndSettle();

    expect(find.text('没有匹配的会话'), findsOneWidget);
    expect(find.textContaining('还没有会话'), findsNothing);
    expect(find.text('清除搜索'), findsOneWidget);

    await tester.tap(find.text('清除搜索'));
    await tester.pumpAndSettle();
    expect(find.text('客厅的 Mac mini'), findsOneWidget);
  });

  testWidgets('发送是 560 弹层，目标行 48，复用共享 TargetRow',
      (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    final AppState state = seeded();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          home: const Scaffold(body: SendPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Rect sheet = tester.getRect(find.byKey(const ValueKey<String>('send-sheet')));
    expect(sheet.width, closeTo(560, 1));
    expect(sheet.height, lessThanOrEqualTo(868.5));
    expect(find.text('内容'), findsOneWidget);
    expect(find.text('发给谁'), findsOneWidget);
    expect(find.byType(TargetRow), findsNWidgets(2));
    expectSize(tester, find.byType(TargetRow).first, 512, 48,
        reason: '目标行');
  });

  testWidgets('待发清单变化时打开同一张 560 弹层，取消后能再次打开',
      (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    final AppState state = seeded();
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();

    state.addFiles(<TransferFile>[
      TransferFile(id: 'a', name: 'a.txt', size: 3, path: 'C:/a.txt'),
    ]);
    state.composeTick++;
    state.notifyListeners();
    await tester.pumpAndSettle();
    final Rect sheet = tester.getRect(find.byKey(const ValueKey<String>('send-sheet')));
    expect(sheet.width, closeTo(560, 1));
    expect(find.byType(TargetRow), findsNWidgets(2));

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('send-sheet')), findsNothing);

    state.addFiles(<TransferFile>[
      TransferFile(id: 'b', name: 'b.txt', size: 3, path: 'C:/b.txt'),
    ]);
    state.composeTick++;
    state.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('send-sheet')), findsOneWidget);
  });

  testWidgets('桌面平台 899 宽也保持侧栏，不降级成手机底栏',
      (WidgetTester tester) async {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.windows);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(899, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();

    expect(find.byType(WispNavRail), findsOneWidget);
    expect(find.byType(WispBottomNav), findsNothing);
  });
}
