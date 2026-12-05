import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/settings_page.dart';
import 'package:wisp/ui/shell/home_shell.dart';
import 'package:wisp/ui/widgets/wisp_bottom_nav.dart';

/// 设置页在真实主壳里验收：父级已经扣掉侧栏宽度，
/// 不能再用全屏宽度算 200 + 760。
///
/// 900 宽低于 [kSiderAutoExpandWidth]，侧栏处于 80 的收起态，
/// 所以内容区是 900 − 80 = 820。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('900×600 主壳设置页不横向溢出', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 600);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: AppState(),
        child: MaterialApp(
          theme: WispTheme.light(),
          home: const HomeShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SettingsPage), findsOneWidget);
    final Rect page = tester.getRect(find.byType(SettingsPage));
    expect(page.width, closeTo(900 - kSiderCollapsedWidth, 1.0));
    expect(page.right, lessThanOrEqualTo(900.0));
  });
}
