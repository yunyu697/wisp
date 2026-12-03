import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/contact.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/contacts_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  AppState seeded() {
    final AppState state = AppState();
    final WispDevice kept = WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.24',
      fingerprint: 'b' * 32,
      kind: DeviceKind.desktop,
    );
    state.acceptDeviceForTest(kept);
    state.contacts.add(Contact(
      id: kept.key,
      alias: kept.alias,
      kind: kept.kind,
      state: ContactState.kept,
    ));
    state.acceptDeviceForTest(WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: 'c' * 32,
      kind: DeviceKind.mobile,
    ));
    return state;
  }

  Widget host(AppState state) => ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          home: const Scaffold(body: ContactsPage()),
        ),
      );

  testWidgets('联系人右键在指针处弹菜单，不再落到底部动作单', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();

    final Offset target = tester.getCenter(find.text('客厅的 Mac mini'));
    await tester.tapAt(target, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();

    expect(find.text('打开会话'), findsOneWidget);
    expect(find.text('设备详情'), findsOneWidget);
    expect(find.text('置顶'), findsOneWidget);
    expect(find.text('归档'), findsOneWidget);

    final Offset menuTopLeft =
        tester.getTopLeft(find.byType(PopupMenuItem<String>).first);
    expect(menuTopLeft.dx, closeTo(target.dx, 28), reason: '菜单左缘应贴着指针，而不是屏幕底部');
    expect(menuTopLeft.dy, closeTo(target.dy, 28), reason: '菜单上缘应贴着指针，而不是屏幕底部');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('设备详情'), findsNothing);
  });

  testWidgets('附近设备行有次级入口，能打开设备详情', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();

    final Finder more = find.byTooltip('附近设备操作');
    expect(more, findsOneWidget, reason: '附近设备行缺次级入口');
    await tester.tap(more);
    await tester.pumpAndSettle();

    expect(find.text('打开会话'), findsOneWidget);
    expect(find.text('设备详情'), findsOneWidget);
  });

  testWidgets('联系人长按也在指针处弹菜单', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();

    final Offset target = tester.getCenter(find.text('客厅的 Mac mini'));
    await tester.longPressAt(target);
    await tester.pumpAndSettle();

    expect(find.text('打开会话'), findsOneWidget);
    final Offset menuTopLeft =
        tester.getTopLeft(find.byType(PopupMenuItem<String>).first);
    expect(menuTopLeft.dx, closeTo(target.dx, 28), reason: '长按菜单也应贴着指针');
    expect(menuTopLeft.dy, closeTo(target.dy, 28), reason: '长按菜单也应贴着指针');
  });

  testWidgets('联系人行尾 ⋯ 也能打开同一套菜单', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(seeded()));
    await tester.pumpAndSettle();

    final Finder more = find.byTooltip('联系人操作');
    expect(more, findsOneWidget, reason: '联系人行缺 ⋯ 次级入口');
    await tester.tap(more);
    await tester.pumpAndSettle();

    expect(find.text('打开会话'), findsOneWidget);
    expect(find.text('设备详情'), findsOneWidget);
    expect(find.text('归档'), findsOneWidget);
  });
}
