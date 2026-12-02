import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/core/release_notes.dart';
import 'package:wisp/services/update_installer.dart';
import 'package:wisp/services/update_service.dart';
import 'package:wisp/ui/widgets/update_sheet.dart';

import 'support/test_fonts.dart';

/// 「下好了但没装成」的包必须留得住。
///
/// 原来更新只有下载完那一次安装提示：用户点了取消、或者安装页被打断，
/// 这个包在应用里就再也找不到入口了。这组用例守的就是这条：
/// 记下来的包重启后还能读出来、文件没了要自动作废、界面上要有"继续安装"。
void main() {
  // 普通 test() 里也要用 SharedPreferences 的 mock 通道，必须先有 binding，
  // 否则 getInstance() 永远不返回（表现为整个测试文件静默卡住）。
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late String fontFamily;

  // 字体要在 setUpAll 里读：testWidgets 里是假时钟，直接 await 文件 I/O
  // 会永远不返回（这次就卡在这，表现为整个用例静默挂住）。
  setUpAll(() async {
    fontFamily = await loadTestFonts();
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('wisp-pending-');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await WispUpdateInstaller.clearPendingApk();
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Future<File> makeApk(int bytes) async {
    final File file = File('${tmp.path}${Platform.pathSeparator}wisp.apk');
    await file.writeAsBytes(List<int>.filled(bytes, 7));
    return file;
  }

  String nextVersion() {
    final List<String> parts = WispReleaseNotes.currentVersion.split('.');
    parts[2] = (int.parse(parts[2]) + 1).toString();
    return parts.join('.');
  }

  group('待安装更新包', () {
    test('记下来之后能读回来', () async {
      final File apk = await makeApk(2048);
      await WispUpdateInstaller.rememberPendingApk(WispPendingApk(
        path: apk.path,
        version: '9.9.9',
        size: 2048,
      ));

      final WispPendingApk? read = await WispUpdateInstaller.pendingApk();
      expect(read, isNotNull);
      expect(read!.path, apk.path);
      expect(read.version, '9.9.9');
      expect(read.size, 2048);
    });

    test('文件被删了就自动作废，不给点了报错的死按钮', () async {
      final File apk = await makeApk(1024);
      await WispUpdateInstaller.rememberPendingApk(WispPendingApk(
        path: apk.path,
        version: '9.9.9',
        size: 1024,
      ));
      await apk.delete();

      expect(await WispUpdateInstaller.pendingApk(), isNull);
      // 记录也要清掉，否则每次都白查一遍磁盘。
      expect(await WispUpdateInstaller.pendingApk(), isNull);
    });

    test('大小对不上（下了一半）算没有', () async {
      final File apk = await makeApk(1024);
      await WispUpdateInstaller.rememberPendingApk(WispPendingApk(
        path: apk.path,
        version: '9.9.9',
        size: 4096,
      ));

      expect(await WispUpdateInstaller.pendingApk(), isNull);
    });

    testWidgets('有下好的包时，弹层第一按钮变成"继续安装"，不再让人重下',
        (WidgetTester tester) async {
      final String version = nextVersion();
      tester.view.physicalSize = const Size(840, 1120);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: WispTheme.light(fontFamily: fontFamily),
        home: Scaffold(
          body: UpdateSheet(
            pendingOverride: WispPendingApk(
              path: 'C:\\temp\\wisp-$version.apk',
              version: version,
              size: 2048,
            ),
            checkOverride: () async => WispUpdateInfo(
              latestVersion: version,
              notes: '修了几个让人恼火的小问题',
              downloadUrl: 'https://example.com/wisp-$version.zip',
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('继续安装 v$version'), findsOneWidget);
      expect(find.text('一键更新'), findsNothing);
      expect(find.text('重新下载'), findsOneWidget);
    });

    testWidgets('包里记录的版本不比当前新时，不显示继续安装',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(840, 1120);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: WispTheme.light(fontFamily: fontFamily),
        home: Scaffold(
          body: UpdateSheet(
            pendingOverride: WispPendingApk(
              path: 'C:\\temp\\wisp-old.apk',
              version: WispReleaseNotes.currentVersion,
              size: 2048,
            ),
            checkOverride: () async => WispUpdateInfo(
              latestVersion: nextVersion(),
              downloadUrl: 'https://example.com/wisp.zip',
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.textContaining('继续安装'), findsNothing);
    });
  });
}
