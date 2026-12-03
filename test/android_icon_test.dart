import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android 8+ 走 mipmap-anydpi-v26/ic_launcher.xml，底色来自
/// values/colors.xml 的 ic_launcher_background；它不会跟随
/// pubspec.yaml 的 adaptive_icon_background 自动更新。
/// 这里锁住两者一致，避免再次出现「白卡片浮在米白底上」的启动图标。
void main() {
  test('Android adaptive icon background matches pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final configured = RegExp(
      r'^\s*adaptive_icon_background:\s*"(#[0-9A-Fa-f]{6})"',
      multiLine: true,
    ).firstMatch(pubspec)?.group(1);
    expect(configured, isNotNull, reason: 'pubspec 缺少 adaptive_icon_background');

    final colors =
        File('android/app/src/main/res/values/colors.xml').readAsStringSync();
    final actual = RegExp(
      r'<color name="ic_launcher_background">(#[0-9A-Fa-f]{6})</color>',
    ).firstMatch(colors)?.group(1);
    expect(actual, isNotNull, reason: 'colors.xml 缺少 ic_launcher_background');
    expect(actual!.toUpperCase(), configured!.toUpperCase());
  });

  test('Android adaptive icon foreground inset matches pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final configured = RegExp(
      r'^\s*adaptive_icon_foreground_inset:\s*(\d+)',
      multiLine: true,
    ).firstMatch(pubspec)?.group(1);
    expect(configured, isNotNull, reason: 'pubspec 缺少 inset 配置');

    final xml = File(
      'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
    ).readAsStringSync();
    final actual = RegExp(r'android:inset="(\d+)%"').firstMatch(xml)?.group(1);
    expect(actual, isNotNull, reason: '自适应图标 XML 缺少 inset');
    expect(actual, configured);
  });
}
