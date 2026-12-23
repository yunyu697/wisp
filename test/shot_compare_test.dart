@Tags(<String>['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/services/desktop_service.dart';
import 'package:wisp/services/settings_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/shell/home_shell.dart';

import 'support/test_fonts.dart';

/// 只为本轮对稿服务的临时截图用例（不进版本库的产物在 .shots/）。
/// 跑法：flutter test test/shot_compare_test.dart --update-goldens
void main() {
  late String fontFamily;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDisableShadows = false;
    fontFamily = await loadTestFonts();
  });

  Widget host(AppState state, {ThemeMode mode = ThemeMode.light}) {
    final ThemeData base = mode == ThemeMode.dark
        ? WispTheme.dark(fontFamily: fontFamily)
        : WispTheme.light(fontFamily: fontFamily);
    return ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: base,
        home: const Scaffold(body: HomeShell()),
      ),
    );
  }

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
        ChatMessage(
          id: 'm2',
          direction: MessageDirection.outgoing,
          text: 'Looks great! When can we see it?',
          time: DateTime(2026, 12, 6, 15, 44),
        ),
        ChatMessage(
          id: 'm3',
          direction: MessageDirection.incoming,
          text: 'Sending it over now, let me know what you think.',
          time: DateTime(2026, 12, 6, 15, 46),
        ),
      ],
    ));
    for (final String name in <String>[
      'Alex Morgan',
      'Jamie Chen',
      'Riley Park',
      'Sam Rivera',
    ]) {
      final WispDevice d = WispDevice(
        alias: name,
        ip: '192.168.1.${name.length + 40}',
        fingerprint: name.hashCode.toRadixString(16).padLeft(32, '0'),
        kind: DeviceKind.mobile,
      );
      state.acceptDeviceForTest(d);
      state.seedConversationForTest(Conversation(
        peerKey: d.key,
        peerAlias: d.alias,
        peerIp: d.ip,
        messages: <ChatMessage>[
          ChatMessage(
            id: 'x-${d.key}',
            direction: MessageDirection.incoming,
            text: 'See you tomorrow',
            time: DateTime(2026, 12, 6, 11, 5),
          ),
        ],
      ));
    }
    return state;
  }

  void shadowTest(String name, Size size,
      {ThemeMode mode = ThemeMode.light}) {
    testWidgets(name, (WidgetTester tester) async {
      debugDisableShadows = false;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      // 窄帧（<900）走手机档，显式注入 mobile；宽帧在桌面/手机下都落宽布局。
      if (size.width < 900) {
        DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
        addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
      }
      final AppState state = build();
      await tester.pumpWidget(host(state, mode: mode));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Travis Barker').first);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(HomeShell),
        matchesGoldenFile('../.shots/$name.png'),
      );
      debugDisableShadows = true;
      state.devices.clear();
      state.contacts.clear();
    });
  }

  // 稿 Desktop 帧去掉 Safari 52 之后的真实应用体尺寸。
  shadowTest('shell-1112x690', const Size(1112, 690));
  shadowTest('shell-1112x690-dark', const Size(1112, 690),
      mode: ThemeMode.dark);
  shadowTest('shell-1440x900', const Size(1440, 900));
  shadowTest('shell-390x844', const Size(390, 844));
}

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
