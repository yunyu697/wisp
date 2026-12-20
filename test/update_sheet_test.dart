import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/core/release_notes.dart';
import 'package:wisp/services/update_service.dart';
import 'package:wisp/ui/widgets/update_sheet.dart';
import 'package:wisp/core/design/wisp_icons.dart';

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


/// 固定的测速结论：官方 96 ms、第一个镜像 138 ms、其余分别「超时」「连不上」。
///
/// 注入而不是真测：真测会让同一张基准图随本机网络每次变形，也会把用例变成
/// 一次外部网络调用（CI 上必然翻车）。三态都摆进来，是让基准图同时守住
/// 正常数字与"没测通"的写法。
Map<String?, WispSourceSpeed> buildFixedSpeeds() {
  final Map<String?, WispSourceSpeed> speeds = <String?, WispSourceSpeed>{
    null: const WispSourceSpeed(null, WispSpeedVerdict.ok, 96),
  };
  for (int i = 0; i < WispUpdateSource.mirrors.length; i++) {
    final String prefix = WispUpdateSource.mirrors[i];
    if (i == 0) {
      speeds[prefix] = WispSourceSpeed(prefix, WispSpeedVerdict.ok, 138);
    } else if (i == 1) {
      speeds[prefix] = WispSourceSpeed(prefix, WispSpeedVerdict.timeout);
    } else {
      speeds[prefix] = WispSourceSpeed(prefix, WispSpeedVerdict.failed);
    }
  }
  return speeds;
}

final Map<String?, WispSourceSpeed> fixedSpeeds = buildFixedSpeeds();

/// 「检查更新」弹层：三态（新版本 / 已最新 / 失败）与 golden。
/// 通过 checkOverride 注入桩结果，不碰真实网络。
void main() {
  group('检查更新弹层', () {
    late String fontFamily;

    setUpAll(() async {
      // 阴影默认被关掉（会画成实心灰块），基准图要真实投影才能判断层次。
      debugDisableShadows = false;
      fontFamily = await loadTestFonts();
    });

    // 直接泵弹层本体：设置页里的入口是 const UpdateSheet()，测试从
    // checkOverride 注入桩结果，不碰真实网络。
    Widget host(Future<WispUpdateInfo?> Function() checkOverride,
        {Map<String?, WispSourceSpeed>? speeds}) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: WispTheme.light(fontFamily: fontFamily),
        home: Scaffold(
          // 固定「当前版本」，否则每发一版 golden 都要重画（只差几十像素）。
          body: UpdateSheet(
            checkOverride: checkOverride,
            currentVersion: '1.0.0',
            // 锁死为显示：否则同一张基准图在 Windows 与 Linux CI 上
            // 一个多一行勾选、一个没有，必然打架。
            showDesktopShortcut: true,
            // 测速同理：注入固定结论，基准图才不会随本机网络每次变形。
            speeds: speeds ?? fixedSpeeds,
          ),
        ),
      );
    }

    Future<void> pump(WidgetTester tester, Future<WispUpdateInfo?> Function() stub,
        {Map<String?, WispSourceSpeed>? speeds}) async {
      tester.view.physicalSize = const Size(840, 1120);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(stub, speeds: speeds));
      await tester.pumpAndSettle();
    }

    /// 比当前版本高一位的版本号。**不能写死**：升版之后写死的值
    /// 就不比当前版新了，测试会悄悄翻车（这次就踩了）。
    /// 局部函数而不是 getter——Dart 不允许在函数体里声明 getter。
    String nextVersion() {
      final List<String> parts = WispReleaseNotes.currentVersion.split('.');
      parts[2] = (int.parse(parts[2]) + 1).toString();
      return parts.join('.');
    }

    Future<WispUpdateInfo> newerStub() async => WispUpdateInfo(
          latestVersion: nextVersion(),
          notes: '拖拽更顺滑，修复若干问题',
          downloadUrl: 'https://example.com/wisp-${nextVersion()}.zip',
        );

    shadowTest('发现新版本：徽章 + 说明 + 一个下载源下拉', (WidgetTester tester) async {
      await pump(tester, newerStub);

      expect(find.text('检查更新'), findsOneWidget);
      expect(find.text('发现新版本'), findsOneWidget);
      expect(find.text('v${nextVersion()}'), findsOneWidget);
      expect(find.text('拖拽更顺滑，修复若干问题'), findsOneWidget);
      // 镜像不再铺成一列常驻链接：界面里不该再有这两个旧标签。
      expect(find.text('官方源 · GitHub'), findsNothing);
      expect(find.textContaining('加速镜像 · '), findsNothing);
      expect(find.text('下载源'), findsOneWidget);
      expect(find.text('官方源（推荐）'), findsOneWidget);
      expect(find.text('下载页'), findsOneWidget);
      expect(find.textContaining('已是最新'), findsNothing);
    });

    shadowTest('golden: 发现新版本', tags: 'golden', (WidgetTester tester) async {
      // 固定版本号：跟着 currentVersion 走的话，每发一版这张基准图都要重画。
      await pump(
        tester,
        () async => const WispUpdateInfo(
          latestVersion: '9.9.9',
          notes: '拖拽更顺滑，修复若干问题',
          downloadUrl: 'https://example.com/wisp-9.9.9.zip',
        ),
      );
      await expectLater(
        find.byType(UpdateSheet),
        matchesGoldenFile('goldens/16-update-sheet.png'),
      );
    });

    shadowTest('桌面快捷方式勾选默认开，可以取消', (WidgetTester tester) async {
      await pump(tester, newerStub);

      expect(find.text('安装后在桌面创建快捷方式'), findsOneWidget);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    });

    shadowTest('已是最新：不出现新版本元素，下载入口仍在', (WidgetTester tester) async {
      // 与 host() 注入的 currentVersion 对齐：两者都写死，才不会随发版漂移。
      await pump(
        tester,
        () async => const WispUpdateInfo(latestVersion: '1.0.0'),
      );

      expect(find.textContaining('已是最新'), findsOneWidget);
      expect(find.text('发现新版本'), findsNothing);
      // 没有新版本时也留着出口：下拉 + 下载页。
      expect(find.text('下载源'), findsOneWidget);
      expect(find.text('下载页'), findsOneWidget);
    });

    shadowTest('检查失败：提示 + 重试，下载入口兜底显示', (WidgetTester tester) async {
      await pump(
        tester,
        () async => throw const SocketException('offline'),
      );

      expect(find.textContaining('连不上更新源'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('下载源'), findsOneWidget);
      expect(find.text('下载页'), findsOneWidget);
    });

    shadowTest('下载源下拉：每条线路带延迟，能选中镜像', (WidgetTester tester) async {
      await pump(tester, newerStub);

      // 默认选中官方源。
      expect(find.text('下载源'), findsOneWidget);
      expect(find.text('官方源（推荐）'), findsOneWidget);

      await tester.tap(find.byType(DropdownButton<WispUpdateSourceOption>));
      await tester.pumpAndSettle();

      // 展开后每个镜像都有一项可选，并各自带结论而不是空白。
      for (final String prefix in WispUpdateSource.mirrors) {
        expect(find.text(WispUpdateSource.mirrorLabel(prefix)), findsWidgets);
      }
      expect(find.text('96 ms'), findsWidgets);
      expect(find.text('138 ms'), findsWidgets);
      expect(find.text('超时'), findsWidgets);
      expect(find.text('连不上'), findsWidgets);

      final String first = WispUpdateSource.mirrorLabel(WispUpdateSource.mirrors.first);
      await tester.tap(find.text(first).last);
      await tester.pumpAndSettle();

      // 选完收起，显示的是选中的镜像。
      expect(find.text(first), findsOneWidget);
      expect(find.text('官方源（推荐）'), findsNothing);
    });

    shadowTest('没测到结论时写「测速中」，不写 0 ms', (WidgetTester tester) async {
      await pump(tester, newerStub, speeds: const <String?, WispSourceSpeed>{});

      await tester.tap(find.byType(DropdownButton<WispUpdateSourceOption>));
      await tester.pumpAndSettle();

      expect(find.text('测速中'), findsWidgets);
      expect(find.textContaining('0 ms'), findsNothing);
    });
  });

  group('下载结果块', () {
    Widget host(Widget child) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: WispTheme.light(fontFamily: 'Roboto'),
          home: Scaffold(body: child),
        );

    shadowTest('安装包已下好时给出「安装」按钮，点了要真的触发安装', (WidgetTester tester) async {
      int installs = 0;
      await tester.pumpWidget(host(WispUpdateResultCard(
        failed: false,
        message: '安装包已下载到 /home/me/Downloads/wisp-9.9.9-setup.exe',
        onInstall: () => installs++,
        onDismiss: () {},
      )));

      expect(find.text('安装'), findsOneWidget);
      await tester.tap(find.text('安装'));
      expect(installs, 1);
    });

    shadowTest('没有可装的包时不给「安装」按钮（避免点了没反应）', (WidgetTester tester) async {
      await tester.pumpWidget(host(WispUpdateResultCard(
        failed: false,
        message: '已更新到「应用程序」，正在重启 Wisp…',
        onDismiss: () {},
      )));

      expect(find.text('安装'), findsNothing);
      expect(find.text('关闭提示'), findsOneWidget);
    });

    shadowTest('失败态：结论用错误样式，按钮是「重试」', (WidgetTester tester) async {
      await tester.pumpWidget(host(WispUpdateResultCard(
        failed: true,
        message: '下载失败：连不上',
        onDismiss: () {},
      )));

      expect(find.text('重试'), findsOneWidget);
      expect(find.byIcon(WispIcons.warningCircle), findsOneWidget);
    });
  });
}
