import 'package:flutter/material.dart';
import '../design/wisp_icons.dart';

/// 展示层的格式化工具：字节、速率、时间、相对时间。
class Format {
  const Format._();

  static String bytes(num value) {
    if (value < 1024) return '${value.toInt()} B';
    const List<String> units = <String>['KB', 'MB', 'GB', 'TB'];
    double v = value / 1024;
    int i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(v >= 100 ? 0 : 1)} ${units[i]}';
  }

  static String speed(double bytesPerSecond) {
    if (bytesPerSecond <= 0) return '—';
    return '${bytes(bytesPerSecond)}/s';
  }

  static String duration(Duration d) {
    if (d.inSeconds < 1) return '不到 1 秒';
    if (d.inSeconds < 60) return '${d.inSeconds} 秒';
    final int m = d.inMinutes;
    final int s = d.inSeconds % 60;
    if (m < 60) return s == 0 ? '$m 分钟' : '$m 分 $s 秒';
    return '${d.inHours} 小时 ${m % 60} 分';
  }

  /// 「刚刚 / 12 分钟前 / 昨天 18:20」这类相对时间，比时间戳更好读。
  static String relative(DateTime time) {
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(time);
    if (diff.inSeconds < 60) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24 && now.day == time.day) return '今天 ${clock(time)}';
    final DateTime yesterday = now.subtract(const Duration(days: 1));
    if (yesterday.day == time.day && yesterday.month == time.month) {
      return '昨天 ${clock(time)}';
    }
    if (diff.inDays < 7) return '${diff.inDays} 天前';
    return '${time.month} 月 ${time.day} 日';
  }

  /// 会话行右块的时间。刻意不复用 [relative]：
  ///
  /// [relative] 产出「今天 15:42」「3 分钟前」这类句子，12 号字下最宽六十多像素，
  /// 而会话行的时间只在右块里、紧贴着名字——实测「1 月 1 日」墨迹已经 44px，
  /// 塞进 30 的格子会向左压到名字和摘要上。这里改成聊天软件通行的短档：
  /// 今天只给 `HH:mm`，昨天给「昨天」，一周内给「周三」，更早给「M月D日」，
  /// 跨年才带年份。最长一档 5 个数字，名字那边永远留得出空。
  /// [listTime] 眼里的"现在"。
  ///
  /// 单独开一个钩子只有一个原因：会话行的今天只画 `HH:mm`，基准图里这条
  /// 时间会跟着真实时钟每分钟挪一格，图永远是红的。测试把它钉成固定时刻，
  /// 生产代码不动（默认就是 [DateTime.now]）。
  static DateTime Function() now = DateTime.now;

  static String listTime(DateTime time) {
    final DateTime current = now();
    final DateTime today = DateTime(current.year, current.month, current.day);
    final DateTime day = DateTime(time.year, time.month, time.day);
    final int delta = today.difference(day).inDays;
    // 时间在未来（两端时钟差了几秒）也按"今天"处理，不显示负数天。
    if (delta <= 0) return clock(time);
    if (delta == 1) return '昨天';
    if (delta < 7) return '周${_weekday(time.weekday)}';
    if (time.year == current.year) return '${time.month}月${time.day}日';
    return '${time.year}/${time.month}/${time.day}';
  }

  static String _weekday(int weekday) =>
      const <String>['一', '二', '三', '四', '五', '六', '日'][weekday - 1];

  static String clock(DateTime time) {
    final String h = time.hour.toString().padLeft(2, '0');
    final String m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String dayLabel(DateTime time) {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime target = DateTime(time.year, time.month, time.day);
    final int delta = today.difference(target).inDays;
    if (delta == 0) return '今天';
    if (delta == 1) return '昨天';
    if (delta < 7) return '$delta 天前';
    return '${time.year} 年 ${time.month} 月 ${time.day} 日';
  }
}

/// 图标/配色与文件类型绑定，让列表一眼能扫。
class FileKind {
  const FileKind._();

  static IconData iconFor(String fileName) {
    final String ext = _ext(fileName);
    if (_in(ext, <String>['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'bmp', 'svg'])) {
      return WispIcons.image;
    }
    if (_in(ext, <String>['mp4', 'mov', 'mkv', 'avi', 'webm', 'm4v'])) {
      return WispIcons.filmSlate;
    }
    if (_in(ext, <String>['mp3', 'wav', 'flac', 'aac', 'm4a', 'ogg'])) {
      return WispIcons.waveform;
    }
    if (_in(ext, <String>['pdf'])) return WispIcons.filePdf;
    if (_in(ext, <String>['zip', 'rar', '7z', 'tar', 'gz'])) return WispIcons.fileZip;
    if (_in(ext, <String>['doc', 'docx', 'pages', 'txt', 'md'])) return WispIcons.fileText;
    if (_in(ext, <String>['xls', 'xlsx', 'csv', 'numbers'])) return WispIcons.table;
    if (_in(ext, <String>['ppt', 'pptx', 'key'])) return WispIcons.presentation;
    if (_in(ext, <String>['apk', 'exe', 'dmg', 'msi', 'appimage'])) return WispIcons.cpu;
    return WispIcons.file;
  }

  static Color colorFor(String fileName) {
    final String ext = _ext(fileName);
    if (_in(ext, <String>['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'bmp', 'svg'])) {
      return const Color(0xFF34C759);
    }
    if (_in(ext, <String>['mp4', 'mov', 'mkv', 'avi', 'webm', 'm4v'])) {
      return const Color(0xFFFF6B8A);
    }
    if (_in(ext, <String>['mp3', 'wav', 'flac', 'aac', 'm4a', 'ogg'])) {
      return const Color(0xFFFF9F0A);
    }
    if (_in(ext, <String>['pdf'])) return const Color(0xFFFF3B30);
    if (_in(ext, <String>['zip', 'rar', '7z', 'tar', 'gz'])) return const Color(0xFF8E8E93);
    if (_in(ext, <String>['xls', 'xlsx', 'csv', 'numbers'])) return const Color(0xFF30B15A);
    if (_in(ext, <String>['ppt', 'pptx', 'key'])) return const Color(0xFFFF7A2F);
    return const Color(0xFF5B7BFF);
  }

  static String _ext(String name) {
    final int dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  static bool _in(String value, List<String> set) => set.contains(value);
}
