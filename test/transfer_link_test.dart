import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/sender_service.dart';

/// 传输链路的真链路测试：真 `HttpServer` + 产品自己的 `SenderService`。
///
/// 为什么单独一个文件、且用纯 `test` 而不用 `testWidgets`：
/// `flutter_test` 一初始化绑定就把 `HttpClient` 全局换成只回 400 的假客户端
/// （`HttpOverrides.global = _MockHttpOverrides()`），在 `testWidgets` 里
/// 连 `runAsync` 都摘不掉它，任何真 socket 请求都到不了对端。纯 `test` 不初始化
/// 那套绑定，`HttpOverrides.global` 写空即可拿到真客户端。
///
/// 界面侧的普查在 `ui_audit_probe_test.dart`，喂给它的是磁盘上真读出来的字节；
/// 这里负责证明「协议这一步也是真的」。
void main() {
  HttpServer? server;
  late SenderService sender;
  late Directory tmp;

  setUp(() async {
    HttpOverrides.global = null;
    tmp = await Directory.systemTemp.createTemp('wisp-link');
    sender = SenderService(
      alias: 'Tyler 的 MacBook',
      fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
      deviceKind: 'desktop',
      port: 53317,
      secure: false,
    );
  });

  tearDown(() async {
    await server?.close(force: true);
    server = null;
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  Future<WispDevice> startPeer({
    int prepareStatus = 200,
    int uploadStatus = 200,
    List<Map<String, Object?>>? log,
  }) async {
    final HttpServer bound = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server = bound;
    bound.listen((HttpRequest request) async {
      final String path = request.uri.path;
      try {
        if (path.endsWith('prepare-upload')) {
          final String body = await utf8.decoder.bind(request).join();
          log?.add(<String, Object?>{'prepareBody': body.length});
          request.response.statusCode = prepareStatus;
          if (prepareStatus == 200) {
            final Map<String, dynamic> json =
                jsonDecode(body) as Map<String, dynamic>;
            final Map<String, dynamic> files =
                (json['files'] as Map<String, dynamic>?) ?? <String, dynamic>{};
            request.response.headers.contentType = ContentType.json;
            request.response.write(jsonEncode(<String, dynamic>{
              'sessionId': 'peer-session',
              'files': <String, String>{
                for (final String id in files.keys) id: 'token-$id',
              },
            }));
          }
          await request.response.close();
          return;
        }
        if (path.endsWith('upload')) {
          int bytes = 0;
          await for (final List<int> part in request) {
            bytes += part.length;
          }
          log?.add(<String, Object?>{
            'uploadBytes': bytes,
            'query': request.uri.query,
            'method': request.method,
          });
          request.response.statusCode = uploadStatus;
          if (uploadStatus != 200) {
            request.response.write('receiver disk full');
          }
          await request.response.close();
          return;
        }
        request.response.statusCode = 200;
        await request.response.close();
      } catch (_) {
        try {
          await request.response.close();
        } catch (_) {
          // 对端已断开。
        }
      }
    });
    return WispDevice(
      alias: '客厅的 Mac mini',
      ip: InternetAddress.loopbackIPv4.address,
      port: bound.port,
      fingerprint: 'b' * 32,
      kind: DeviceKind.desktop,
      https: false,
    );
  }

  Future<List<TransferFile>> makeFiles(int count, int size) async {
    final List<TransferFile> files = <TransferFile>[];
    for (int i = 0; i < count; i++) {
      final File file = File('${tmp.path}${Platform.pathSeparator}f$i.bin');
      await file.writeAsBytes(List<int>.filled(size, 7));
      files.add(TransferFile(
        id: 'f$i',
        name: 'f$i.bin',
        size: size,
        path: file.path,
        mime: 'application/octet-stream',
      ));
    }
    return files;
  }

  test('prepare 拿到会话号与令牌，upload 把字节真的送到对端', () async {
    final List<Map<String, Object?>> log = <Map<String, Object?>>[];
    final WispDevice peer = await startPeer(log: log);
    final TransferSession session = TransferSession(
      id: 's1',
      peerAlias: peer.alias,
      peerIp: peer.ip,
      direction: TransferDirection.outgoing,
      files: await makeFiles(2, 96 * 1024),
    );

    await sender.prepare(session, peer);
    expect(session.remoteSessionId, 'peer-session');
    expect(session.tokens.length, 2);
    expect(session.status, TransferStatus.active);

    int ticks = 0;
    await sender.uploadAll(session, peer, onProgress: () => ticks++);

    final List<Map<String, Object?>> uploads = log
        .where((Map<String, Object?> e) => e.containsKey('uploadBytes'))
        .toList();
    expect(uploads.length, 2);
    final int sentBytes = uploads.fold<int>(
        0, (int sum, Map<String, Object?> e) => sum + (e['uploadBytes']! as int));
    expect(sentBytes, 2 * 96 * 1024);
    // 令牌与会话号必须真的挂到查询串上，否则对端按无效会话拒收。
    for (final Map<String, Object?> e in uploads) {
      final String query = e['query']! as String;
      expect(query, contains('sessionId=peer-session'));
      expect(query, contains('token=token-f'));
    }
    expect(ticks, greaterThan(0));
    expect(session.doneBytes, 2 * 96 * 1024);
    expect(session.progress, 1);
  });

  test('对端 500 时抛出可读原因，不带原始异常文本', () async {
    final WispDevice peer = await startPeer(uploadStatus: 500);
    final TransferSession session = TransferSession(
      id: 's2',
      peerAlias: peer.alias,
      peerIp: peer.ip,
      direction: TransferDirection.outgoing,
      files: await makeFiles(1, 32 * 1024),
    );
    await sender.prepare(session, peer);
    Object? thrown;
    try {
      await sender.uploadAll(session, peer);
    } catch (e) {
      thrown = e;
    }
    expect(thrown, isA<SendFailure>());
    expect((thrown! as SendFailure).message, contains('写盘失败'));
  });

  test('对端没开（端口关掉）时报的是「对方没有在接收」', () async {
    final HttpServer probe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final int port = probe.port;
    await probe.close(force: true);
    final WispDevice peer = WispDevice(
      alias: '客厅的 Mac mini',
      ip: InternetAddress.loopbackIPv4.address,
      port: port,
      fingerprint: 'b' * 32,
      kind: DeviceKind.desktop,
      https: false,
    );
    final TransferSession session = TransferSession(
      id: 's3',
      peerAlias: peer.alias,
      peerIp: peer.ip,
      direction: TransferDirection.outgoing,
      files: await makeFiles(1, 1024),
    );
    Object? thrown;
    try {
      await sender.prepare(session, peer);
    } catch (e) {
      thrown = e;
    }
    // prepare 自己不吞 SocketException，翻成用户话术的是 describeFailure；
    // 界面层（AppState.sendTo）走的正是这一步，所以这里测的就是它。
    expect(thrown, isA<SocketException>());
    expect(SenderService.describeFailure(thrown!), contains('没有在接收'));
  });
}
