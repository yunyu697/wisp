import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// 一条"传到一半、还能接着传"的记录。
///
/// 只记**元数据**，真实内容在 `<接收目录>/.wisp-resume/<key>.part` 里。
/// 长度永远以磁盘上的 .part 为准（[ResumeStore.lookup] 会回读），
/// 因为进程可能在写盘和记账之间被杀掉，记账值只能当提示。
class ResumeEntry {
  const ResumeEntry({
    required this.key,
    required this.name,
    required this.size,
    required this.bytes,
    required this.updatedAtMs,
    this.peerAlias = '',
  });

  final String key;
  final String name;
  final int size;
  final int bytes;
  final int updatedAtMs;
  final String peerAlias;

  ResumeEntry copyWith({int? bytes, int? updatedAtMs}) => ResumeEntry(
        key: key,
        name: name,
        size: size,
        bytes: bytes ?? this.bytes,
        updatedAtMs: updatedAtMs ?? this.updatedAtMs,
        peerAlias: peerAlias,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'size': size,
        'bytes': bytes,
        'at': updatedAtMs,
        if (peerAlias.isNotEmpty) 'peer': peerAlias,
      };

  /// 坏数据一律返回 null：账本是加速手段，读不懂就当没有，
  /// 绝不能因为一条脏记录让整个接收链路起不来。
  static ResumeEntry? fromJson(String key, Object? raw) {
    if (raw is! Map) return null;
    final Object? size = raw['size'];
    if (size is! num) return null;
    final String name = raw['name'] is String ? raw['name'] as String : '';
    if (name.isEmpty) return null;
    return ResumeEntry(
      key: key,
      name: name,
      size: size.toInt(),
      bytes: raw['bytes'] is num ? (raw['bytes'] as num).toInt() : 0,
      updatedAtMs: raw['at'] is num ? (raw['at'] as num).toInt() : 0,
      peerAlias: raw['peer'] is String ? raw['peer'] as String : '',
    );
  }
}

/// 断点续传账本：一个接收目录一份，放在 `<接收目录>/.wisp-resume/`。
///
/// 为什么要落盘而不是只留在内存：用户最需要续传的场景恰恰是"传了 3 GB 断了、
/// 关掉应用、第二天再来一次"。只记在内存里，重启一次就全丢，等于没做。
///
/// 目录跟着「保存位置」走：用户换了保存盘，旧盘的半截文件不该被当成新盘的
/// 进度用（跨盘 rename 也不成立），所以 [attach] 换目录时整表重读。
class ResumeStore {
  ResumeStore({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  /// 半截文件和账本所在的子目录名。放在接收目录里面而不是系统临时目录，
  /// 是为了让"续传"和"最终落盘"在同一个卷上——跨卷 rename 会退化成整份复制。
  static const String folderName = '.wisp-resume';
  static const String indexName = 'index.json';
  static const String partSuffix = '.part';

  /// 半截文件留多久。过期就清：用户放弃了这次传输，我们不该永久占着空间。
  static const Duration keepFor = Duration(days: 7);

  final DateTime Function() _clock;
  final Map<String, ResumeEntry> _index = <String, ResumeEntry>{};
  Directory? _root;
  int _diskBytes = 0;

  Directory? get rootDir => _root;

  /// 账本里记住的半截字节数（以磁盘实际长度为准，attach 与每次写入后刷新）。
  int get bytes => _diskBytes;

  /// 可续传的文件条数。
  int get count => _index.length;

  static final String _sep = Platform.pathSeparator;

  /// 绑定接收目录；同一个目录重复调用是空操作。
  Future<void> attach(Directory receiveDir) async {
    final String path =
        '${receiveDir.absolute.path}$_sep$folderName';
    if (_root?.path == path) return;
    final Directory dir = Directory(path);
    if (!await dir.exists()) await dir.create(recursive: true);
    _root = dir;
    await _reload();
  }

  Future<void> _reload() async {
    _index.clear();
    final Directory? dir = _root;
    if (dir == null) {
      _diskBytes = 0;
      return;
    }
    final File indexFile = File('${dir.path}$_sep$indexName');
    try {
      if (await indexFile.exists()) {
        final Object? decoded = jsonDecode(await indexFile.readAsString());
        if (decoded is Map) {
          for (final MapEntry<Object?, Object?> e in decoded.entries) {
            final String key = e.key.toString();
            final ResumeEntry? entry = ResumeEntry.fromJson(key, e.value);
            if (entry == null) continue;
            if (!_isKey(key)) continue;
            _index[key] = entry;
          }
        }
      }
    } catch (_) {
      // 账本坏了就当空表：.part 会在 GC 时被清掉，不会无限堆积。
      _index.clear();
    }
    // 账本里没有的 .part 是孤儿：上次进程在"建文件"和"写账本"之间被杀掉，
    // 或者账本被清过。没有名字和大小的半截文件续不了，直接清掉，
    // 否则它会一直占着空间、用户也没有任何入口能看到它。
    try {
      await for (final FileSystemEntity entity in _root!.list()) {
        if (entity is! File) continue;
        final String name = entity.path.split(_sep).last;
        if (!name.endsWith(partSuffix)) continue;
        final String key = name.substring(0, name.length - partSuffix.length);
        if (_index.containsKey(key)) continue;
        try {
          await entity.delete();
        } catch (_) {
          // noqa: SWALLOW 删不掉下次再试。
        }
      }
    } catch (_) {
      // noqa: SWALLOW 目录被移走之类：账本照常可用。
    }

    // 账本只当提示：真实长度以 .part 为准，缺文件的条目直接丢掉。
    int total = 0;
    final List<String> gone = <String>[];
    for (final ResumeEntry entry in _index.values.toList()) {
      final File part = partFile(entry.key);
      if (!await part.exists()) {
        gone.add(entry.key);
        continue;
      }
      final int len = await part.length();
      if (len <= 0 || len >= entry.size) {
        gone.add(entry.key);
        continue;
      }
      _index[entry.key] = entry.copyWith(bytes: len);
      total += len;
    }
    _diskBytes = total;
    if (gone.isNotEmpty) {
      for (final String key in gone) {
        _index.remove(key);
        // 长度已经等于（或超过）声明的文件：这份半截没有续传价值，留着只会占地方。
        try {
          final File part = partFile(key);
          if (await part.exists()) await part.delete();
        } catch (_) {
          // noqa: SWALLOW 删不掉不影响接收，下次 attach 还会再试。
        }
      }
      await _writeIndex();
    } else if (_index.isNotEmpty) {
      await _writeIndex();
    }
  }

  /// 半截文件路径。key 由 [keyFor] 生成，恒为十六进制，落点安全。
  File partFile(String key) => File('${_root!.path}$_sep$key$partSuffix');

  /// 记下（或更新）一条可续传记录。`bytes` 只是提示，读取时会以磁盘为准。
  Future<void> record({
    required String key,
    required String name,
    required int size,
    required int bytes,
    String peerAlias = '',
  }) async {
    final Directory? dir = _root;
    if (dir == null) return;
    _index[key] = ResumeEntry(
      key: key,
      name: name,
      size: size,
      bytes: bytes,
      updatedAtMs: _clock().millisecondsSinceEpoch,
      peerAlias: peerAlias,
    );
    _diskBytes = await _measure();
    await _writeIndex();
  }

  /// 查"这个文件还能从多少字节接着传"。返回的 bytes 已经从磁盘复核过。
  Future<ResumeEntry?> lookup(String key) async {
    final ResumeEntry? entry = _index[key];
    if (entry == null) return null;
    final File part = partFile(key);
    if (!await part.exists()) {
      _index.remove(key);
      _diskBytes = await _measure();
      await _writeIndex();
      return null;
    }
    final int len = await part.length();
    if (len <= 0 || len >= entry.size) {
      // 已经收满（或磁盘上根本不是这东西）——不能拿它当"继续点"。
      if (len >= entry.size) await discard(key);
      return null;
    }
    return entry.copyWith(bytes: len);
  }

  /// 校验通过：把半截文件改名成最终文件。
  ///
  /// 同卷 rename 是原子的；万一失败（杀毒软件锁住、跨卷）退回复制 + 删除，
  /// 保住的是用户的文件，不是这点开销。
  Future<void> commit(String key, File target) async {
    final File part = partFile(key);
    bool moved = false;
    try {
      await part.rename(target.path);
      moved = true;
    } catch (_) {
      await part.copy(target.path);
      try {
        await part.delete();
      } catch (_) {
        // noqa: SWALLOW 复制成功、旧半截删不掉：删不掉的那份会在 GC 时清。
      }
      moved = await target.exists();
    }
    if (!moved) throw const FileSystemException('半截文件没能改名成最终文件');
    _index.remove(key);
    _diskBytes = await _measure();
    await _writeIndex();
  }

  Future<void> discard(String key) async {
    if (_index.remove(key) == null && _root == null) return;
    try {
      final File part = partFile(key);
      if (await part.exists()) await part.delete();
    } catch (_) {
      // noqa: SWALLOW 删不掉就留着，GC 会再试。
    }
    _diskBytes = await _measure();
    await _writeIndex();
  }

  /// 用户主动清空（设置页「续传缓存」）。
  Future<void> clear() async {
    _index.clear();
    final Directory? dir = _root;
    if (dir != null) {
      try {
        await for (final FileSystemEntity entity in dir.list()) {
          if (entity is! File) continue;
          final String name = entity.path.split(_sep).last;
          if (!name.endsWith(partSuffix)) continue;
          try {
            await entity.delete();
          } catch (_) {
            // noqa: SWALLOW 单个删不掉不影响其余。
          }
        }
      } catch (_) {
        // noqa: SWALLOW 目录被移走之类：账本清空即算完成。
      }
    }
    _diskBytes = 0;
    await _writeIndex();
  }

  /// 清掉过期的半截文件。启动时跑一次即可：会删掉的只有"用户已经不管了"的残留。
  Future<int> gc({Duration maxAge = keepFor, Set<String> protect = const <String>{}}) async {
    final DateTime now = _clock();
    final List<String> gone = <String>[];
    for (final ResumeEntry entry in _index.values) {
      if (protect.contains(entry.key)) continue;
      final int at = entry.updatedAtMs;
      if (at <= 0 || now.difference(DateTime.fromMillisecondsSinceEpoch(at)) > maxAge) {
        gone.add(entry.key);
      }
    }
    for (final String key in gone) {
      _index.remove(key);
      try {
        final File part = partFile(key);
        if (await part.exists()) await part.delete();
      } catch (_) {
        // noqa: SWALLOW 删不掉的那份下次再删。
      }
    }
    if (gone.isNotEmpty) {
      _diskBytes = await _measure();
      await _writeIndex();
    }
    return gone.length;
  }

  Future<int> _measure() async {
    int total = 0;
    for (final String key in _index.keys.toList()) {
      try {
        final File part = partFile(key);
        if (await part.exists()) total += await part.length();
      } catch (_) {
        // noqa: SWALLOW 读不到就当 0：这只是个显示值。
      }
    }
    return total;
  }

  Future<void> _writeIndex() async {
    final Directory? dir = _root;
    if (dir == null) return;
    final Map<String, dynamic> payload = <String, dynamic>{
      for (final MapEntry<String, ResumeEntry> e in _index.entries) e.key: e.value.toJson(),
    };
    try {
      await File('${dir.path}$_sep$indexName')
          .writeAsString(jsonEncode(payload), flush: true);
    } catch (_) {
      // noqa: SWALLOW 写不进账本不影响传输：下次凭 .part 还能按磁盘长度续，只是少了文件名。
    }
  }

  static bool _isKey(String key) =>
      key.length == 32 && RegExp(r'^[0-9a-f]{32}$').hasMatch(key);

  /// 一个文件的续传身份。
  ///
  /// 四项缺一不可：谁发的、叫什么、多大、源文件的 mtime。少了任何一项都会
  /// 把"另一个同名同大小的文件"错认成同一个东西，续传就会拼出一个坏文件。
  /// 发送端没报 mtime（老客户端）时两边都按 0 算，仍然一致。
  static String keyFor({
    required String peer,
    required String name,
    required int size,
    required int mtimeMs,
  }) {
    final String raw = 'wisp-resume-v1\n${peer.trim().toLowerCase()}\n'
        '${name.trim()}\n$size\n$mtimeMs';
    return sha256.convert(utf8.encode(raw)).toString().substring(0, 32);
  }
}
