import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/release_notes.dart';
import 'package:wisp/services/update_installer.dart';

/// 启动收尾：装完但没来得及清掉的待安装记录，按版本判断清干净。
///
/// 为什么这件事必须做：Windows 静默安装器会直接 taskkill 掉应用，
/// `clearPendingApk()` 根本执行不到；Android 装完要等下次启动才换版本号。
/// 记录留着虽然被界面上的版本比较藏住了，但迟早会命中一次旧包。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late File apk;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    apk = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}wisp_prune.apk')
      ..writeAsBytesSync(<int>[1, 2, 3, 4]);
  });

  tearDown(() {
    if (apk.existsSync()) apk.deleteSync();
  });

  Future<void> seed(String version) => WispUpdateInstaller.rememberPendingApk(
        WispPendingApk(
          path: apk.path,
          version: version,
          size: apk.lengthSync(),
        ),
      );

  test('记录版本不比当前新：启动时清掉', () async {
    await seed(WispReleaseNotes.currentVersion);
    expect(await WispUpdateInstaller.pendingApk(), isNotNull);

    await WispUpdateInstaller.pruneInstalledPendingApk();

    expect(await WispUpdateInstaller.pendingApk(), isNull);
  });

  test('记录版本比当前新：保留，仍可继续安装', () async {
    await seed('99.0.0');
    await WispUpdateInstaller.pruneInstalledPendingApk();
    expect(await WispUpdateInstaller.pendingApk(), isNotNull);
  });

  test('包已经不在磁盘上：本来就该作废', () async {
    await seed('99.0.0');
    apk.deleteSync();
    await WispUpdateInstaller.pruneInstalledPendingApk();
    expect(await WispUpdateInstaller.pendingApk(), isNull);
  });
}
