import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// 读取目标目录所在卷的可用字节数。
///
/// 为什么自己读而不引入平台通道：接收前的空间预检必须在**每个平台**都能用，
/// 而为一个字节数在五个 runner 里各写一遍原生代码，收益和风险完全不成比例。
/// 这里只用 `dart:ffi` 调各系统已有的 C 接口：Windows 的 `GetDiskFreeSpaceExW`、
/// Linux / Android 的 `statvfs`、macOS / iOS 的 `statfs`。
///
/// **读不到就返回 null，绝不猜**。调用方（接收弹层、接收端 prepare）在 null 时
/// 保持旧行为：不拦、不提示——宁可漏一次预检，也不能因为结构体偏移猜错就把
/// "还有 500 GB"算成"空间不足"，把正常传输挡在门外。
class DiskSpace {
  const DiskSpace._();

  /// 低于这个值的结果直接判为不可信：说明结构体偏移读错了。
  static const int _minPlausibleFree = 1 << 20; // 1 MiB

  /// 给测试注入假读数：`DiskSpace.freeOverride = (path) async => 123`。
  static Future<int?> Function(String path)? freeOverride;

  static Future<int?> freeBytes(String path) async {
    final Future<int?> Function(String)? override = freeOverride;
    if (override != null) return override(path);
    final String trimmed = path.trim();
    if (trimmed.isEmpty) return null;
    try {
      if (Platform.isWindows) return _windowsFreeBytes(trimmed);
      if (Platform.isLinux || Platform.isAndroid) return _statvfsFreeBytes(trimmed);
      if (Platform.isMacOS || Platform.isIOS) return _statfsFreeBytes(trimmed);
    } catch (_) {
      return null;
    }
    return null;
  }

  /// 空间预检的判定：返回还差多少字节，0 表示够用，null 表示不知道。
  ///
  /// 预留 [reserveBytes]：把磁盘写到 0 字节会让系统和别的应用一起出问题，
  /// 而"刚好够"在实际写盘时也常因为簇大小、临时文件而失败。
  static int? shortfall({
    required int needed,
    required int? free,
    int reserveBytes = 64 << 20,
  }) {
    if (free == null) return null;
    if (needed <= 0) return 0;
    final int usable = free - reserveBytes;
    if (usable >= needed) return 0;
    return needed - (usable > 0 ? usable : 0);
  }

  // ---------------------------------------------------------------------------
  // Windows：GetDiskFreeSpaceExW
  // ---------------------------------------------------------------------------
  static int? _windowsFreeBytes(String path) {
    final DynamicLibrary kernel32 = DynamicLibrary.open('kernel32.dll');
    final _GetDiskFreeSpaceExW call = kernel32
        .lookupFunction<_GetDiskFreeSpaceExWNative, _GetDiskFreeSpaceExW>(
      'GetDiskFreeSpaceExW',
    );
    // 传目录路径也行：系统取它所在的卷。
    final Pointer<Utf16> wide = path.toNativeUtf16();
    final Pointer<Uint64> freeForCaller = calloc<Uint64>();
    final Pointer<Uint64> total = calloc<Uint64>();
    final Pointer<Uint64> totalFree = calloc<Uint64>();
    try {
      final int ok = call(wide, freeForCaller, total, totalFree);
      if (ok == 0) return null;
      final int freeBytes = freeForCaller.value;
      final int totalBytes = total.value;
      if (totalBytes > 0 && freeBytes > totalBytes) return null;
      return freeBytes;
    } finally {
      calloc.free(wide);
      calloc.free(freeForCaller);
      calloc.free(total);
      calloc.free(totalFree);
    }
  }

  // ---------------------------------------------------------------------------
  // Linux / Android：statvfs
  //
  // struct statvfs（64 位）：
  //   unsigned long f_bsize;   // 0
  //   unsigned long f_frsize;  // 8
  //   fsblkcnt_t    f_blocks;  // 16
  //   fsblkcnt_t    f_bfree;   // 24
  //   fsblkcnt_t    f_bavail;  // 32  ← 非特权用户可用块数
  // 32 位（armeabi-v7a）上 unsigned long / fsblkcnt_t 只有 4 字节，偏移整体减半。
  // ---------------------------------------------------------------------------
  static int? _statvfsFreeBytes(String path) {
    final int word = sizeOf<IntPtr>();
    final DynamicLibrary libc = DynamicLibrary.process();
    final _Statvfs statvfs =
        libc.lookupFunction<_StatvfsNative, _Statvfs>('statvfs');
    final Pointer<Uint8> buffer = calloc<Uint8>(512);
    final Pointer<Utf8> cPath = path.toNativeUtf8();
    try {
      if (statvfs(cPath, buffer) != 0) return null;
      final int frsize = _readWord(buffer, word, word);
      final int bavail = _readWord(buffer, word * 4, word);
      if (frsize <= 0 || bavail <= 0) return null;
      final int free = frsize * bavail;
      if (free < _minPlausibleFree) return null;
      return free;
    } finally {
      calloc.free(buffer);
      calloc.free(cPath);
    }
  }

  // ---------------------------------------------------------------------------
  // macOS / iOS：statfs
  //
  // struct statfs（64 位）：
  //   uint32_t f_bsize;   // 0
  //   int32_t  f_iosize;  // 4
  //   uint64_t f_blocks;  // 8
  //   uint64_t f_bfree;   // 16
  //   uint64_t f_bavail;  // 24  ← 非特权用户可用块数
  // ---------------------------------------------------------------------------
  static int? _statfsFreeBytes(String path) {
    final DynamicLibrary libc = DynamicLibrary.process();
    final _Statfs statfs = libc.lookupFunction<_StatfsNative, _Statfs>('statfs');
    final Pointer<Uint8> buffer = calloc<Uint8>(4096);
    final Pointer<Utf8> cPath = path.toNativeUtf8();
    try {
      if (statfs(cPath, buffer) != 0) return null;
      final int bsize = _readWord(buffer, 0, 4);
      final int bavail = _readWord(buffer, 24, 8);
      if (bsize <= 0 || bavail <= 0) return null;
      final int free = bsize * bavail;
      if (free < _minPlausibleFree) return null;
      return free;
    } finally {
      calloc.free(buffer);
      calloc.free(cPath);
    }
  }

  /// 按字节宽度读一个无符号整数（小端；Windows 与 ARM 都是小端）。
  static int _readWord(Pointer<Uint8> buffer, int offset, int width) {
    int value = 0;
    for (int i = width - 1; i >= 0; i--) {
      value = (value << 8) | buffer[offset + i];
    }
    return value;
  }
}

typedef _GetDiskFreeSpaceExWNative = Int32 Function(
    Pointer<Utf16> path, Pointer<Uint64> freeForCaller,
    Pointer<Uint64> total, Pointer<Uint64> totalFree);
typedef _GetDiskFreeSpaceExW = int Function(
    Pointer<Utf16> path, Pointer<Uint64> freeForCaller,
    Pointer<Uint64> total, Pointer<Uint64> totalFree);

typedef _StatvfsNative = Int32 Function(Pointer<Utf8> path, Pointer<Uint8> buffer);
typedef _Statvfs = int Function(Pointer<Utf8> path, Pointer<Uint8> buffer);

typedef _StatfsNative = Int32 Function(Pointer<Utf8> path, Pointer<Uint8> buffer);
typedef _Statfs = int Function(Pointer<Utf8> path, Pointer<Uint8> buffer);
