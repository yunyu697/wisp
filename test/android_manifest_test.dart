// 安卓清单的“能不能装、能不能自己升级”守卫。
//
// 2.2.1 把 https 和 http 两个 <data scheme> 写进同一个 <intent>，aapt2 打包
// 不报错，但设备上 adb install 直接回 INSTALL_PARSE_FAILED_MANIFEST_MALFORMED
// (intent tag may have at most one data scheme)——「2.2.1 起装不上」的真凶。
// 2.2.5 为了排查它，把 REQUEST_INSTALL_PACKAGES / FileProvider /
// InstallResultReceiver / <queries> 整块摘掉，于是 2.2.5~2.2.8 能装但升级
// 链路缺件：FileProvider.getUriForFile 抛 "Couldn't find meta-data for provider"。
// 两条都不能再被顺手改回去，所以钉在这里。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String relative, {int maxLevels = 2}) {
  Directory dir = Directory.current;
  for (int i = 0; i <= maxLevels; i++) {
    final File candidate = File('${dir.path}${Platform.pathSeparator}$relative');
    if (candidate.existsSync()) return candidate.readAsStringSync();
    dir = dir.parent;
  }
  fail('找不到 $relative（从 ${Directory.current.path} 往上找了 $maxLevels 层）');
}

void main() {
  final String manifest = _read('android/app/src/main/AndroidManifest.xml');

  test('每个 <intent> 最多只能有一个 data scheme，否则设备上装不上', () {
    final Iterable<RegExpMatch> intents =
        RegExp(r'<intent>[\s\S]*?</intent>').allMatches(manifest);
    expect(intents, isNotEmpty, reason: '清单里应当有包可见性声明');
    for (final RegExpMatch intent in intents) {
      final int schemes =
          RegExp(r'<data[^>]*android:scheme=').allMatches(intent.group(0)!).length;
      expect(schemes, lessThanOrEqualTo(1),
          reason: '这个 <intent> 声明了 $schemes 个 scheme，'
              '安卓会以 MANIFEST_MALFORMED 拒绝安装：\n${intent.group(0)}');
    }
  });

  test('应用内更新的四件套不能被摘掉', () {
    expect(manifest, contains('android.permission.REQUEST_INSTALL_PACKAGES'),
        reason: '没有它 canRequestPackageInstalls() 永远 false，更新只能干瞪眼');
    expect(manifest, contains('androidx.core.content.FileProvider'),
        reason: 'MainActivity 用 FileProvider 把 APK 授权给安装器');
    expect(manifest, contains('android:authorities="app.wisp.wisp.fileprovider"'),
        reason: r'authority 必须和代码里的 "$packageName.fileprovider" 一致');
    expect(manifest, contains('.InstallResultReceiver'),
        reason: 'PackageInstaller 的结果 IntentSender 需要一个已声明的 receiver');
  });

  test('FileProvider 授权的 authority 要和 Kotlin 代码一致', () {
    final String activity =
        _read('android/app/src/main/kotlin/app/wisp/wisp/MainActivity.kt');
    expect(activity, contains(r'"$packageName.fileprovider"'),
        reason: '代码侧改了 authority，清单这里也要跟着改');
    expect(_read('android/app/src/main/res/xml/file_paths.xml').isNotEmpty, isTrue,
        reason: 'FileProvider 没有 paths 配置时 getUriForFile 会直接抛异常');
  });
}
