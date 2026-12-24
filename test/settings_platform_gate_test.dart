import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:wisp/models/device.dart';
import 'package:wisp/services/desktop_service.dart';
import 'package:wisp/services/settings_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/settings_page.dart';

/// 依赖原生实现的设置项，只该出现在**真的实现了**的平台。
///
/// 这些开关之前在各平台都显示：macOS 点下去原生层回
/// FlutterMethodNotImplemented，界面照旧切换，用户看到的是"开关点了没反应"。
///
/// 托盘最小化（macOS 关窗驻留菜单栏）、静默启动、服务守护（SCM）仍然只有
/// Windows 有；桌面悬浮球的两个设置开关已退役，所有平台都不再出现。
void main() {
  final AppState state = AppState()
    ..settings = const WispSettings(
      alias: '测试机',
      fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
      deviceKind: DeviceKind.desktop,
    );

  Widget host(Widget child, {AppState? value}) =>
      ChangeNotifierProvider<AppState>.value(
        value: value ?? state,
        child: MaterialApp(home: Scaffold(body: child)),
      );

  Future<void> pumpSettings(WidgetTester tester, {int category = 0}) async {
    // 设置页按分组过滤渲染，矮视口下不在当前分组的行不会被挂载。
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(const SettingsPage()));
    await tester.pump();
    if (category != 0) {
      await tester.tap(
          find.byKey(ValueKey<String>('settings-cat-$category')));
      await tester.pumpAndSettle();
    }
  }

  /// 悬浮球的两个设置开关已退役：任何平台都不该再出现。
  void expectFloatingBallRetired() {
    for (final String title in const <String>[
      '桌面悬浮球',
      '悬浮球展开延时',
    ]) {
      expect(find.text(title), findsNothing,
          reason: '「$title」已随悬浮球一起退役，任何平台都不该再出现');
    }
  }

  const List<String> windowsOnlyRows = <String>[
    '关闭时最小化到托盘',
    '静默启动',
    '服务守护',
  ];

  tearDown(() {
    DesktopService.debugSetDesktopCapabilities(null);
    DesktopService.debugSetDesktopPlatform(null);
  });

  testWidgets('不支持原生桌面能力的平台：这些开关一个都不显示', (WidgetTester tester) async {
    DesktopService.debugSetDesktopCapabilities(false);
    // 先看「系统」分组：原生能力开关一律不挂载。
    await pumpSettings(tester, category: 4);

    for (final String title in windowsOnlyRows) {
      expect(find.text(title), findsNothing, reason: '「$title」在这个平台没有实现，不该显示');
    }
    expectFloatingBallRetired();

    // 再切到「接收」分组：纯 Dart 侧的设置必须还在——别把整组一起藏了。
    await tester.tap(
        find.byKey(const ValueKey<String>('settings-cat-2')));
    await tester.pumpAndSettle();
    expect(find.text('自动接收'), findsOneWidget);
    expect(find.text('保存位置'), findsOneWidget);
    // 新增的接收策略三态与白名单区块也是纯 Dart UI，必须还在。
    expect(find.text('接收策略'), findsOneWidget);
    expect(find.text('每次询问'), findsOneWidget);
  });

  testWidgets('Windows：原生桌面能力的开关照常显示', (WidgetTester tester) async {
    DesktopService.debugSetDesktopCapabilities(true);
    await pumpSettings(tester, category: 4);

    for (final String title in windowsOnlyRows) {
      expect(find.text(title), findsOneWidget, reason: '「$title」在 Windows 上是实现了的');
    }
    expectFloatingBallRetired();
  });

  testWidgets('macOS：没有托盘/静默启动/服务守护，也没有悬浮球', (WidgetTester tester) async {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.macos);
    await pumpSettings(tester, category: 4);

    expectFloatingBallRetired();
    for (final String title in windowsOnlyRows) {
      expect(find.text(title), findsNothing,
          reason: '「$title」在 macOS 上没有原生实现，不该显示');
    }
  });

  testWidgets('Linux：一个原生开关都不显示', (WidgetTester tester) async {
    DesktopService.debugSetDesktopPlatform(DesktopPlatform.linux);
    await pumpSettings(tester);

    for (final String title in windowsOnlyRows) {
      expect(find.text(title), findsNothing, reason: '「$title」在 Linux 上没有实现');
    }
    expectFloatingBallRetired();
  });

  testWidgets('开机启动：三个桌面平台都显示，移动端隐藏', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 每次都新建一个 AppState：开机启动的能力是在构造时按平台判断的，
    // 复用文件级那个实例会拿到第一次构造时的平台。
    for (final DesktopPlatform target in <DesktopPlatform>[
      DesktopPlatform.windows,
      DesktopPlatform.macos,
      DesktopPlatform.linux,
    ]) {
      DesktopService.debugSetDesktopPlatform(target);
      await tester.pumpWidget(
          host(const SettingsPage(), value: AppState()));
      await tester.pump();
      await tester.tap(
          find.byKey(const ValueKey<String>('settings-cat-4')));
      await tester.pumpAndSettle();
      expect(find.text('开机启动'), findsOneWidget,
          reason: '$target 已实现登录自启，开关必须显示');
    }

    DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
    await tester.pumpWidget(host(const SettingsPage(), value: AppState()));
    await tester.pump();
    await tester.tap(
        find.byKey(const ValueKey<String>('settings-cat-4')));
    await tester.pumpAndSettle();
    expect(find.text('开机启动'), findsNothing,
        reason: '移动端没有"登录"这个概念，不该出现点了没反应的开关');
  });
}
