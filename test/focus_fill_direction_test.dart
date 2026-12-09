import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_colors.dart';
import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';

/// 把"聚焦比底更显眼"这条口径做成会红的门。
///
/// 2.5.15 修过一次方向反了的病：列表搜索框的底是 #EEEEEE，聚焦色却借了
/// 输入框的 #F0F0F0，点进去反而变亮。当时只把这一处改对，规则还写在注释里，
/// 谁再借一次邻近令牌照样能过。这个文件分两层守：
///
/// 1. 令牌层读 [WispColors.relativePairs]，逐对验方向与档差；同时扫
///    app_colors.dart，凡 `…Focus` / `…Sunken` 结尾的常量都必须登记，
///    新聚焦色忘记回答"它压在哪个底上"就红。
/// 2. 控件层在亮/暗两套主题下分别取真实渲染出来的填充色，验同一件事——
///    改对了令牌但用错了地方（借用邻近令牌）一样红。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  int channel(Color c, String ch) => switch (ch) {
        'r' => (c.r * 255).round(),
        'g' => (c.g * 255).round(),
        _ => (c.b * 255).round(),
      };

  /// 同一件事的判据：浅色下更暗、深色下更亮，三通道同向且至少差一档。
  ///
  /// [exactStep] 给定时还要求档差正好等于它——令牌对之间是同一档差，
  /// 控件侧只要求"看得见"（会话内搜索框压在 surface 上，是一档半）。
  void expectFocused(Color base, Color focused, Brightness brightness,
      {required String label, int? exactStep, int minStep = 10}) {
    for (final String ch in <String>['r', 'g', 'b']) {
      final int d = channel(focused, ch) - channel(base, ch);
      if (exactStep != null) {
        expect(d, exactStep == 0 ? d : (brightness == Brightness.light ? -exactStep : exactStep),
            reason: '$label：$ch 通道档差应是 $exactStep，实为 $d');
      } else {
        expect(d.abs(), greaterThanOrEqualTo(minStep),
            reason: '$label：$ch 通道差 $d，不到一档，等于没反馈');
      }
      if (brightness == Brightness.light) {
        expect(d, lessThan(0), reason: '$label：浅色下聚焦要比底更深，不能变亮');
      } else {
        expect(d, greaterThan(0), reason: '$label：深色下聚焦要比底更亮，不能变暗');
      }
    }
    final double lb = base.computeLuminance();
    final double lf = focused.computeLuminance();
    expect(
      brightness == Brightness.light ? lf < lb : lf > lb,
      isTrue,
      reason: '$label：亮度方向反了（底 $base / 聚焦 $focused）',
    );
  }

  Brightness brightnessOfName(String name) =>
      name.startsWith('dark') ? Brightness.dark : Brightness.light;

  group('令牌层', () {
    test('每对相对色方向正确、档差 10', () {
      expect(WispColors.relativePairs, isNotEmpty);
      for (final WispColorPair pair in WispColors.relativePairs) {
        expectFocused(pair.base, pair.focus, brightnessOfName(pair.baseName),
            label: pair.toString(), exactStep: 10);
      }
    });

    test('app_colors.dart 里每个 …Focus / …Sunken 常量都登记了基底', () {
      final String source =
          File('lib/core/design/app_colors.dart').readAsStringSync();
      final RegExp decl = RegExp(r'static const Color (\w+) = Color\(0x');
      final Set<String> declared = <String>{
        for (final RegExpMatch m in decl.allMatches(source))
          if (m.group(1)!.endsWith('Focus') || m.group(1)!.endsWith('Sunken'))
            m.group(1)!,
      };
      expect(declared, isNotEmpty, reason: '扫不到常量说明正则失效了，别当成"没有"');
      final Set<String> registered = <String>{
        for (final WispColorPair p in WispColors.relativePairs) ...<String>[
          p.baseName,
          p.focusName,
        ],
      };
      expect(declared.difference(registered), isEmpty,
          reason: '有聚焦色没在 relativePairs 里登记自己的底：'
              '${declared.difference(registered).join("、")}');
    });
  });

  group('控件层', () {
    Future<AppState> pumpList(WidgetTester tester, Brightness brightness) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(337, 420);
      addTearDown(tester.view.reset);

      final AppState state = AppState();
      final WispDevice device = WispDevice(
        alias: '客厅的 Mac mini',
        ip: '192.168.1.42',
        fingerprint: 'c' * 32,
        kind: DeviceKind.desktop,
      );
      state.acceptDeviceForTest(device);
      state.seedConversationForTest(Conversation(
        peerKey: device.key,
        peerAlias: device.alias,
        peerIp: device.ip,
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm1',
            direction: MessageDirection.incoming,
            text: '第 1 条记录',
            time: DateTime(2026, 3, 4, 9),
          ),
        ],
      ));

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: brightness == Brightness.dark
                ? WispTheme.dark()
                : WispTheme.light(),
            home: const Scaffold(body: MessagesPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return state;
    }

    Future<void> pumpChat(WidgetTester tester, Brightness brightness) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(900, 700);
      addTearDown(tester.view.reset);

      final AppState state = AppState();
      final WispDevice device = WispDevice(
        alias: '客厅的 Mac mini',
        ip: '192.168.1.42',
        fingerprint: 'd' * 32,
        kind: DeviceKind.desktop,
      );
      state.acceptDeviceForTest(device);
      state.seedConversationForTest(Conversation(
        peerKey: device.key,
        peerAlias: device.alias,
        peerIp: device.ip,
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm1',
            direction: MessageDirection.incoming,
            text: '这句话里有密钥这个词',
            time: DateTime(2026, 3, 4, 9),
          ),
        ],
      ));

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: brightness == Brightness.dark
                ? WispTheme.dark()
                : WispTheme.light(),
            home: Scaffold(body: ChatPage(peerKey: device.key)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // 桌面进来就把焦点放进输入框；先让它走，下面才好比较两种态。
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    }

    Color listSearchFill(WidgetTester tester) {
      final DecoratedBox box =
          tester.widget<DecoratedBox>(find.byKey(const ValueKey<String>('list-search-box')));
      return (box.decoration as BoxDecoration).color!;
    }

    Color composerFill(WidgetTester tester) {
      final TextField field = tester.widget<TextField>(find.descendant(
        of: find.byKey(const ValueKey<String>('composer')),
        matching: find.byType(TextField),
      ));
      return field.decoration!.fillColor!;
    }

    Color chatSearchFill(WidgetTester tester) {
      final Container box = tester
          .widget<Container>(find.byKey(const ValueKey<String>('chat-search-bar')));
      return (box.decoration as BoxDecoration).color!;
    }

    for (final Brightness brightness in <Brightness>[
      Brightness.light,
      Brightness.dark,
    ]) {
      final String tone = brightness == Brightness.dark ? '深色' : '浅色';

      testWidgets('$tone：列表搜索框点进去比原来的底更显眼', (WidgetTester tester) async {
        await pumpList(tester, brightness);
        final Color idle = listSearchFill(tester);

        await tester.tap(find.byType(TextField).first);
        await tester.pumpAndSettle();
        final Color focused = listSearchFill(tester);

        expect(focused, isNot(idle), reason: '聚焦了却一点没变，等于没有反馈');
        expectFocused(idle, focused, brightness, label: '列表搜索框');
      });

      testWidgets('$tone：聊天输入框聚焦后比未聚焦更显眼', (WidgetTester tester) async {
        await pumpChat(tester, brightness);
        final Color idle = composerFill(tester);

        await tester.tap(find.descendant(
          of: find.byKey(const ValueKey<String>('composer')),
          matching: find.byType(TextField),
        ));
        await tester.pumpAndSettle();
        final Color focused = composerFill(tester);

        expect(focused, isNot(idle));
        expectFocused(idle, focused, brightness, label: '聊天输入框');
      });

      testWidgets('$tone：会话内搜索框聚焦后比头栏底更显眼', (WidgetTester tester) async {
        await pumpChat(tester, brightness);
        final BuildContext context = tester
            .element(find.byKey(const ValueKey<String>('chat-head')));
        final Color header = WispColors.surface(context);

        await tester.tap(find.byTooltip('搜索这段对话'));
        await tester.pumpAndSettle();
        final Color focused = chatSearchFill(tester);

        expect(focused, isNot(Colors.transparent));
        expectFocused(header, focused, brightness, label: '会话内搜索框');
      });
    }
  });
}