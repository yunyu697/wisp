import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/core/utils/pickers.dart';
import 'package:wisp/models/transfer.dart';

/// 「点按钮选文件夹」这条链路的可测部分：把 `FilePicker.platform` 换成
/// 一个只会返回固定路径的假实现，验 `Pickers.pickFolder` 自己做的三件事——
/// 取消不产生条目、选中就整棵展开、对话框标题真的传下去。
///
/// 真正测不到的只剩系统对话框本身的绘制（那是操作系统的窗口，不是本应用
/// 的界面），所以这一屏在报告里按「机侧截图取证」单列，不再挂在自动化分母里。
class _FixedPicker extends FilePicker {
  _FixedPicker(this.path, {this.throws = false});

  final String? path;
  final bool throws;
  String? seenTitle;

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    bool lockParentWindow = false,
    String? initialDirectory,
  }) async {
    seenTitle = dialogTitle;
    if (throws) {
      throw const FileSystemException('选择器没能打开');
    }
    return path;
  }
}

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wisp-pick-test');
    await File('${root.path}${Platform.pathSeparator}说明.txt')
        .writeAsString('hi');
    await Directory('${root.path}${Platform.pathSeparator}子目录').create();
    await File('${root.path}${Platform.pathSeparator}子目录'
            '${Platform.pathSeparator}b.png')
        .writeAsBytes(List<int>.filled(1024, 5));
  });

  tearDown(() async {
    // 不还原 `FilePicker.platform`：`_instance` 是 late 字段，只有真机插件
    // 注册时才会被赋值，测试进程里读它本身就是 LateInitializationError。
    // 这个文件里没有任何用例需要真实选择器，装回原值反而会崩。
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('用户取消：返回空清单，不造半个文件', () async {
    final _FixedPicker fake = _FixedPicker(null);
    FilePicker.platform = fake;

    final List<TransferFile> files = await Pickers.pickFolder();

    expect(files, isEmpty);
    // 标题是界面上唯一由本应用决定的文案，传丢了用户看到的就是系统默认标题。
    expect(fake.seenTitle, '选择要发送的文件夹');
  });

  test('选中目录：整棵展开，名字带根目录名', () async {
    FilePicker.platform = _FixedPicker(root.path);

    final List<TransferFile> files = await Pickers.pickFolder();

    expect(files.length, 2);
    final String rootName =
        root.uri.pathSegments.lastWhere((String s) => s.isNotEmpty);
    expect(
      files.map((TransferFile f) => f.name).toSet(),
      <String>{'$rootName/说明.txt', '$rootName/子目录/b.png'},
    );
    expect(files.every((TransferFile f) => f.size > 0), isTrue);
  });

  test('选择器抛异常时原样上抛，不吞成空清单', () async {
    // 吞掉异常会让用户以为「什么都没选」，实际是对话框起不来——
    // 归因错一次，排查就要多绕一圈。
    FilePicker.platform = _FixedPicker(null, throws: true);
    await expectLater(Pickers.pickFolder(), throwsA(isA<FileSystemException>()));
  });
}
