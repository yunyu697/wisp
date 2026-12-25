@Tags(<String>['golden'])
library;

import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/core/utils/format.dart';
import 'package:wisp/models/contact.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/desktop_service.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/services/settings_service.dart';
import 'package:wisp/services/tls_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/contacts_page.dart';
import 'package:wisp/ui/pages/history_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';
import 'package:wisp/ui/pages/send_page.dart';
import 'package:wisp/ui/pages/settings_page.dart';
import 'package:wisp/ui/pages/transfer_page.dart';
import 'package:wisp/ui/shell/home_shell.dart';
import 'package:wisp/ui/widgets/wisp_bottom_nav.dart';

import 'support/t1_assets.dart';
import 'support/test_fonts.dart';

/// 打开真实投影的用例包装：debugDisableShadows 默认是 true，会把
/// boxShadow 画成实心灰块，基准图就丢掉层次信息。用例结束后还原，
/// 否则测试框架会报「painting debug 变量被改动」。
void shadowTest(String description, Future<void> Function(WidgetTester) body,
    {dynamic tags}) {
  testWidgets(description, (WidgetTester tester) async {
    debugDisableShadows = false;
    try {
      await body(tester);
    } finally {
      debugDisableShadows = true;
    }
  }, tags: tags);
}


/// 生成真实渲染截图（golden）。
///
/// 跑法：flutter test test/golden_test.dart --update-goldens
/// 产物：test/goldens/*.png —— Flutter 真实渲染结果，不是设计稿。
///
/// 测试环境默认只有 Ahem 字体（中文和图标都会变成方块），
/// 所以这里显式加载系统中文字体和 Material 图标字体。
void main() {
  late String fontFamily;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // 阴影默认被关掉（会画成实心灰块），基准图要真实投影才能判断层次。
    debugDisableShadows = false;
    fontFamily = await loadTestFonts();
    // 「最近搜索」和草稿都会往 SharedPreferences 里写；基准用例不落盘，
    // 但没这行的话插件缺失会以 MissingPluginException 打断截图。
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // 先于所有截图用例执行，把图标解码进共享 ImageCache；否则深色图标会截成空白。
  shadowTest('预热 t1 图标资源', (WidgetTester tester) async {
    await warmUpT1Icons(tester);
  });

  /// 固定的身份，让截图可复现。
  ///
  /// 生产环境的指纹来自 Random.secure()，每次安装都不同——那是对的，
  /// 但 golden 必须每次渲染出同一张图，所以这里注入一份写死的设置。
  final AppState state = AppState()
    ..settings = const WispSettings(
      alias: 'Tyler 的 MacBook',
      fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
      deviceKind: DeviceKind.desktop,
    )
    // 2.7.0 起设置页的加密行会区分「本机证书／安装包共享证书／没有证书」，
    // 基准图得落在真实会出现的状态上（有证书、已启用），不能落在「未找到证书」。
    ..certFingerprint = '42:df:24:cb:e1:a0:7d:3f:9b:6c:8e:5a:2d:4f:1b:73:'
        '0a:11:22:33:44:55:66:77:88:99:aa:bb:cc:dd:ee:ff'
    ..certSource = WispCertSource.device;

  Widget host(Widget child,
      {ThemeMode mode = ThemeMode.light, AppState? stateOverride}) {
    final ThemeData base = mode == ThemeMode.dark
        ? WispTheme.dark(fontFamily: fontFamily)
        : WispTheme.light(fontFamily: fontFamily);
    return ChangeNotifierProvider<AppState>.value(
      value: stateOverride ?? state,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: base,
        home: Scaffold(body: child),
      ),
    );
  }

  void usePhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    // 平台判定单一源头是 [DesktopService.platform]：手机档必须显式注入 mobile，
    // 不能再靠测试默认 `defaultTargetPlatform`；用例结束复位，避免污染后续用例。
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
    addTearDown(tester.view.reset);
  }

  shadowTest('golden: 联系人', (WidgetTester tester) async {
    usePhone(tester);
    state.acceptDeviceForTest(WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      kind: DeviceKind.mobile,
    ));
    state.acceptDeviceForTest(WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.42',
      fingerprint: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      kind: DeviceKind.desktop,
    ));
    // 联系人 = 真有过往来，不再由「被发现」自动生成；这里显式入簿，
    // 一台保留、一台未保留，分组标题与「发消息」入口一起入镜。
    state.contacts.addAll(<Contact>[
      Contact(
        id: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        alias: 'Tyler 的 iPhone',
        kind: DeviceKind.mobile,
        state: ContactState.kept,
        knownIps: <String>['192.168.1.31'],
      ),
      Contact(
        id: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
        alias: '客厅的 Mac mini',
        kind: DeviceKind.desktop,
        knownIps: <String>['192.168.1.42'],
      ),
    ]);

    await tester.pumpWidget(host(const ContactsPage()));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(ContactsPage), matchesGoldenFile('goldens/18-contacts.png'));

    // 同一造数复采深色：联系人分组标题 / 保留与未保留两态在深色下的明度关系。
    await tester.pumpWidget(host(const ContactsPage(), mode: ThemeMode.dark));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(ContactsPage), matchesGoldenFile('goldens/41-contacts-dark.png'));

    // 共用同一个 state，用完清空，避免影响后续用例。
    state.contacts.clear();
    state.devices.clear();
  });

  shadowTest('golden: 联系人（桌面 1440）', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final AppState desktop = AppState()
      ..settings = const WispSettings(
        alias: 'Tyler 的 MacBook',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.desktop,
      );
    for (final List<String> item in <List<String>>[
      <String>['客厅的 Mac mini', '192.168.1.42', 'b' * 32],
      <String>['Tyler 的 iPhone', '192.168.1.31', 'a' * 32],
      <String>['书房的旧笔记本', '192.168.1.77', 'c' * 32],
    ]) {
      final WispDevice device = WispDevice(
        alias: item[0],
        ip: item[1],
        fingerprint: item[2],
        kind: item[0].contains('iPhone') ? DeviceKind.mobile : DeviceKind.desktop,
      );
      desktop.acceptDeviceForTest(device);
      desktop.contacts.add(Contact(
        id: item[2],
        alias: item[0],
        kind: device.kind,
        state: ContactState.kept,
        knownIps: <String>[item[1]],
        pinned: item[0].contains('Mac mini'),
      ));
    }
    await tester.pumpWidget(host(const ContactsPage(), stateOverride: desktop));
    await tester.pumpAndSettle();
    await tester.tap(find.text('客厅的 Mac mini').first);
    await tester.pumpAndSettle();
    await expectLater(find.byType(ContactsPage),
        matchesGoldenFile('goldens/27-contacts-desktop.png'));

    // 深色复采：宽栏联系人行与右侧资料面板的深色层次。
    await tester.pumpWidget(host(const ContactsPage(),
        stateOverride: desktop, mode: ThemeMode.dark));
    await tester.pumpAndSettle();
    await tester.tap(find.text('客厅的 Mac mini').first);
    await tester.pumpAndSettle();
    await expectLater(find.byType(ContactsPage),
        matchesGoldenFile('goldens/42-contacts-desktop-dark.png'));
    desktop.contacts.clear();
    desktop.devices.clear();
  });

  shadowTest('golden: 文件（桌面 1440）', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final AppState desktop = AppState()
      ..settings = const WispSettings(
        alias: 'Tyler 的 MacBook',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.desktop,
      );
    desktop.history.addAll(<TransferRecord>[
      TransferRecord(
        id: 'h1',
        peerAlias: 'Tyler 的 iPhone',
        direction: TransferDirection.outgoing,
        fileNames: <String>['季度报告.pdf'],
        bytes: 19293798,
        time: DateTime(2026, 12, 2, 10, 30),
        success: true,
      ),
      TransferRecord(
        id: 'h2',
        peerAlias: '客厅的 Mac mini',
        direction: TransferDirection.incoming,
        fileNames: <String>['海边日落.jpg'],
        bytes: 4404019,
        time: DateTime(2026, 12, 2, 9, 12),
        success: true,
      ),
      TransferRecord(
        id: 'h3',
        peerAlias: 'Tyler 的 iPhone',
        direction: TransferDirection.outgoing,
        fileNames: <String>['产品方案 v3.pdf'],
        bytes: 8388608,
        time: DateTime(2026, 12, 1, 18, 40),
        success: true,
      ),
    ]);
    await tester.pumpWidget(host(const HistoryPage(), stateOverride: desktop));
    await tester.pumpAndSettle();
    await expectLater(find.byType(HistoryPage),
        matchesGoldenFile('goldens/28-history-desktop.png'));

    // 深色复采：记录行收发方向色标与文件名单在深色下的对照。
    await tester.pumpWidget(host(const HistoryPage(),
        stateOverride: desktop, mode: ThemeMode.dark));
    await tester.pumpAndSettle();
    await expectLater(find.byType(HistoryPage),
        matchesGoldenFile('goldens/43-history-desktop-dark.png'));
    desktop.history.clear();
  });

  shadowTest('golden: 文件（手机）', (WidgetTester tester) async {
    usePhone(tester);
    final AppState phone = AppState()
      ..settings = const WispSettings(
        alias: 'Tyler 的 iPhone',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.mobile,
      );
    phone.history.addAll(<TransferRecord>[
      TransferRecord(
        id: 'p1',
        peerAlias: '客厅的 Mac mini',
        direction: TransferDirection.incoming,
        fileNames: <String>['海边日落.jpg'],
        bytes: 4404019,
        time: DateTime(2026, 12, 2, 9, 12),
        success: true,
      ),
      TransferRecord(
        id: 'p2',
        peerAlias: '客厅的 Mac mini',
        direction: TransferDirection.outgoing,
        fileNames: <String>['季度报告.pdf'],
        bytes: 19293798,
        time: DateTime(2026, 12, 1, 18, 40),
        success: true,
      ),
    ]);
    await tester.pumpWidget(host(const HistoryPage(), stateOverride: phone));
    await tester.pumpAndSettle();
    await expectLater(find.byType(HistoryPage),
        matchesGoldenFile('goldens/29-history-phone.png'));

    // 深色复采：手机档记录行深色对照。
    await tester.pumpWidget(host(const HistoryPage(),
        stateOverride: phone, mode: ThemeMode.dark));
    await tester.pumpAndSettle();
    await expectLater(find.byType(HistoryPage),
        matchesGoldenFile('goldens/44-history-phone-dark.png'));
    phone.history.clear();
  });

  shadowTest('golden: 设置（桌面 1440）', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(const SettingsPage()));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(SettingsPage),
        matchesGoldenFile('goldens/30-settings-desktop.png'));

    // 深色复采：左分组导航与右内容行在深色下的底色 / 分隔线对照。
    await tester.pumpWidget(host(const SettingsPage(), mode: ThemeMode.dark));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(SettingsPage),
        matchesGoldenFile('goldens/45-settings-desktop-dark.png'));
  });

  // 「外观」分组挂着主题 / 密度两个共享分段控件；此前基准只停在「本机」，
  // 分段规格（灰底容器 + 选中白块 + 软投影）没有一张可对照的真实渲染图。
  shadowTest('golden: 设置·外观分段 1440', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(const SettingsPage()));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(SettingsPage),
        matchesGoldenFile('goldens/37-settings-appearance-1440.png'));

    // 深色复采：主题 / 密度共享分段在深色 track 底与选中白块下的对照。
    await tester.pumpWidget(host(const SettingsPage(), mode: ThemeMode.dark));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.tap(find.text('外观').first);
    await tester.pumpAndSettle();
    await expectLater(find.byType(SettingsPage),
        matchesGoldenFile('goldens/46-settings-appearance-dark.png'));
  });

  shadowTest('golden: 发送', (WidgetTester tester) async {
    usePhone(tester);
    await tester.pumpWidget(host(const SendPage()));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(SendPage), matchesGoldenFile('goldens/02-send.png'));
  });

  shadowTest('golden: 传输', (WidgetTester tester) async {
    usePhone(tester);
    final TransferSession session = TransferSession(
      id: 'g1',
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      direction: TransferDirection.outgoing,
      peerKind: DeviceKind.mobile,
      files: <TransferFile>[
        TransferFile(id: 'f1', name: '海边日落.jpg', size: 4404019)..sent = 4404019,
        TransferFile(id: 'f2', name: '产品方案 v3.pdf', size: 19293798)..sent = 10485760,
      ],
    )..status = TransferStatus.active;

    await tester.pumpWidget(host(TransferPage(session: session)));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(TransferPage), matchesGoldenFile('goldens/03-transfer.png'));
  });

  shadowTest('golden: 设置', (WidgetTester tester) async {
    usePhone(tester);
    await tester.pumpWidget(host(const SettingsPage()));

    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(SettingsPage), matchesGoldenFile('goldens/04-settings.png'));
  });

  shadowTest('golden: 主容器（深色）', (WidgetTester tester) async {
    usePhone(tester);
    await tester.pumpWidget(host(const HomeShell(), mode: ThemeMode.dark));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(HomeShell), matchesGoldenFile('goldens/05-shell-dark.png'));
  });

  // 桌面窗口最窄 420 逻辑像素（原生层 WM_GETMINMAXINFO 限制）。
  // 这两张就是"窄窗口不会错位"的看门狗。
  void useNarrowWindow(WidgetTester tester) {
    tester.view.physicalSize = const Size(840, 1280);
    tester.view.devicePixelRatio = 2.0;
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
    addTearDown(tester.view.reset);
  }

  shadowTest('golden: 窄窗口主容器', (WidgetTester tester) async {
    useNarrowWindow(tester);
    await tester.pumpWidget(host(const HomeShell()));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(HomeShell), matchesGoldenFile('goldens/08-narrow-shell.png'));
  });

  shadowTest('golden: 窄窗口设置', (WidgetTester tester) async {
    useNarrowWindow(tester);
    await tester.pumpWidget(host(const SettingsPage()));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(SettingsPage), matchesGoldenFile('goldens/09-narrow-settings.png'));
  });

  // 横屏：手机横过来（844 × 390 逻辑像素）——应切到侧边导航 + 多栏布局。
  void useLandscape(WidgetTester tester) {
    tester.view.physicalSize = const Size(2532, 1170);
    tester.view.devicePixelRatio = 3.0;
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
    addTearDown(tester.view.reset);
  }

  shadowTest('golden: 主容器（横屏侧栏）', (WidgetTester tester) async {
    useLandscape(tester);
    await tester.pumpWidget(host(const HomeShell()));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(HomeShell), matchesGoldenFile('goldens/10-shell-landscape.png'));
  });

  shadowTest('golden: 设置（横屏双列）', (WidgetTester tester) async {
    useLandscape(tester);
    await tester.pumpWidget(host(const SettingsPage()));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(SettingsPage), matchesGoldenFile('goldens/11-settings-landscape.png'));
  });

  shadowTest('golden: 发送（横屏双列）', (WidgetTester tester) async {
    useLandscape(tester);
    state.acceptDeviceForTest(WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      kind: DeviceKind.mobile,
    ));
    state.acceptDeviceForTest(WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.42',
      fingerprint: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      kind: DeviceKind.desktop,
    ));
    await tester.pumpWidget(host(const SendPage()));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(SendPage), matchesGoldenFile('goldens/13-send-landscape.png'));
    state.devices.clear();
  });

  // 消息列表：会话行 + 未读角标 + 在线小绿点。
  //
  // 行内时间现在走 `Format.listTime`，今天那一档直接画 `HH:mm`——跟着真实
  // 时钟走的话这张图每分钟都要重录。所以把 `Format.now` 钉在一个固定时刻，
  // 消息时间再从它往前推几秒，渲染结果就永远一致。
  shadowTest('golden: 消息列表', (WidgetTester tester) async {
    usePhone(tester);
    final DateTime now = DateTime(2026, 3, 4, 9, 5);
    Format.now = () => now;
    addTearDown(() => Format.now = DateTime.now);
    state.acceptDeviceForTest(WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      kind: DeviceKind.mobile,
    ));
    state.acceptDeviceForTest(WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.42',
      fingerprint: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      kind: DeviceKind.desktop,
    ));
    state.seedConversationForTest(Conversation(
      peerKey: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      unread: 2,
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          direction: MessageDirection.outgoing,
          text: '把刚才那段命令发我一下',
          time: now.subtract(const Duration(seconds: 20)),
        ),
        ChatMessage(
          id: 'm2',
          direction: MessageDirection.incoming,
          text: 'flutter test --exclude-tags golden',
          time: now.subtract(const Duration(seconds: 5)),
        ),
      ],
    ));
    state.seedConversationForTest(Conversation(
      peerKey: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      peerAlias: '客厅的 Mac mini',
      peerIp: '192.168.1.42',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm3',
          direction: MessageDirection.incoming,
          text: '收到，我这边已经跑起来了',
          time: now.subtract(const Duration(seconds: 30)),
        ),
      ],
    ));

    await tester.pumpWidget(host(const MessagesPage()));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MessagesPage), matchesGoldenFile('goldens/16-messages.png'));

    // 深色复采：会话行未读角标 / 在线点 / 摘要文字在深色下的对照。
    await tester.pumpWidget(host(const MessagesPage(), mode: ThemeMode.dark));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MessagesPage), matchesGoldenFile('goldens/47-messages-dark.png'));

    // 共用一个 state，用完清空，避免污染后面的用例。
    state.conversations.clear();
    state.devices.clear();
  });

  // 三栏聊天主场：这是本轮改造的主界面，必须有一张真实渲染的基准图。
  // 之前的截图最宽只到 800×600（走单栏分支），三栏布局等于零覆盖。
  // 时间全部写死，否则气泡上的时钟会让基准图每分钟变一次。
  shadowTest('golden: 三栏聊天主场（1440x900）', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final AppState three = AppState()
      ..settings = const WispSettings(
        alias: 'Tyler 的 MacBook',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.desktop,
      );
    three.acceptDeviceForTest(WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      kind: DeviceKind.mobile,
    ));
    three.acceptDeviceForTest(WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.42',
      fingerprint: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      kind: DeviceKind.desktop,
    ));
    final DateTime t = DateTime(2026, 1, 1, 10, 30);
    // 联系人只代表「有过往来」：iPhone 被用户保留，Mac mini 还没保留。
    // 这张图要同时给出「保留 / 未保留」两组，而不是把两台都摆成同一态。
    three.contacts.addAll(<Contact>[
      Contact(
        id: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        alias: 'Tyler 的 iPhone',
        kind: DeviceKind.mobile,
        state: ContactState.kept,
        knownIps: <String>['192.168.1.31'],
      ),
      Contact(
        id: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
        alias: '客厅的 Mac mini',
        kind: DeviceKind.desktop,
        knownIps: <String>['192.168.1.42'],
      ),
    ]);
    three.seedConversationForTest(Conversation(
      peerKey: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          direction: MessageDirection.outgoing,
          text: '把昨天拍的照片发我一下',
          time: t,
        ),
        ChatMessage(
          id: 'm2',
          direction: MessageDirection.incoming,
          text: '好，三张一起发，注意查收',
          time: t.add(const Duration(minutes: 1)),
        ),
        ChatMessage(
          id: 'files-3',
          direction: MessageDirection.incoming,
          text: '',
          time: t.add(const Duration(minutes: 2)),
          attachments: <ChatAttachment>[
            const ChatAttachment(
                name: '海边.jpg', size: 2483000, path: '', mime: 'image/jpeg'),
            const ChatAttachment(
                name: '报价.pdf', size: 184000, path: '', mime: 'application/pdf'),
            const ChatAttachment(
                name: '录音.m4a', size: 942000, path: '', mime: 'audio/mp4'),
          ],
        ),
      ],
    ));
    three.seedConversationForTest(Conversation(
      peerKey: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      peerAlias: '客厅的 Mac mini',
      peerIp: '192.168.1.42',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm3',
          direction: MessageDirection.incoming,
          text: '构建跑完了，全绿',
          time: t.subtract(const Duration(hours: 1)),
        ),
      ],
    ));

    await tester.pumpWidget(
        host(const MessagesPage(), stateOverride: three));
    await tester.pump(const Duration(milliseconds: 900));

    // 选中第一个会话，中栏消息流 + 右栏身份卡才会出现。
    await tester.tap(find.text('Tyler 的 iPhone').first);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));

    // 出现两次：左栏会话摘要 + 中栏折叠附件卡。
    expect(find.text('共 3 个文件'), findsNWidgets(2),
        reason: '三栏截图里应该能看到默认折叠的附件卡');
    await expectLater(find.byType(MessagesPage),
        matchesGoldenFile('goldens/17-three-column.png'));

    // 深色三栏消息页（不含侧轨）：气泡 / 附件卡 / 身份卡的深色明度对照。
    await tester.pumpWidget(host(const MessagesPage(),
        stateOverride: three, mode: ThemeMode.dark));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tyler 的 iPhone').first);
    await tester.pumpAndSettle();
    await expectLater(find.byType(MessagesPage),
        matchesGoldenFile('goldens/48-three-column-dark.png'));

    // 微信化 1440 还要求左侧 56 纯图标轨在场，单截 MessagesPage 看不到它。
    await tester.pumpWidget(host(const HomeShell(), stateOverride: three));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tyler 的 iPhone').first);
    await tester.pumpAndSettle();
    await expectLater(find.byType(HomeShell),
        matchesGoldenFile('goldens/19-shell-three-column.png'));

    // 深色三栏此前没有基准图。右栏底色换档之后，深色下的「栏与卡」明度
    // 关系也变了，不补一张就等于没验。
    await tester.pumpWidget(
        host(const HomeShell(), stateOverride: three, mode: ThemeMode.dark));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tyler 的 iPhone').first);
    await tester.pumpAndSettle();
    await expectLater(find.byType(HomeShell),
        matchesGoldenFile('goldens/20-shell-three-column-dark.png'));
  });

  // 搜索命中：列表行要把「命中的那句话」顶到摘要位，点进去只列命中的消息。
  // 这两步是同一个功能的两半，分开截两张图，缺一张就等于没验。
  shadowTest('golden: 搜索命中 1440', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final DateTime now = DateTime(2026, 3, 4, 9, 5);
    Format.now = () => now;
    addTearDown(() => Format.now = DateTime.now);

    final AppState search = AppState()
      ..settings = const WispSettings(
        alias: 'Tyler 的 MacBook',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.desktop,
      );
    search.acceptDeviceForTest(WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      kind: DeviceKind.mobile,
    ));
    search.acceptDeviceForTest(WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.42',
      fingerprint: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      kind: DeviceKind.desktop,
    ));
    search.seedConversationForTest(Conversation(
      peerKey: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        ChatMessage(
          id: 's1',
          direction: MessageDirection.outgoing,
          text: '把昨天拍的照片发我一下',
          time: now.subtract(const Duration(minutes: 30)),
        ),
        ChatMessage(
          id: 's2',
          direction: MessageDirection.incoming,
          text: '好，三张一起发，注意查收',
          time: now.subtract(const Duration(minutes: 20)),
        ),
      ],
    ));
    search.seedConversationForTest(Conversation(
      peerKey: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      peerAlias: '客厅的 Mac mini',
      peerIp: '192.168.1.42',
      messages: <ChatMessage>[
        ChatMessage(
          id: 's3',
          direction: MessageDirection.incoming,
          text: '构建跑完了，全绿',
          time: now.subtract(const Duration(hours: 1)),
        ),
      ],
    ));

    await tester.pumpWidget(host(const HomeShell(), stateOverride: search));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '照片');
    await tester.pump(const Duration(milliseconds: 400));
    // 只留命中那一个会话；行摘要此刻是「把昨天拍的照片发我一下」，
    // 而不是最新一条「好，三张一起发，注意查收」。
    expect(find.text('好，三张一起发，注意查收'), findsNothing);
    await expectLater(find.byType(HomeShell),
        matchesGoldenFile('goldens/31-search-hit-list.png'));

    await tester.tap(find.text('把昨天拍的照片发我一下'));
    await tester.pumpAndSettle();
    expect(find.text('命中 1 条'), findsOneWidget, reason: '两条里只命中一条');
    await expectLater(find.byType(HomeShell),
        matchesGoldenFile('goldens/32-search-hit-chat.png'));
  });

  // 命中不止一条时搜索栏多出「上一条 / 下一条」和位置计数：
  // 这几件东西只有多条命中才出现，单独留一张基准看图。
  shadowTest('golden: 命中跳转 1440', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final DateTime now = DateTime(2026, 3, 4, 9, 5);
    Format.now = () => now;
    addTearDown(() => Format.now = DateTime.now);

    final AppState jump = AppState()
      ..settings = const WispSettings(
        alias: 'Tyler 的 MacBook',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.desktop,
      );
    jump.acceptDeviceForTest(WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      kind: DeviceKind.mobile,
    ));
    jump.seedConversationForTest(Conversation(
      peerKey: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'j1',
          direction: MessageDirection.outgoing,
          text: '把昨天拍的照片发我一下',
          time: now.subtract(const Duration(minutes: 50)),
        ),
        ChatMessage(
          id: 'j2',
          direction: MessageDirection.incoming,
          text: '好，三张一起发，注意查收',
          time: now.subtract(const Duration(minutes: 45)),
        ),
        ChatMessage(
          id: 'j3',
          direction: MessageDirection.outgoing,
          text: '这张构图不错',
          time: now.subtract(const Duration(minutes: 40)),
        ),
        ChatMessage(
          id: 'j4',
          direction: MessageDirection.incoming,
          text: '上周那批照片我还没修',
          time: now.subtract(const Duration(minutes: 35)),
        ),
        ChatMessage(
          id: 'j5',
          direction: MessageDirection.outgoing,
          text: '不着急，先挑能用的',
          time: now.subtract(const Duration(minutes: 30)),
        ),
        ChatMessage(
          id: 'j6',
          direction: MessageDirection.incoming,
          text: '照片原图在移动硬盘里',
          time: now.subtract(const Duration(minutes: 25)),
        ),
      ],
    ));

    await tester.pumpWidget(host(const HomeShell(), stateOverride: jump));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '照片');
    await tester.pump(const Duration(milliseconds: 400));
    // 行摘要取最新那条命中。
    await tester.tap(find.textContaining('照片原图在移动硬盘里'));
    await tester.pumpAndSettle();

    expect(find.text('命中 3 条'), findsOneWidget);
    // 第一次跳落到最新的一条命中，再往上走一格就是「第 2 / 3 条」。
    await tester.tap(find.byTooltip('上一条命中'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('上一条命中'));
    await tester.pumpAndSettle();
    expect(find.text('第 2 / 3 条'), findsOneWidget);

    await expectLater(find.byType(HomeShell),
        matchesGoldenFile('goldens/33-search-jump-1440.png'));
  });

  // 搜索框拿到焦点、还没敲字时才出现的「最近搜索」内联块。
  shadowTest('golden: 最近搜索 1440', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final DateTime now = DateTime(2026, 3, 4, 9, 5);
    Format.now = () => now;
    addTearDown(() => Format.now = DateTime.now);

    final AppState recent = AppState()
      ..settings = const WispSettings(
        alias: 'Tyler 的 MacBook',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.desktop,
      );
    recent.acceptDeviceForTest(WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      kind: DeviceKind.mobile,
    ));
    recent.seedConversationForTest(Conversation(
      peerKey: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'r1',
          direction: MessageDirection.incoming,
          text: '照片原图在移动硬盘里',
          time: now.subtract(const Duration(minutes: 25)),
        ),
      ],
    ));
    recent.rememberSearch('照片');
    recent.rememberSearch('补丁记录');
    recent.rememberSearch('移动硬盘');

    await tester.pumpWidget(host(const HomeShell(), stateOverride: recent));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField).first);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('最近搜索'), findsOneWidget);
    expect(find.text('补丁记录'), findsOneWidget);

    await expectLater(find.byType(HomeShell),
        matchesGoldenFile('goldens/34-recent-search-1440.png'));
  });

  // 本轮三条 P1 的真实渲染看门狗：资料右浮层 / 搜索无匹配 / 发送 560 弹层。
  AppState p1State() {
    final AppState s = AppState()
      ..settings = const WispSettings(
        alias: 'Tyler 的 MacBook',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.desktop,
      );
    for (final List<String> item in <List<String>>[
      <String>['客厅的 Mac mini', '192.168.1.42', 'b' * 32],
      <String>['Tyler 的 iPhone', '192.168.1.31', 'c' * 32],
    ]) {
      final WispDevice device = WispDevice(
        alias: item[0],
        ip: item[1],
        fingerprint: item[2],
        kind: DeviceKind.desktop,
      );
      s.acceptDeviceForTest(device);
      s.contacts.add(Contact(
        id: device.key,
        alias: device.alias,
        kind: device.kind,
        state: ContactState.kept,
        knownIps: <String>[device.ip],
      ));
      s.seedConversationForTest(Conversation(
        peerKey: device.key,
        peerAlias: device.alias,
        peerIp: device.ip,
        messages: <ChatMessage>[
          ChatMessage(
            id: 'p1-${device.key}',
            direction: MessageDirection.incoming,
            text: '构建跑完了，全绿',
            time: DateTime(2026, 1, 1, 10, 30),
          ),
        ],
      ));
    }
    return s;
  }

  shadowTest('golden: 搜索无匹配 900', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(const MessagesPage(), stateOverride: p1State()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'zzz-no-match');
    await tester.pumpAndSettle();
    await expectLater(find.byType(MessagesPage),
        matchesGoldenFile('goldens/22-search-empty-900.png'));
  });

  shadowTest('golden: 发送 560 弹层 1440', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
        host(const SendPage(), stateOverride: p1State()));
    await tester.pumpAndSettle();
    await expectLater(find.byType(SendPage),
        matchesGoldenFile('goldens/23-send-1440.png'));
  });

  shadowTest('golden: 接收弹层 460 单卡', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final AppState s = p1State();
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
      value: s,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: WispTheme.light(fontFamily: fontFamily),
        home: const HomeShell(),
      ),
    ));
    await tester.pump();
    s.handleIncomingRequest(IncomingRequest(
      sender: WispDevice(
        alias: '客厅的 Mac mini',
        ip: '192.168.1.42',
        fingerprint: 'b' * 32,
        port: 53317,
        https: false,
      ),
      files: <TransferFile>[
        TransferFile(id: 'r1', name: '海边.jpg', size: 2483000),
        TransferFile(id: 'r2', name: '行程.pdf', size: 384200),
      ],
    ));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('接收'), findsOneWidget);
    await expectLater(find.byType(Overlay).last,
        matchesGoldenFile('goldens/24-incoming-460.png'));
    s.rejectIncoming();
    await tester.pumpAndSettle();
  });

  // 2.6.5：多附件消息的二级弹层（消息菜单 →「附件操作」→ 逐条文件）。
  // 造数刻意做成「一个文件在、两个不在」：一张图里同时给出「本机可打开」
  // （复制 / 打开 / 定位三个钮）与「文件已不在本机」（只剩复制）两种行态。
  // 这一层此前从没上过屏——普查里没有任何一条消息带 2 个以上附件。
  AppState bundleState(File kept) {
    final AppState s = p1State();
    final Conversation conv = s.conversations.first;
    conv.messages.add(ChatMessage(
      id: 'golden-bundle',
      direction: MessageDirection.incoming,
      text: '',
      time: DateTime(2026, 1, 1, 10, 32),
      attachments: <ChatAttachment>[
        ChatAttachment(
          name: '报价-2026Q4.pdf',
          size: 184000,
          path: kept.path,
          mime: 'application/pdf',
        ),
        const ChatAttachment(
            name: '海边.jpg', size: 2483000, path: '', mime: 'image/jpeg'),
        const ChatAttachment(
            name: '录音.m4a', size: 942000, path: '', mime: 'audio/mp4'),
      ],
    ));
    s.notifyListeners();
    return s;
  }

  Future<void> openAttachmentSheet(
      WidgetTester tester, AppState s, String alias) async {
    await tester.pumpWidget(host(const HomeShell(), stateOverride: s));
    await tester.pumpAndSettle();
    await tester.tap(find.text(alias).first);
    await tester.pumpAndSettle();
    final Finder card = find.descendant(
      of: find.byWidgetPredicate(
          (Widget w) => w.runtimeType.toString() == 'AttachmentBundle'),
      matching: find.text('共 3 个文件'),
    );
    expect(card, findsWidgets, reason: '折叠附件卡必须在会话里');
    // 纯附件消息没有气泡，长按入口只能挂在附件卡上（2.6.5 补的就是这条）。
    await tester.longPress(card.last);
    await tester.pumpAndSettle();
    expect(find.text('附件操作'), findsOneWidget,
        reason: '纯附件消息长按必须开得出菜单');
    await tester.tap(find.text('附件操作'));
    await tester.pumpAndSettle();
    expect(find.text('附件（3）'), findsOneWidget);
  }

  shadowTest('golden: 附件动作弹层 1440', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final File kept = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}wisp-golden-quote.pdf')
      ..writeAsBytesSync(List<int>.filled(2048, 7));
    addTearDown(() {
      if (kept.existsSync()) kept.deleteSync();
    });
    final AppState s = bundleState(kept);
    await openAttachmentSheet(tester, s, s.conversations.first.peerAlias);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/35-attachment-actions-1440.png'));
  });

  shadowTest('golden: 附件动作弹层 900', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final File kept = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}wisp-golden-quote.pdf')
      ..writeAsBytesSync(List<int>.filled(2048, 7));
    addTearDown(() {
      if (kept.existsSync()) kept.deleteSync();
    });
    final AppState s = bundleState(kept);
    await openAttachmentSheet(tester, s, s.conversations.first.peerAlias);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/36-attachment-actions-900.png'));
  });

  shadowTest('golden: 联系人指针菜单 900', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(const ContactsPage(), stateOverride: p1State()));
    await tester.pumpAndSettle();
    final Offset row = tester.getCenter(find.text('客厅的 Mac mini').first);
    // 桌面会话/联系人栏固定 280 宽：右键必须落在栏内，右侧资料面板不接这一手。
    await tester.tapAt(Offset(250, row.dy), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('打开会话'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/26-contacts-menu-900.png'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  });

  // 资料抽屉此前只有矩形/存在性断言，没有像素看门狗：右浮层（900）与
  // 窄抽屉（420）两种落地形态各补一张，后续抽屉样式回归会被基准拦住。
  shadowTest('golden: 资料浮层 900', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(const HomeShell(), stateOverride: p1State()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('客厅的 Mac mini').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('联系人资料'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('关闭资料'), findsOneWidget);
    // 浮层是路由 overlay，不在 HomeShell 渲染边界里，必须截整棵 MaterialApp。
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/38-inspector-overlay-900.png'));
  });

  shadowTest('golden: 资料抽屉 420', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(const HomeShell(), stateOverride: p1State()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('客厅的 Mac mini').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('联系人资料'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('关闭资料'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/39-inspector-drawer-420.png'));
  });

  // 网络组「发现方式」分段（自动/组播/扫描）此前没有独立基准：共享分段的
  // 主题选项已由 37 覆盖，这里补该场景在网络分组下的真实渲染图。
  shadowTest('golden: 网络·发现方式分段 1440', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(const SettingsPage()));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.tap(find.byKey(const ValueKey<String>('settings-cat-1')));
    await tester.pumpAndSettle();
    await expectLater(find.byType(SettingsPage),
        matchesGoldenFile('goldens/40-discovery-mode-1440.png'));
  });

  // 最小窗口看门狗：桌面窗口最低 900×600，必须保持侧栏两栏，
  // 不能再落回 420 宽的手机底栏。高度 600 下列表可滚，只守不溢出。
  shadowTest('golden: 桌面最小窗口 900x600', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(const HomeShell()));
    await tester.pump(const Duration(milliseconds: 900));

    expect(tester.takeException(), isNull);
    expect(find.byType(WispBottomNav), findsNothing);

    await expectLater(
        find.byType(HomeShell), matchesGoldenFile('goldens/14-min-window.png'));
  });
}
