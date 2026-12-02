// 两件事必须成立，否则"错误提示"全是白做的：
// 1. 传输失败的原因要跟着消息落到会话里（重启后还能看到），而不是只在内存里飘一下；
// 2. 失败的文件消息点"重试"要真的重发文件——以前走的是文字投递，
//    实际给对方发一条空文本，文件一个字节都没动。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/state/app_state.dart';

/// 拿一个确定没人监听的端口：连上去立刻被拒，失败路径跑得很快。
int _deadPort() => 1;

WispDevice _deadDevice() => WispDevice(
      alias: 'GonePeer',
      ip: '127.0.0.1',
      fingerprint: 'gone-fp',
      port: _deadPort(),
      https: false,
    );

Future<File> _payload(Directory root, String name, int bytes) async {
  final File file = File('${root.path}${Platform.pathSeparator}$name');
  await file.writeAsBytes(List<int>.filled(bytes, 5));
  return file;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('wisp-surface');
  });
  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('发送失败的原因必须写进会话消息，并能落盘再读回来', () async {
    final File file = await _payload(root, 'big.bin', 4096);
    final AppState state = AppState();

    final String? error = await state.sendTo(
      _deadDevice(),
      files: <TransferFile>[
        TransferFile(
          id: file.path,
          name: 'big.bin',
          size: await file.length(),
          path: file.path,
        ),
      ],
    );
    expect(error, isNotNull, reason: '对方端口不通，这次发送必然失败');

    final Conversation conversation =
        state.conversations.firstWhere((Conversation c) => c.messages.isNotEmpty);
    final ChatMessage message = conversation.messages.last;
    expect(message.failed, isTrue, reason: '失败的消息必须标成失败态');
    expect((message.error ?? '').trim(), isNotEmpty,
        reason: '用户看到红字却不知道原因，等于没提示');

    // 落盘再读回：重启之后这个原因还得在。
    final ChatMessage restored = ChatMessage.fromJson(message.toJson());
    expect(restored.failed, isTrue);
    expect(restored.error, message.error);
  });

  test('文件已经不在了：重试必须说清楚，而不是发一条空文本过去', () async {
    final AppState state = AppState();
    final ChatMessage message = ChatMessage(
      id: 'files-gone',
      direction: MessageDirection.outgoing,
      text: '',
      time: DateTime(2026, 12, 1, 10),
      status: MessageStatus.failed,
      error: '上次没传完',
      attachments: <ChatAttachment>[
        ChatAttachment(
          name: 'gone.bin',
          size: 4096,
          path: '${root.path}${Platform.pathSeparator}not-here.bin',
        ),
      ],
    );

    final String? error = await state.resendMessage(_deadDevice(), message);
    expect(error, contains('不在原来的位置'),
        reason: '文件没了要直说，实际：$error');
    expect(state.sessions, isEmpty, reason: '文件都没了，不该建出一次传输');
  });

  test('文件还在：重试要走文件通道，建出的是文件会话而不是文字', () async {
    final File file = await _payload(root, 'again.bin', 2048);
    final AppState state = AppState();
    final ChatMessage message = ChatMessage(
      id: 'files-again',
      direction: MessageDirection.outgoing,
      text: '',
      time: DateTime(2026, 12, 1, 10),
      status: MessageStatus.failed,
      error: '上次没传完',
      attachments: <ChatAttachment>[
        ChatAttachment(name: 'again.bin', size: 2048, path: file.path),
      ],
    );

    await state.resendMessage(_deadDevice(), message);

    expect(state.sessions, isNotEmpty, reason: '重试要建出一次真实传输');
    final TransferSession session = state.sessions.first;
    expect(session.files.single.name, 'again.bin',
        reason: '重试必须是这个文件，而不是一条空文本');
    expect(session.files.single.size, 2048);
  });
}
