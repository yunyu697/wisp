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

  bool selected(WidgetTester tester, int index) => tester
      .getSemantics(find.byKey(ValueKey<String>('settings-cat-$index')))
      .flagsCollection
      .isSelected ==
      Tristate.isTrue;

  Future<void> pump(WidgetTester tester, {Size size = const Size(900, 900)}) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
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

  testWidgets('宽窗：点分类只切换右侧分组，其余分组不挂载', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pump(tester);

    expect(selected(tester, 0), isTrue, reason: '初始应选中「本机」');
    // 本机分组的行在，接收分组的行还没挂载。
    expect(find.text('设备名称'), findsOneWidget);
    expect(find.text('保存位置'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('settings-cat-2')));
    await tester.pumpAndSettle();

    expect(selected(tester, 2), isTrue, reason: '选中应切到「接收」');
    expect(find.text('保存位置'), findsOneWidget, reason: '接收分组行挂载出来');
    expect(find.text('设备名称'), findsNothing, reason: '本机分组行应卸载');
    handle.dispose();
  });

  testWidgets('窄窗：横向分类条同样只切换当前分组', (WidgetTester tester) async {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    addTearDown(() => DesktopService.debugSetDesktopPlatform(null));
    final SemanticsHandle handle = tester.ensureSemantics();
    await pump(tester, size: const Size(420, 690));

    expect(selected(tester, 0), isTrue);
    expect(find.text('设备名称'), findsOneWidget);
    expect(find.text('保存位置'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('settings-cat-2')));
    await tester.pumpAndSettle();

    expect(selected(tester, 2), isTrue);
    expect(find.text('保存位置'), findsOneWidget);
    expect(find.text('设备名称'), findsNothing);
    handle.dispose();
  });
}
