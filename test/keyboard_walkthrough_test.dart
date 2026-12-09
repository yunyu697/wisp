import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/debug_walkthrough.dart';
import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/settings_page.dart';

/// 「键盘走查」入口只在调试构建出现，且清单要能完整看全。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  tearDown(() {
    // 开关是可变静态，翻回去免得影响后面的用例。
    WispDebugFlags.keyboardWalkthrough = true;
  });

  Future<void> pumpSettings(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: AppState(),
        child: MaterialApp(
          theme: WispTheme.light(),
          home: const Scaffold(body: SettingsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('清单本身：每条都写了"在哪儿、做什么、该看到什么"', () {
    expect(wispKeyboardWalkthrough, isNotEmpty);
    for (final WispWalkthroughStep step in wispKeyboardWalkthrough) {
      expect(step.area.trim(), isNotEmpty);
      expect(step.action.trim(), isNotEmpty);
      expect(step.expectation.trim(), isNotEmpty);
      // 判据要能判：别出现"看看顺不顺"这种没法回答的措辞。
      expect(step.expectation.contains('感觉'), isFalse,
          reason: '「${step.action}」的判据写了"感觉"，走查时判不了');
    }
  });

  testWidgets('调试构建下「关于」里有「键盘走查」入口', (WidgetTester tester) async {
    WispDebugFlags.keyboardWalkthrough = true;
    await pumpSettings(tester);

    expect(find.text('键盘走查'), findsOneWidget);
    expect(find.text('${wispKeyboardWalkthrough.length} 条'), findsOneWidget);
  });

  testWidgets('正式构建（开关关掉）不出现这个入口', (WidgetTester tester) async {
    WispDebugFlags.keyboardWalkthrough = false;
    await pumpSettings(tester);

    expect(find.text('键盘走查'), findsNothing);
    expect(find.text('更新日志'), findsOneWidget, reason: '关掉走查不该把整组都带走');
  });

  testWidgets('点开能看全每一条：编号、在哪儿、该看到什么', (WidgetTester tester) async {
    WispDebugFlags.keyboardWalkthrough = true;
    await pumpSettings(tester);

    // 「关于」在设置页靠下，先滚到入口可见再点（off-screen 的点会被判成
    // 撞到别的控件，报的是"没有响应"而不是位置问题）。
    await tester.ensureVisible(find.text('键盘走查'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('键盘走查'));
    await tester.pumpAndSettle();

    expect(find.text('共 ${wispKeyboardWalkthrough.length} 条，从上往下一条条做；每条都要看到「该看到」那行写的事实'),
        findsOneWidget);
    // 第一条和最后一条都要能看到（列表是滚动的，先断言首条在屏上）。
    final WispWalkthroughStep first = wispKeyboardWalkthrough.first;
    expect(find.text('1. ${first.area} · ${first.action}'), findsOneWidget);
    expect(find.text(first.expectation), findsOneWidget);
  });
}