/// Android 平台能力：打开外链、把文件放进系统下载目录、拉起 APK 安装。
///
/// 与组播锁共用同一条 `wisp/android` 通道（见 MainActivity.kt）。桌面平台
/// 上所有方法都直接返回"不适用"，调用方可以先判断，也可以无条件调用。
library;

import 'dart:io';

import 'package:flutter/services.dart';

class WispAndroid {
  const WispAndroid._();

  static const MethodChannel _channel = MethodChannel('wisp/android');

  static bool get isAndroid => Platform.isAndroid;

  /// 用系统浏览器打开 http(s) 链接。
  ///
  /// 以前 Android 分支是空实现：更新弹层里所有下载链接点了只会得到一句
  /// 「当前平台暂不支持」，表现和"没反应"一样。
  static Future<bool> openUrl(String url) async {
    if (!isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'openUrl',
            <String, String>{'url': url},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 把收到的文件发布到用户能看见的公共目录（默认 `Download/Wisp`）。
  ///
  /// 接收端仍然先在应用私有目录里分块写、算 sha256、验长度——那里快且可控；
  /// 校验通过后由原生走 MediaStore 复制一份到公共下载目录，再把这份的路径
  /// 交回给上层记进历史。这样做的原因很实际：Android 11 起
  /// `Android/data/<包名>/` 对文件管理器、相册、第三方 App 全部不可见，
  /// 用户传完文件却在任何地方都找不到，这是"这应用没法用"级别的体验问题。
  ///
  /// 返回公共目录里的绝对路径；发布失败返回 null，调用方必须保留原路径，
  /// 不能假装成功。
  static Future<String?> publishFile(
    String filePath, {
    String? name,
    String subdir = 'Wisp',
    String? mime,
  }) async {
    if (!isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('publishFile', <String, String>{
        'path': filePath,
        if (name != null && name.isNotEmpty) 'name': name,
        'subdir': subdir,
        if (mime != null && mime.isNotEmpty) 'mime': mime,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 把已下好的文件发布到**系统下载目录**（Download/）。
  ///
  /// Android 10+ 的分区存储不允许直接往公共目录写文件，必须由原生层走
  /// MediaStore.Downloads。返回的 `content://` **只用于确认发布成功**，
  /// 不要拿它当安装句柄——安装一律用本地文件（见 [installApk]）。
  /// 失败返回 null，调用方保留原来的本地路径。
  static Future<String?> saveToDownloads(String filePath) async {
    if (!isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>(
        'saveToDownloads',
        <String, String>{'path': filePath},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 拉起系统安装界面。
  /// 返回 `'ok'` / `'permission_required'`（已代开设置页）/
  /// `'invalid_apk'`（包解析不出来，需重新下载）/ `'failed'`。
  ///
  /// [uriOrPath] 应当是本机真实文件路径；content:// 仍兼容，但原生会先把它
  /// 复制进 cache 再校验。安装前原生会用系统解析器（getPackageArchiveInfo）
  /// 验一遍，坏包不会交给安装器，避免用户看到 "packageInfo is null"。
  static Future<String> installApk(String uriOrPath) async {
    if (!isAndroid) return 'failed';
    try {
      return await _channel.invokeMethod<String>(
            'installApk',
            <String, String>{'target': uriOrPath},
          ) ??
          'failed';
    } on MissingPluginException {
      return 'failed';
    } on PlatformException {
      return 'failed';
    }
  }

  /// 用系统默认应用打开一个本地文件（聊天附件点击）。
  /// 原生层用 FileProvider 生成 content:// URI 并授予读权限。
  static Future<bool> openFile(String filePath) async {
    if (!isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'openFile',
            <String, String>{'path': filePath},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
