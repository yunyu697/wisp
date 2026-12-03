import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/services/update_installer.dart';

void main() {
  group('Windows 静默安装参数', () {
    test('不指定时保持安装器自己的任务状态', () {
      expect(
        WispUpdateInstaller.windowsInstallArgs(null),
        <String>['/SILENT', '/SUPPRESSMSGBOXES'],
      );
    });

    test('勾选桌面快捷方式时显式带上 desktopicon', () {
      expect(
        WispUpdateInstaller.windowsInstallArgs(true),
        <String>[
          '/SILENT',
          '/SUPPRESSMSGBOXES',
          '/TASKS=desktopicon',
        ],
      );
    });

    test('取消勾选时显式关掉 desktopicon，不沿用上次状态', () {
      expect(
        WispUpdateInstaller.windowsInstallArgs(false),
        <String>[
          '/SILENT',
          '/SUPPRESSMSGBOXES',
          '/TASKS=!desktopicon',
        ],
      );
    });
  });
}
