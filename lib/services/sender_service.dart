import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/constants.dart';
import '../models/device.dart';
import '../models/transfer.dart';
import 'tls_service.dart';

class SendFailure implements Exception {
  SendFailure(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get pinRequired => statusCode == 401;
  bool get rejected => statusCode == 403;
  bool get busy => statusCode == 409;

  @override
  String toString() => message;
}

/// 发送端：握手 → prepare-upload → 逐文件 upload。
class SenderService {
  SenderService({
    required this.alias,
    required this.fingerprint,
    required this.deviceKind,
    required this.port,
    required this.secure,
  });

  final String alias;
  final String fingerprint;
  final String deviceKind;

  /// 本机实际监听端口与协议。必须如实上报：对端拿这两个字段决定
  /// 回连地址（/register 应答、进度回报），写死 53317/https 会让
  /// 改了端口的实例或没证书的实例在对端眼里"连不上"。
  final int port;
  final bool secure;

  /// 等对方点「接收」的上限。够人从口袋里掏出手机，但不会无限挂着。
  static const Duration defaultDecisionTimeout = Duration(seconds: 180);

  /// 单个文件连续中断几次就放弃。
  ///
  /// 断点续传让"重试"变便宜了，但不能变成无限重试：对方真的关机了、
  /// 网络真的断了的时候，用户需要看到的是一条明确的失败，而不是一个
  /// 永远爬不完的进度条。3 次足够覆盖"切网重连""锁屏几秒"这类抖动。
  static const int maxResumeRetries = 3;

  /// 连对端用的 HttpClient。
  ///
  /// 局域网里是自签证书，靠**指纹**认人：证书的 SHA-256 必须等于对端在
  /// 报文里声明的 `fingerprint`。以前这里无条件返回 true，等于任何证书都收
  /// ——同网段换一张证书就能中间人劫持。
  ///
  /// [peer] 没带指纹（老版本客户端 / 明文 HTTP）时只能放行，这是协议兼容的
  /// 代价；但只要对端报了指纹，就一定比对。
  HttpClient _client({
    Duration timeout = const Duration(seconds: 12),
    WispDevice? peer,
  }) =>
      HttpClient()
        ..connectionTimeout = timeout
        ..idleTimeout = const Duration(seconds: 15)
        ..badCertificateCallback = (X509Certificate cert, String host, int port) {
          final bool? matches = WispTls.certMatchesClaim(cert, peer?.fingerprint);
          return matches ?? true;
        };

  /// TLS 层的失败有好几种完全不同的原因，不能一律报"有人劫持"。
  ///
  /// 用户看到的提示必须和真实原因对得上，否则下次真出问题时没人信：
  /// * 握手阶段 + 证书问题：才是"证书和指纹对不上"，值得提醒可能被冒充；
  /// * 握手阶段但只报了普通失败：多半是对端刚重启、密钥还没就绪；
  /// * 非握手阶段：连接被中途掐断（对方退到后台、被杀、切网），不是攻击。
  SendFailure _tlsFailure(TlsException error, WispDevice? peer) {
    final String raw =
        '${error.message} ${error.osError?.message ?? ''}'.toLowerCase();
    final bool handshake = raw.contains('handshake');
    final String? claim = peer?.fingerprint;
    if (!handshake) {
      return SendFailure('连接在传输中途被对端断开了（对方可能把应用切到了后台、'
          '被系统杀掉或换了网络）。对方那边不会留下半个文件，直接重试即可。');
    }
    if (raw.contains('certificate') || raw.contains('verify') || raw.contains('unknown ca')) {
      if (claim != null && claim.isNotEmpty) {
        return SendFailure('对方证书和它广播的指纹对不上，已中止这次连接。'
            '如果是对方重装过应用（证书重签），让对方再发一次；否则同网段可能有设备在冒充。');
      }
      return SendFailure('对方用的是自签证书，本机没能验证通过。'
          '让对方确认"加密传输"是开着的，再试一次。');
    }
    return SendFailure('和对方建立加密连接失败（对端可能刚重启、密钥还没就绪）。等两秒重试即可。');
  }

  /// 把 dart:io 的原始异常翻成用户能照做的一句话。
  ///
  /// 这一类失败以前直接把 `SocketException: Connection refused (OS Error:
  /// Connection refused, errno = 10061), address = 192.168.x.x, port = 53317`
  /// 甩到界面上，用户既看不懂也判断不了该关掉防火墙还是让对方重开应用。
  /// 状态码那一侧（[SendFailure]）已经有细分文案，这里补齐"连不上"这一侧。
  static String describeFailure(Object error) {
    if (error is SendFailure) return error.message;
    if (error is SocketException) {
      final int? code = error.osError?.errorCode;
      // 同一件事在三套平台上码不一样：Linux 111/110/113、WSA 10061/10060/10051、
      // Win32 1225/1231/1232。只认一套的话，另一套会掉进兜底文案里。
      final String raw =
          '${error.osError?.message ?? ''} ${error.message}'.toLowerCase();
      final bool refused = code == 111 ||
          code == 10061 ||
          code == 1225 ||
          raw.contains('refus') ||
          raw.contains('拒绝');
      final bool timedOut = code == 110 ||
          code == 10060 ||
          raw.contains('timed out') ||
          raw.contains('超时');
      final bool unreachable = code == 101 ||
          code == 113 ||
          code == 10051 ||
          code == 1231 ||
          code == 1232 ||
          raw.contains('unreachable') ||
          raw.contains('不可达') ||
          raw.contains('无法访问');
      if (refused) {
        return '对方没有在接收（应用可能已经退出、正在重启，或改了端口）。'
            '让对方重新打开 Wisp 再试一次';
      }
      if (timedOut) {
        return '连接对方超时。要么对方不在线，要么这个 Wi-Fi 禁止设备之间互访'
            '（公司、酒店的访客网络常见），换成手机热点再试';
      }
      if (unreachable) {
        return '这台机器到对方没有可用路由（多半是 Wi-Fi 客户端隔离或不在同一网段）';
      }
      return '网络层连不上对方：${error.osError?.message ?? error.message}';
    }
    if (error is TimeoutException) {
      return '等对方回应超时。对方可能正忙、刚切到后台，或网络质量太差，重试一次';
    }
    if (error is HttpException) {
      return '连接建立后中途断开了（对方可能退出或被系统回收），重试一次即可';
    }
    return '发送失败：$error';
  }

  Map<String, dynamic> get _selfInfo => <String, dynamic>{
        'alias': alias,
        'version': WispProtocol.version,
        'deviceModel': DiscoveryServiceLabel.platform,
        'deviceType': deviceKind,
        'fingerprint': fingerprint,
        'port': port,
        'protocol': secure ? 'https' : 'http',
        'download': false,
      };

  /// 第一步：只发元数据，换回 sessionId 与每个文件的 token。
  ///
  /// [decisionTimeout] 是等对方点「接收」的上限，默认 3 分钟：对方弹窗没人点、
  /// 手机锁屏、应用被系统压到后台，都可能让这个请求一直挂着。挂着的后果是
  /// 发送方永远停在"等待对方接收"，用户既不知道发生了什么也没法判断该不该重试
  /// ——比直接报错更糟。测试里会传一个很短的值。
  Future<void> prepare(
    TransferSession session,
    WispDevice device, {
    String? pin,
    Duration decisionTimeout = defaultDecisionTimeout,
  }) async {
    final HttpClient client = _client(peer: device);
    try {
      final Map<String, String> query = <String, String>{
        if (pin != null && pin.isNotEmpty) 'pin': pin,
      };
      final Uri uri = Uri.parse('${device.baseUrl}${WispProtocol.prepareUploadPath}')
          .replace(queryParameters: query.isEmpty ? null : query);
      final HttpClientRequest request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(<String, dynamic>{
        'info': _selfInfo,
        'files': <String, dynamic>{
          for (final TransferFile file in session.files) file.id: file.toProtocolJson(),
        },
      }));

      final HttpClientResponse response;
      bool gaveUp = false;
      try {
        response = await request.close().timeout(decisionTimeout);
      } on TimeoutException {
        gaveUp = true;
        final String waited = decisionTimeout.inMinutes >= 1
            ? '${decisionTimeout.inMinutes} 分钟'
            : '${decisionTimeout.inSeconds} 秒';
        throw SendFailure(
          '对方 $waited内没确认接收（弹窗没人点、手机锁屏或被系统压到后台都会这样）。'
          '让对方先打开 Wisp 再来一次；如果反复如此，检查对方系统有没有把这个应用'
          '限制后台运行',
        );
      } finally {
        if (gaveUp) client.close(force: true);
      }
      final String body = await response.transform(utf8.decoder).join();

      if (response.statusCode == 204) {
        session.status = TransferStatus.completed;
        return;
      }
      if (response.statusCode != 200) {
        throw SendFailure(_messageFor(response.statusCode, body),
            statusCode: response.statusCode);
      }

      final Map<String, dynamic>? payload = _decode(body);
      if (payload == null) throw SendFailure('对方返回了无法解析的数据');
      final String? sessionId = payload['sessionId'] as String?;
      final Map<String, dynamic>? tokens = payload['files'] as Map<String, dynamic>?;
      if (sessionId == null || tokens == null) throw SendFailure('对方未返回会话信息');

      session.tokens
        ..clear()
        ..addAll(tokens.map((String key, dynamic value) => MapEntry<String, String>(key, value.toString())));
      // 续传位置：新版本接收端会在顶层多给一个 resumeOffsets，老接收端没有
      // 这个字段就等于「全部从 0 开始」，行为与以前完全一致。
      session.resumeOffsets
        ..clear()
        ..addAll(<String, int>{
          for (final MapEntry<String, dynamic> e
              in ((payload['resumeOffsets'] as Map<String, dynamic>?) ?? <String, dynamic>{}).entries)
            if (e.value is num) e.key: (e.value as num).toInt(),
        });
      // 会话号以对端签发的为准，上传/取消都带上它。
      session.remoteSessionId = sessionId;
      session.status = TransferStatus.active;
    } on TlsException catch (e) {
      throw _tlsFailure(e, device);
    } finally {
      client.close(force: false);
    }
  }

  /// 第二步：按 token 逐个上传。两路并发，兼顾吞吐和进度平滑度。
  Future<void> uploadAll(
    TransferSession session,
    WispDevice device, {
    void Function()? onProgress,
    bool Function()? isCanceled,
  }) async {
    final HttpClient client = _client(timeout: const Duration(seconds: 30), peer: device);
    try {
      final List<TransferFile> queue = session.files
          .where((TransferFile f) => f.file != null && f.sent < f.size)
          .toList();

      int cursor = 0;
      Future<void> worker() async {
        while (cursor < queue.length) {
          if (isCanceled?.call() ?? false) return;
          final TransferFile file = queue[cursor++];
          await _uploadFile(client, session, device, file, onProgress: onProgress);
        }
      }

      await Future.wait(<Future<void>>[worker(), worker()]);
      if (!(isCanceled?.call() ?? false)) {
        session.status = TransferStatus.completed;
      }
    } on TlsException catch (e) {
      throw _tlsFailure(e, device);
    } finally {
      client.close(force: false);
    }
  }

  Future<void> _uploadFile(
    HttpClient client,
    TransferSession session,
    WispDevice device,
    TransferFile file, {
    void Function()? onProgress,
  }) async {
    final String token = session.tokens[file.id] ?? '';
    final Uri uri = Uri.parse('${device.baseUrl}${WispProtocol.uploadPath}');

    // 对端说「这个文件我已经收到 N 字节了」：从 N 接着推，而不是从头再来。
    // 这一条就是断点续传的全部价值所在——4 GB 传到 3.9 GB 断一次，
    // 以前要重传 4 GB，现在只补 100 MB。
    final int resumeFrom = session.resumeOffsets[file.id] ?? 0;
    int offset = resumeFrom.clamp(0, file.size);
    if (offset > 0) {
      session.resumedBytes += offset;
    }
    file.sent = offset;
    onProgress?.call();

    int stalls = 0;
    int repeats = 0;
    bool done = offset >= file.size;
    // 位置由对端说了算：每次重来都先按我们上次确认的进度试，对不上时
    // 接收端会回 409 + 它的真实位置，下一轮就踩准了。
    while (!done) {
      final int from = offset;
      try {
        final int next = await _push(
          client,
          uri,
          session,
          file,
          token: token,
          from: from,
          onProgress: onProgress,
        );
        done = next >= file.size;
        offset = next.clamp(0, file.size);
        if (!done && next == from) {
          repeats++;
          if (repeats > maxResumeRetries) {
            throw SendFailure('对方一直没能接着写这个文件（对方磁盘可能满了或被占用），'
                '这次传输已经停下，已收到的部分还在对方那里');
          }
        } else {
          repeats = 0;
        }
      } on SendFailure {
        rethrow;
      } catch (e) {
        // 传输中途断开（切网、锁屏、对端被杀）不该整份重来。
        stalls++;
        if (stalls > maxResumeRetries) {
          throw SendFailure('传输连续中断 $maxResumeRetries 次（对方可能切了网络、'
              '应用被切到后台，或者网络质量太差）。已经收到的部分留在对方那里，'
              '网络稳定后再发一次会接着传');
        }
        await Future<void>.delayed(Duration(milliseconds: 400 * stalls));
        offset = file.sent.clamp(0, file.size);
      }
    }
    file.sent = file.size;
    session.sample();
    onProgress?.call();
  }

  /// 把文件从 [from] 字节处推给对端，返回对端记账后的位置。
  ///
  /// 返回 `file.size` 表示这一份收完了（200）；返回小于 size 的值表示
  /// 对端告诉我们"我这儿其实只有这么多"（409 resume mismatch），
  /// 调用方据此校正后重来。真正的失败用 [SendFailure] 抛出去。
  Future<int> _push(
    HttpClient client,
    Uri base,
    TransferSession session,
    TransferFile file, {
    required String token,
    required int from,
    void Function()? onProgress,
  }) async {
    final Uri uri = base.replace(
      queryParameters: <String, String>{
        'sessionId': session.remoteSessionId ?? session.id,
        'fileId': file.id,
        'token': token,
        // 老接收端完全不看这个参数（不认识的 query 会被忽略），
        // 而它只会从我们这里收到 0 或不带——所以兼容性没有代价。
        if (from > 0) 'offset': '$from',
      },
    );

    final HttpClientRequest request = await client.postUrl(uri);
    request.headers.contentType = ContentType.binary;
    request.contentLength = file.size - from;
    file.sent = from;

    final File source = file.file!;
    await for (final List<int> chunk in source.openRead(from)) {
      request.add(chunk);
      file.sent += chunk.length;
      session.sample();
      onProgress?.call();
    }

    final HttpClientResponse response = await request.close();
    final String body = await response.transform(utf8.decoder).join();
    if (response.statusCode == 200) {
      file.sent = file.size;
      return file.size;
    }
    if (response.statusCode == 409) {
      final Map<String, dynamic>? payload = _decode(body);
      if (payload?['message'] == 'resume mismatch') {
        final int? actual = (payload?['offset'] as num?)?.toInt();
        if (actual != null && actual >= 0 && actual < file.size) {
          file.sent = actual;
          return actual;
        }
      }
    }
    throw SendFailure(_messageFor(response.statusCode, body),
        statusCode: response.statusCode);
  }

  /// 取消：告知对端释放会话，避免它一直等。
  Future<void> cancel(TransferSession session, WispDevice device) async {
    final HttpClient client = _client(timeout: const Duration(seconds: 5), peer: device);
    try {
      final Uri uri = Uri.parse('${device.baseUrl}${WispProtocol.cancelPath}')
          .replace(queryParameters: <String, String>{
        'sessionId': session.remoteSessionId ?? session.id,
      });
      final HttpClientRequest request = await client.postUrl(uri);
      await request.close();
    } catch (_) {
      // noqa: SWALLOW 对端可能已经断开，取消失败无需打扰用户。
    } finally {
      client.close(force: true);
    }
  }

  /// 发送一条文字/剪贴板消息（走官方 LocalSend 的 prepare-upload + preview）。
  ///
  /// 官方语义：正文内联在**恰好一个** `text/plain` 文件的 `preview` 字段里，
  /// 接收端一个文件都不接、回 204，因此不建会话、不落盘。
  ///
  /// * 204 —— 成功（新版本对端，官方语义）；
  /// * 200 —— 旧客户端把消息当普通 .txt 文件接收了。这里**不留 fallback**：
  ///   能解析出 sessionId 就 extra POST 一次 /cancel 清掉僵尸会话（失败静默），
  ///   再抛"请升级到新版本"；
  /// * 403 —— 对方拒收（用户名范围不一致）；
  /// * 413 —— 内容太长。
  ///
  /// [timeMs] 官方消息报文里没有时间字段，接收端以收到时间为准；参数保留是
  /// 为了和调用方（消息模型自带时间戳）保持签名一致，此处刻意不使用。
  Future<void> sendTextMessage(
    WispDevice device, {
    required String id,
    required String text,
    int? timeMs,
  }) async {
    final HttpClient client = _client(peer: device);
    try {
      final Uri uri = Uri.parse('${device.baseUrl}${WispProtocol.prepareUploadPath}');
      final HttpClientRequest request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(<String, dynamic>{
        'info': _selfInfo,
        'files': <String, dynamic>{
          id: <String, dynamic>{
            'id': id,
            'fileName': '$id.txt',
            'size': utf8.encode(text).length,
            'fileType': WispProtocol.textFileType,
            'preview': text,
          },
        },
      }));

      final HttpClientResponse response = await request.close();
      final String body = await response.transform(utf8.decoder).join();
      final int status = response.statusCode;

      // 204：对端认得这是文字消息，一个文件都不接、不建会话、不落盘。
      if (status == 204) return;

      // 200：旧客户端把消息当普通 .txt 文件收了，会留下一个僵尸会话。
      // 不留 fallback：先尽力 cancel 清理，再明确报错让用户升级。
      if (status == 200) {
        final Map<String, dynamic>? payload = _decode(body);
        final String? sessionId = payload?['sessionId'] as String?;
        if (sessionId != null) {
          try {
            final Uri cancelUri =
                Uri.parse('${device.baseUrl}${WispProtocol.cancelPath}')
                    .replace(queryParameters: <String, String>{
              'sessionId': sessionId,
            });
            final HttpClientRequest cancelRequest = await client.postUrl(cancelUri);
            await cancelRequest.close();
          } catch (_) {
            // noqa: SWALLOW 清理僵尸会话失败无需打扰用户，静默。
          }
        }
        throw SendFailure('对方不支持文字消息（请升级到新版本）', statusCode: 200);
      }

      // 403 / 413 用消息语境的说法：复用 _messageFor 会得到"对方拒绝了这次
      // 传输""文件校验失败"，放在一条聊天消息上完全对不上。
      if (status == 403) {
        throw SendFailure('对方没有接收这条消息（可能点的是拒绝，也可能用户名范围不一致）',
            statusCode: status);
      }
      if (status == 413) {
        throw SendFailure('内容太长，对方拒收', statusCode: status);
      }
      throw SendFailure(_messageFor(status), statusCode: status);
    } on TlsException catch (e) {
      throw _tlsFailure(e, device);
    } finally {
      client.close(force: false);
    }
  }

  /// 403 在协议里是一个"筐"：对方拒收、会话失效、token 不对、文件编号不认、
  /// 证书指纹不符全都回 403。只看状态码会把"对方重启过一次"说成"对方拒绝了
  /// 你"，用户当场就会去问对方"你为什么点拒绝"。这里按对端给的 message 细分。
  String? _forbiddenDetail(String body) {
    final Object? raw = _decode(body)?['message'];
    if (raw is! String) return null;
    switch (raw) {
      case 'invalid session':
        return '这次传输在对方那边已经失效（对方可能重启过应用，或你等太久才发）。重新发一次即可';
      case 'invalid token':
      case 'unknown file':
        return '对方的会话凭据对不上（对方可能重启过应用）。重新发一次即可';
      case 'certificate mismatch':
        return '对方的证书指纹和你保存的不一致（对方可能重装过）。确认是同一台设备再发';
      case 'username mismatch':
        return '对方的用户名范围和你的不一致，对方拒收';
      case 'rejected':
        return '对方拒绝了这次传输';
      default:
        return null;
    }
  }

  String _messageFor(int status, [String body = '']) {
    switch (status) {
      case 400:
        // 接收端长度不够时的专用码：对方已经把半截文件删了，重试是唯一动作。
        return '对方没收到完整内容（传输中途断了），半截文件已被对方丢弃，重试即可';
      case 401:
        return '需要 PIN 才能发送';
      case 403:
        return _forbiddenDetail(body) ?? '对方拒绝了这次传输';
      case 409:
        return '对方正在接收其他设备的文件';
      case 413:
        return '内容太长，对方拒收';
      case 422:
        return '文件校验没通过（对方已丢弃这次的文件）。重试一次；如果一直失败，说明源文件在发送过程中被改动过';
      case 429:
        return '请求太频繁，稍后再试';
      case 507:
        // 接收端在 prepare 阶段就发现目标盘装不下，直接把差多少告诉发送方。
        return '对方的磁盘空间不够，这次文件没有开始传（对方需要先腾空间或换保存位置）';
      case 500:
        return '对方写盘失败（可能是存储满了或没有写入权限），清理对方的下载目录后再试';
      default:
        return '传输失败（$status）';
    }
  }

  Map<String, dynamic>? _decode(String raw) {
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// 避免 sender 依赖 discovery 的平台判断实现细节。
class DiscoveryServiceLabel {
  const DiscoveryServiceLabel._();

  static String get platform {
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isWindows) return 'Windows';
    if (Platform.isLinux) return 'Linux';
    if (Platform.isAndroid) return 'Android';
    if (Platform.isIOS) return 'iOS';
    return 'Unknown';
  }
}
