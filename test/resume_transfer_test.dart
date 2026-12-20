// 断点续传：身份判定、账本、协议扩展、真链路续传。
//
// 这一组用例守的是三件容易在别处悄悄退化的事：
// 1. 续传身份必须把「谁发的 / 叫什么 / 多大 / mtime」都算进去，
//    少一项就会把另一个文件错认成同一个，拼出一个内容对不上的文件；
// 2. 半截内容不能出现在用户的下载目录里，校验通过前它只是 .part；
// 3. 老客户端（不带 offset）仍然能整传——协议扩展不能把兼容性搞坏。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/services/resume_store.dart';
import 'package:wisp/services/sender_service.dart';
import 'package:wisp/services/settings_service.dart';
import 'package:wisp/core/constants.dart';

final String _peer = 'a' * 64;

String _key(TempFile file, {String name = 'big.bin', String? peer}) =>
    ResumeStore.keyFor(
      peer: peer ?? _peer,
      name: name,
      size: file.size,
      mtimeMs: file.mtimeMs,
    );

class TempFile {
  TempFile(this.file, this.size, this.mtimeMs);
  final File file;
  final int size;
  final int mtimeMs;
}

void main() {
  group('续传身份', () {
    test('四项都参与计算：换任何一项都不是同一个文件', () async {
      final Directory root = await Directory.systemTemp.createTemp('wisp-key');
      addTearDown(() => root.delete(recursive: true));
      final File f = File('${root.path}${Platform.pathSeparator}big.bin');
      await f.writeAsBytes(List<int>.filled(1024, 1));
      final TempFile t = TempFile(f, 1024, 1700000000000);

      final String base = _key(t);
      expect(base, matches(RegExp(r'^[0-9a-f]{32}$')));
      // 同样的输入必须稳定：否则"第二天再发一次"永远接不上。
      expect(_key(t), base);
      expect(_key(t, name: 'other.bin'), isNot(base));
      expect(_key(t, peer: 'b' * 64), isNot(base));
      expect(
        ResumeStore.keyFor(
            peer: _peer, name: 'big.bin', size: 2048, mtimeMs: t.mtimeMs),
        isNot(base),
      );
      // 内容被覆盖过（大小不变、mtime 变了）必须换身份：
      // 否则会把旧半截和新内容拼在一起，得到一个静默损坏的文件。
      expect(
        ResumeStore.keyFor(
            peer: _peer, name: 'big.bin', size: 1024, mtimeMs: t.mtimeMs + 1),
        isNot(base),
      );
    });
  });

  group('账本', () {
    test('记一条、读回来、改名成最终文件', () async {
      final Directory root = await Directory.systemTemp.createTemp('wisp-store');
      addTearDown(() => root.delete(recursive: true));
      final Directory inbox =
          await Directory('${root.path}${Platform.pathSeparator}inbox')
              .create(recursive: true);
      final ResumeStore store = ResumeStore();
      await store.attach(inbox);

      const String key = '0123456789abcdef0123456789abcdef';
      final File part = store.partFile(key);
      await part.writeAsBytes(List<int>.filled(300, 9));
      await store.record(key: key, name: 'a.bin', size: 1000, bytes: 300);

      final ResumeEntry? entry = await store.lookup(key);
      expect(entry, isNotNull);
      expect(entry!.bytes, 300, reason: '长度必须以 .part 为准');
      expect(store.bytes, 300);

      final File target =
          File('${inbox.path}${Platform.pathSeparator}a.bin');
      await store.commit(key, target);
      expect(await target.length(), 300);
      expect(await part.exists(), isFalse);
      expect(await store.lookup(key), isNull);
      expect(store.bytes, 0);
    });

    test('过期残片会被清掉，孤儿 .part 也会被清掉', () async {
      final Directory root = await Directory.systemTemp.createTemp('wisp-gc');
      addTearDown(() => root.delete(recursive: true));
      final Directory inbox =
          await Directory('${root.path}${Platform.pathSeparator}inbox')
              .create(recursive: true);
      DateTime now = DateTime(2026, 1, 1);
      final ResumeStore store = ResumeStore(clock: () => now);
      await store.attach(inbox);

      const String oldKey = '11111111111111111111111111111111';
      await store.partFile(oldKey).writeAsBytes(List<int>.filled(10, 1));
      await store.record(key: oldKey, name: 'old.bin', size: 100, bytes: 10);

      now = now.add(const Duration(days: 8));
      expect(await store.gc(), 1);
      expect(await store.partFile(oldKey).exists(), isFalse);

      // 账本里没有的 .part：上次进程在"建文件"和"写账本"之间被杀掉留下的。
      final File orphan = File(
          '${inbox.path}${Platform.pathSeparator}${ResumeStore.folderName}'
          '${Platform.pathSeparator}22222222222222222222222222222222.part');
      await orphan.writeAsBytes(<int>[1, 2, 3]);
      // 重新 attach 一次（换目录再换回来）就会走到清理逻辑。
      await store.attach(Directory('${root.path}${Platform.pathSeparator}other'));
      await store.attach(inbox);
      expect(await orphan.exists(), isFalse);
    });
  });

  group('真链路', () {
    late Directory root;
    late Directory inbox;
    late File payload;
    late List<TransferSession> finished;
    late ReceiverService receiver;

    const int totalSize = 1024 * 1024;
    const int halfSize = 400 * 1024;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('wisp-resume-e2e');
      inbox = await Directory('${root.path}${Platform.pathSeparator}inbox')
          .create(recursive: true);
      payload = File('${root.path}${Platform.pathSeparator}big.bin');
      final List<int> bytes = List<int>.generate(totalSize, (int i) => i % 251);
      await payload.writeAsBytes(bytes);
      finished = <TransferSession>[];
      receiver = ReceiverService(
        settings: WispSettings(
          alias: 'ResumePeer',
          fingerprint: _peer,
          encryption: false,
          saveDirectory: inbox.path,
          port: 0,
        ),
        onIncoming: (IncomingRequest request) async =>
            const ReceiveDecision.accept(),
        onProgress: (TransferSession session) {},
        onFinished: (TransferSession session) => finished.add(session),
        onLog: (String message) {},
        onMessage: (IncomingMessage message) {},
      );
      await receiver.start();
    });

    tearDown(() async {
      await receiver.stop();
      await root.delete(recursive: true);
    });

    WispDevice peer(int port) => WispDevice(
          alias: 'ResumePeer',
          ip: '127.0.0.1',
          fingerprint: _peer,
          port: port,
          https: false,
        );

    SenderService sender(int port) => SenderService(
          alias: 'ResumeSender',
          fingerprint: 'b' * 64,
          deviceKind: 'desktop',
          port: port,
          secure: false,
        );

    TransferSession session(String id) => TransferSession(
          id: id,
          peerAlias: 'ResumePeer',
          peerIp: '127.0.0.1',
          direction: TransferDirection.outgoing,
          files: <TransferFile>[
            TransferFile(
              id: 'f1',
              name: 'big.bin',
              size: totalSize,
              path: payload.path,
            ),
          ],
        );

    /// 只推前 [bytes] 个字节就收手，模拟"对端半路走人"。
    Future<int> pushThenStop(
      int port,
      TransferSession s,
      int bytes,
    ) async {
      final HttpClient client = HttpClient();
      try {
        final Uri uri = Uri.parse('http://127.0.0.1:$port${WispProtocol.uploadPath}')
            .replace(queryParameters: <String, String>{
          'sessionId': s.remoteSessionId ?? s.id,
          'fileId': 'f1',
          'token': s.tokens['f1'] ?? '',
        });
        final HttpClientRequest request = await client.postUrl(uri);
        request.headers.contentType = ContentType.binary;
        request.contentLength = bytes;
        final RandomAccessFile raf = await payload.open();
        request.add(await raf.read(bytes));
        await raf.close();
        final HttpClientResponse response = await request.close();
        await response.drain<void>();
        return response.statusCode;
      } finally {
        client.close(force: true);
      }
    }

    test('半截内容不进下载目录，第二次发送从断点接着传', () async {
      final int port = receiver.boundPort!;

      // 第一次：推一半就停。
      final TransferSession first = session('s1');
      await sender(port).prepare(first, peer(port));
      expect(await pushThenStop(port, first, halfSize), 400);

      for (int i = 0; i < 50 && finished.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(finished, hasLength(1));
      expect(finished.first.status, TransferStatus.failed);
      expect(
        await File('${inbox.path}${Platform.pathSeparator}big.bin').exists(),
        isFalse,
        reason: '校验没通过前，半截内容不能出现在用户的下载目录里',
      );

      // 第二次：同一个文件再发一次，对端应当直接给出续传位置。
      final TransferSession second = session('s2');
      await sender(port).prepare(second, peer(port));
      final int? offset = second.resumeOffsets['f1'];
      expect(offset, isNotNull, reason: '第二次 prepare 必须拿到续传位置');
      expect(offset, inInclusiveRange(halfSize, halfSize + 1));

      await sender(port).uploadAll(second, peer(port));
      expect(second.status, TransferStatus.completed);
      expect(second.resumedBytes, offset,
          reason: '界面要能说清"这次省掉了多少"');

      for (int i = 0; i < 60 && finished.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(finished, hasLength(2));
      final TransferSession incoming = finished.last;
      expect(incoming.status, TransferStatus.completed);
      expect(incoming.resumedBytes, offset,
          reason: '接收端也要如实记下续传了多少');

      final File saved = File(
          '${inbox.path}${Platform.pathSeparator}${incoming.savedPaths['f1']!.split(Platform.pathSeparator).last}');
      expect(await saved.length(), totalSize);
      expect(await saved.readAsBytes(), await payload.readAsBytes(),
          reason: '续传拼出来的文件必须和源文件逐字节一致');
      expect(saved.path, isNot(contains(ResumeStore.folderName)));
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('文件内容变过（大小不变）就不许续：不能把两版内容拼一起', () async {
      final int port = receiver.boundPort!;
      final TransferSession first = session('s1');
      await sender(port).prepare(first, peer(port));
      await pushThenStop(port, first, halfSize);
      for (int i = 0; i < 50 && finished.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      // 同大小、不同内容、mtime 往后挪：这是"用户改完又发一次"的形态。
      final List<int> bytes = List<int>.generate(totalSize, (int i) => (i + 7) % 251);
      await payload.writeAsBytes(bytes);
      await payload.setLastModified(
          DateTime.now().add(const Duration(seconds: 2)));

      final TransferSession second = session('s2');
      await sender(port).prepare(second, peer(port));
      expect(second.resumeOffsets['f1'], isNull,
          reason: '内容换了就不能续传，否则得到的是两份内容的拼接');
      await sender(port).uploadAll(second, peer(port));
      expect(second.status, TransferStatus.completed);

      for (int i = 0; i < 60 && finished.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      final TransferSession incoming = finished.last;
      final File saved = File(
          '${inbox.path}${Platform.pathSeparator}${incoming.savedPaths['f1']!.split(Platform.pathSeparator).last}');
      expect(await saved.readAsBytes(), bytes);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('老客户端不带 offset 仍能整传，且不会捡起旧残片', () async {
      final int port = receiver.boundPort!;
      final TransferSession first = session('s1');
      await sender(port).prepare(first, peer(port));
      await pushThenStop(port, first, halfSize);
      for (int i = 0; i < 50 && finished.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      // 模拟一个不认识 resumeOffsets 的老客户端：prepare 后从 0 开始整传。
      final HttpClient client = HttpClient();
      final TransferSession raw = session('s3');
      await sender(port).prepare(raw, peer(port));
      final Uri uri = Uri.parse('http://127.0.0.1:$port${WispProtocol.uploadPath}')
          .replace(queryParameters: <String, String>{
        'sessionId': raw.remoteSessionId ?? raw.id,
        'fileId': 'f1',
        'token': raw.tokens['f1'] ?? '',
      });
      final HttpClientRequest request = await client.postUrl(uri);
      request.headers.contentType = ContentType.binary;
      request.contentLength = totalSize;
      request.add(await payload.readAsBytes());
      final HttpClientResponse response = await request.close();
      expect(response.statusCode, 200);
      await response.drain<void>();
      client.close(force: true);

      for (int i = 0; i < 60 && finished.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(finished, hasLength(2));
      expect(finished.last.status, TransferStatus.completed);
      expect(finished.last.resumedBytes, 0, reason: '整传不该被算成续传');
      final File saved = File(
          '${inbox.path}${Platform.pathSeparator}${finished.last.savedPaths['f1']!.split(Platform.pathSeparator).last}');
      expect(await saved.readAsBytes(), await payload.readAsBytes());
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('对端主动取消：残片和账本一起清掉', () async {
      final int port = receiver.boundPort!;
      final TransferSession first = session('s1');
      await sender(port).prepare(first, peer(port));
      await pushThenStop(port, first, halfSize);
      for (int i = 0; i < 50 && finished.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(await receiver.resumeCacheBytes(), greaterThan(0));

      final TransferSession second = session('s2');
      await sender(port).prepare(second, peer(port));
      await sender(port).cancel(second, peer(port));
      for (int i = 0; i < 40 &&
          await receiver.resumeCacheBytes() > 0;
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(await receiver.resumeCacheBytes(), 0,
          reason: '用户已经放弃的传输不该继续占着空间');

      // 清空之后同一个文件只能重传，不能再给续传位置。
      final TransferSession third = session('s3');
      await sender(port).prepare(third, peer(port));
      expect(third.resumeOffsets['f1'], isNull);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  // 「继续传输」的端到端形态：用户手上是一条失败的记录，点一下，
  // 整批文件重新推过去——已收下的那个从断点接，没开始过的整份传。
  // 这条链路以前只有单文件用例守，批量时的位置对齐（哪个 fileId 对应
  // 哪个 offset）没人守。
  group('整批续传（继续传输）', () {
    late Directory root;
    late Directory inbox;
    late List<TransferSession> finished;
    late ReceiverService receiver;
    late List<File> sources;
    late List<List<int>> bytes;

    const List<int> sizes = <int>[1024 * 1024, 300 * 1024, 64 * 1024];

    setUp(() async {
      root = await Directory.systemTemp.createTemp('wisp-batch-resume');
      inbox = await Directory('${root.path}${Platform.pathSeparator}inbox')
          .create(recursive: true);
      sources = <File>[];
      bytes = <List<int>>[];
      for (int i = 0; i < sizes.length; i++) {
        final File f =
            File('${root.path}${Platform.pathSeparator}part$i.bin');
        final List<int> content =
            List<int>.generate(sizes[i], (int k) => (k + i * 13) % 251);
        await f.writeAsBytes(content);
        sources.add(f);
        bytes.add(content);
      }
      finished = <TransferSession>[];
      receiver = ReceiverService(
        settings: WispSettings(
          alias: 'ResumePeer',
          fingerprint: _peer,
          encryption: false,
          saveDirectory: inbox.path,
          port: 0,
        ),
        onIncoming: (IncomingRequest request) async =>
            const ReceiveDecision.accept(),
        onProgress: (TransferSession session) {},
        onFinished: (TransferSession session) => finished.add(session),
        onLog: (String message) {},
        onMessage: (IncomingMessage message) {},
      );
      await receiver.start();
    });

    tearDown(() async {
      await receiver.stop();
      await root.delete(recursive: true);
    });

    WispDevice peer(int port) => WispDevice(
          alias: 'ResumePeer',
          ip: '127.0.0.1',
          fingerprint: _peer,
          port: port,
          https: false,
        );

    SenderService sender(int port) => SenderService(
          alias: 'ResumeSender',
          fingerprint: 'b' * 64,
          deviceKind: 'desktop',
          port: port,
          secure: false,
        );

    TransferSession batch(String id) => TransferSession(
          id: id,
          peerAlias: 'ResumePeer',
          peerIp: '127.0.0.1',
          direction: TransferDirection.outgoing,
          files: <TransferFile>[
            for (int i = 0; i < sources.length; i++)
              TransferFile(
                id: 'f$i',
                name: 'part$i.bin',
                size: sizes[i],
                path: sources[i].path,
              ),
          ],
        );

    Future<void> waitFinished(int count) async {
      for (int i = 0; i < 80 && finished.length < count; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(finished, hasLength(count));
    }

    test('半截中断后整批继续：只有断掉的那个补传，其余整份送达', () async {
      final int port = receiver.boundPort!;
      const int half = 400 * 1024;

      // 第一次：只推第一个文件的前 400 KB 就撒手（对端会留下残片）。
      final TransferSession first = batch('b1');
      await sender(port).prepare(first, peer(port));
      final HttpClient client = HttpClient();
      try {
        final Uri uri =
            Uri.parse('http://127.0.0.1:$port${WispProtocol.uploadPath}')
                .replace(queryParameters: <String, String>{
          'sessionId': first.remoteSessionId ?? first.id,
          'fileId': 'f0',
          'token': first.tokens['f0'] ?? '',
        });
        final HttpClientRequest request = await client.postUrl(uri);
        request.headers.contentType = ContentType.binary;
        request.contentLength = half;
        final RandomAccessFile raf = await sources[0].open();
        request.add(await raf.read(half));
        await raf.close();
        final HttpClientResponse response = await request.close();
        await response.drain<void>();
        expect(response.statusCode, 400, reason: '没写完的请求不能被当成成功');
      } finally {
        client.close(force: true);
      }
      await waitFinished(1);
      expect(finished.first.status, TransferStatus.failed);

      // 第二次：就是「继续传输」——整批重推一遍。
      final TransferSession second = batch('b2');
      await sender(port).prepare(second, peer(port));
      expect(second.resumeOffsets['f0'], inInclusiveRange(half, half + 1),
          reason: '断掉的那个文件必须能从断点接上');
      expect(second.resumeOffsets['f1'], isNull, reason: '没开始过的文件整份传');
      expect(second.resumeOffsets['f2'], isNull);
      expect(second.resumableBytes, inInclusiveRange(half, half + 1),
          reason: '界面在推之前就要能说清"对方留着多少"');

      await sender(port).uploadAll(second, peer(port));
      expect(second.status, TransferStatus.completed);
      expect(second.resumedBytes, second.resumableBytes);

      await waitFinished(2);
      final TransferSession incoming = finished.last;
      expect(incoming.status, TransferStatus.completed);
      expect(incoming.resumedBytes, second.resumableBytes);

      for (int i = 0; i < sizes.length; i++) {
        final File saved = File(
            '${inbox.path}${Platform.pathSeparator}${incoming.savedPaths['f$i']!.split(Platform.pathSeparator).last}');
        expect(await saved.length(), sizes[i], reason: '第 $i 个文件长度要一致');
        expect(await saved.readAsBytes(), bytes[i],
            reason: '续传拼出来的第 $i 个文件必须逐字节一致');
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
