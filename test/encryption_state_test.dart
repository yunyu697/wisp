import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/settings_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Widget host(AppState state) => ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          home: const Scaffold(body: SettingsPage()),
        ),
      );

  testWidgets('无证书：加密开关关闭，点行给出生成证书入口', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(AppState()));
    await tester.pumpAndSettle();

    expect(find.textContaining('未找到证书'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch).at(2)).value, isFalse);

    await tester.tap(find.text('加密传输'));
    await tester.pumpAndSettle();
    expect(find.text('生成证书'), findsWidgets);
    expect(find.textContaining('cert.pem / key.pem'), findsOneWidget);
  });

  testWidgets('证书就绪但服务未重启：开关开、副标题不谎报已加密', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    final AppState state = AppState()..certFingerprint = 'AA:BB:CC:DD:EE';
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();

    expect(tester.widget<Switch>(find.byType(Switch).at(2)).value, isTrue);
    expect(find.textContaining('证书就绪，服务重启后生效'), findsOneWidget);
    expect(find.textContaining('未找到证书'), findsNothing);
  });

  testWidgets('设置页脚不再声称完全不联网，说明更新检查与镜像', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(AppState()));
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(
      find.textContaining('联网只用于检查更新'),
      find.byType(CustomScrollView).first,
      const Offset(0, -420),
      maxIteration: 60,
    );
    expect(find.textContaining('联网只用于检查更新'), findsOneWidget);
    expect(find.textContaining('第三方镜像'), findsOneWidget);
    expect(find.textContaining('不联网'), findsNothing);
  });

  testWidgets('状态说明右栏只在接收分组出现', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(AppState()));
    await tester.pumpAndSettle();

    // 默认在「本机」分组：状态说明右栏不该挂载。
    expect(find.text('当前生效范围'), findsNothing);

    await tester.tap(
        find.byKey(const ValueKey<String>('settings-cat-2')));
    await tester.pumpAndSettle();
    expect(find.text('当前生效范围'), findsOneWidget,
        reason: '切到「接收」分组后状态说明右栏必须出现');
  });
}
