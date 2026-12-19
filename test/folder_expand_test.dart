import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/core/utils/pickers.dart';
import 'package:wisp/models/transfer.dart';

/// 文件夹展开：真在临时目录里搭一棵树，不 mock 文件系统。
///
/// 这条链路以前只有「点按钮选文件夹」能触发，而系统原生目录选择器在
/// widget test 里拿不到界面，于是整段逻辑一次没被验过。这里直接调
/// `expandFolder`，把三类真机上必现的情况钉住：
/// 1. 名字必须带「根目录名/相对路径」，接收端才能还原结构；
/// 2. 空目录不产生条目（否则待发清单里会多出 0 字节的假文件）；
/// 3. 选择器带回来的尾分隔符不能把相对路径切歪一个字符。
void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wisp-expand-test');
    // 两级目录 + 中文名 + 一个空目录。
    await Directory('${root.path}${Platform.pathSeparator}子目录'
            '${Platform.pathSeparator}更深一层')
        .create(recursive: true);
    await Directory('${root.path}${Platform.pathSeparator}空目录').create();
    await File('${root.path}${Platform.pathSeparator}a.txt')
        .writeAsString('hello');
    await File('${root.path}${Platform.pathSeparator}子目录'
            '${Platform.pathSeparator}b.png')
        .writeAsBytes(List<int>.filled(2048, 7));
    await File('${root.path}${Platform.pathSeparator}子目录'
            '${Platform.pathSeparator}更深一层'
            '${Platform.pathSeparator}会议记录.pdf')
        .writeAsBytes(List<int>.filled(4096, 3));
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('展开后名字带根目录名，相对路径用斜杠，大小与 MIME 都真读', () async {
    final String rootName =
        root.uri.pathSegments.lastWhere((String s) => s.isNotEmpty);
    final List<TransferFile> files = await Pickers.expandFolder(root.path);

    expect(files.length, 3);
    final Map<String, TransferFile> byName = <String, TransferFile>{
      for (final TransferFile f in files) f.name: f,
    };
    final TransferFile txt = byName['$rootName/a.txt']!;
    expect(txt.size, 5);
    expect(txt.mime, 'text/plain');
    expect(txt.path, '${root.path}${Platform.pathSeparator}a.txt');

    final TransferFile png = byName['$rootName/子目录/b.png']!;
    expect(png.size, 2048);
    expect(png.mime, 'image/png');

    final TransferFile pdf = byName['$rootName/子目录/更深一层/会议记录.pdf']!;
    expect(pdf.size, 4096);
    expect(pdf.mime, 'application/pdf');
  });

  test('尾分隔符不影响相对路径切分', () async {
    final String rootName =
        root.uri.pathSegments.lastWhere((String s) => s.isNotEmpty);
    final List<TransferFile> files = await Pickers.expandFolder(
        '${root.path}${Platform.pathSeparator}');
    expect(files.length, 3);
    expect(
      files.map((TransferFile f) => f.name),
      everyElement(startsWith('$rootName/')),
    );
  });

  test('空目录不产生条目', () async {
    final Directory empty =
        Directory('${root.path}${Platform.pathSeparator}空目录');
    final List<TransferFile> files = await Pickers.expandFolder(empty.path);
    expect(files, isEmpty);
  });
}