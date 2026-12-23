import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/services/desktop_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/settings_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('设置内容滚动时分类高亮跟随，点分类仍能滚回',
      (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);
    final SemanticsHandle handle = tester.ensureSemantics();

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

    bool selected(int index) => tester
        .getSemantics(find.byKey(ValueKey<String>('settings-cat-$index')))
        .flagsCollection
        .isSelected ==
        Tristate.isTrue;

    expect(selected(0), isTrue, reason: '初始应选中「本机」');

    await tester.drag(
      find.byType(CustomScrollView),
      const Offset(0, -1400),
    );
    await tester.pumpAndSettle();

    final ScrollableState scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(scrollable.position.pixels, greaterThan(0),
        reason: '测试本身要真的把内容滚动起来');

    expect(selected(0), isFalse, reason: '滚过「本机」后不应还高亮它');
    final int active = <int>[0, 1, 2, 3, 4, 5].firstWhere(selected);
    expect(active, greaterThan(0), reason: '滚动后应高亮当前分组');

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-cat-0')),
    );
    await tester.pumpAndSettle();
    expect(selected(0), isTrue, reason: '点回「本机」后应重新高亮');
    handle.dispose();
  });

  testWidgets('420 窄窗横向分类条也跟随滚动，点回能归位',
      (WidgetTester tester) async {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(420, 690);
    addTearDown(tester.view.reset);
    final SemanticsHandle handle = tester.ensureSemantics();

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

    bool selected(int index) => tester
        .getSemantics(find.byKey(ValueKey<String>('settings-cat-$index')))
        .flagsCollection
        .isSelected ==
        Tristate.isTrue;

    expect(selected(0), isTrue, reason: '初始应选中「本机」');
    await tester.drag(
      find.byType(CustomScrollView),
      const Offset(0, -1400),
    );
    await tester.pumpAndSettle();

    expect(selected(0), isFalse, reason: '滚过「本机」后不应还高亮它');
    final int active = <int>[0, 1, 2, 3, 4, 5].firstWhere(selected);
    expect(active, greaterThan(0), reason: '窄窗横向分类条也要跟随滚动');

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-cat-0')),
    );
    await tester.pumpAndSettle();
    expect(selected(0), isTrue, reason: '点回「本机」后应重新高亮');
    final ScrollableState scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(scrollable.position.pixels, lessThan(120),
        reason: '点分类应滚回该分组顶部附近');
    handle.dispose();
  });
}
