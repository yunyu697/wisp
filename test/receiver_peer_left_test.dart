// 对方点了发送、等了一会没人接收就撤了（或手机被系统杀掉、换了网络），
// 接收端把 200 写回去时**不会报错**——数据进了内核缓冲，RST 之后只是丢掉。
// 所以"写回应答失败"这条路抓不到，只能靠时间：确认后迟迟不来第一个字节，
// 就说明对方已经走了。不处理的话，列表里会留一条永远不动的"接收中"，
// 用户只能等三分钟清扫器来收尸，期间还会以为是自己网络坏了。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/core/constants.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/services/settings_service.dart';

/// 发一条 /prepare-upload，读到 200 就立刻走人，一个字节都不上传。
Future<int> _prepareThenLeave(int port) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest request = await client.postUrl(
        Uri.parse('http://127.0.0.1:$port${WispProtocol.prepareUploadPath}'));
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(<String, dynamic>{
      'info': <String, dynamic>{
        'alias': 'GoneSender',
        'version': '2.2.8',
        'deviceModel': 'windows',
        'deviceType': 'desktop',
        'fingerprint': 'gone-fp',
        'port': port,
        'protocol': 'http',
        'download': false,
      },
      'files': <String, dynamic>{
        'f1': <String, dynamic>{
          'id': 'f1',
          'fileName': 'gone.bin',
          'size': 1024,
          'fileType': 'application/octet-stream',
        },
      },
    }));
    final HttpClientResponse response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  } finally {
    client.close(force: true);
  }
}

void main() {
  test('对方确认后没开始传就走了：会话必须就地判失败，不能留一条永动的"接收中"', () async {
    final Directory saveDir = await Directory.systemTemp.createTemp('wisp-gone');
    addTearDown(() async {
      if (await saveDir.exists()) await saveDir.delete(recursive: true);
    });

    final List<String> logs = <String>[];
    final List<TransferSession> finished = <TransferSession>[];
    final ReceiverService receiver = ReceiverService(
      settings: WispSettings(
        alias: 'GonePeer',
        fingerprint: 'gone-peer-fp',
        encryption: false,
        saveDirectory: saveDir.path,
        port: 0,
      ),
      onIncoming: (IncomingRequest request) async => const ReceiveDecision.accept(),
      onProgress: (TransferSession session) {},
      onFinished: (TransferSession session) => finished.add(session),
      onLog: (String message) => logs.add(message),
      onMessage: (IncomingMessage message) {},
      // 产品默认 30 秒，测试压到 150ms 走同一条判定。
      neverStartedAfter: const Duration(milliseconds: 150),
    );
    await receiver.start();
    addTearDown(receiver.stop);

    expect(await _prepareThenLeave(receiver.boundPort!), 200,
        reason: '确认接收这一步本身要成功，否则测的不是这条路径');

    // 150ms 还没过就扫：此时"刚建立"的会话不能被误杀。
    receiver.debugSweepStaleSessions();
    expect(finished, isEmpty,
        reason: '刚确认就扫，不能把还没开始的会话直接判死');

    await Future<void>.delayed(const Duration(milliseconds: 300));
    receiver.debugSweepStaleSessions();

    for (int i = 0; i < 20 && finished.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    expect(finished, hasLength(1),
        reason: '必须回报一次结束，否则界面停在"接收中"不动\n日志：\n${logs.join('\n')}');
    expect(finished.first.status, TransferStatus.failed);
    expect(finished.first.error ?? '', contains('没有开始传输'),
        reason: '要说清是对方没开始，而不是本机存储坏了，实际：${finished.first.error}');
    expect(logs.join('\n'), contains('清理了'),
        reason: '清理要留痕，排查时能看出来是谁被收的尸');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
