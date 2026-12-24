import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../core/constants.dart';
import '../core/username_scope.dart';
import '../core/file_names.dart';
import '../core/utils/format.dart';
import '../models/device.dart';
import '../models/message.dart';
import '../models/transfer.dart';
import 'android_platform.dart';
import 'disk_space.dart';
import 'discovery_service.dart';
import 'inbound_identity.dart';
import 'resume_store.dart';
import 'settings_service.dart';
import 'trust_store.dart';
import 'tls_service.dart';

/// 对方发来的传输请求，等待用户点"接收"。
///
/// [text] 非空表示这是一条文字消息（官方协议的 text/plain + preview），
/// 同样要过用户确认，只是确认弹层展示的是正文而不是文件清单。
class IncomingRequest {
  IncomingRequest({
    required this.sender,
    required this.files,
    this.text,
    // 默认按"明文"算：没有核对就是不核对，不留给"忘了传就当已核对"的口子。
    this.identity = const InboundIdentity.unchecked(IdentityBasis.plainHttp),
    this.trust = const TrustCheck(TrustVerdict.unknown),
  });

  final WispDevice sender;
  final List<TransferFile> files;
  final String? text;

  /// 回连核对证书的结论（2.10.0）。默认「没核对」，不给"忘了填就当通过"。
  final InboundIdentity identity;

  /// 入站 TOFU 的结论：同一位置是不是第一次见、有没有换过证书。
  final TrustCheck trust;

  /// 这台设备以前固定过、这次换了证书 —— 弹层要停下来问一句。
  bool get identityChanged => trust.verdict == TrustVerdict.changed;
  final Completer<ReceiveDecision> _completer = Completer<ReceiveDecision>();

  bool get isMessage => text != null;

  Future<ReceiveDecision> get decision => _completer.future;
  bool get isResolved => _completer.isCompleted;

  void resolve(ReceiveDecision decision) {
    if (!_completer.isCompleted) _completer.complete(decision);
  }
}

class ReceiveDecision {
  const ReceiveDecision.accept({this.fileIds, this.pin})
      : rejected = false,
        pinRequired = false;

  const ReceiveDecision.reject()
      : rejected = true,
        pinRequired = false,
        fileIds = null,
        pin = null;

  const ReceiveDecision.pinRequired()
      : rejected = false,
        pinRequired = true,
        fileIds = null,
        pin = null;

  final bool rejected;
  final bool pinRequired;
  final Set<String>? fileIds;
  final String? pin;
}

/// 接收端 HTTP 服务：实现协议 v2.2 的 register / prepare-upload / upload / cancel。
///
/// 有证书就走 HTTPS（对应设置里的"加密传输"），没有证书退回 HTTP，
/// 但依然只在局域网内可达，不做任何中继。
class ReceiverService {
  ReceiverService({
    required this.settings,
    required this.onIncoming,
    required this.onProgress,
    required this.onFinished,
    this.onStarted,
    required this.onLog,
    required this.onMessage,
    this.onRegistered,
    this.isKnownPeer,
    this.onTrustCheck,
    this.identityProbe,
    this.neverStartedAfter = const Duration(seconds: 30),
    ResumeStore? resume,
  }) : resume = resume ?? ResumeStore();

  final WispSettings settings;

  /// 断点续传账本。挂在接收端上而不是全局单例：账本的根目录跟着
  /// 「保存位置」走，孤儿实例留着旧盘的账没有意义。
  final ResumeStore resume;

  /// 会话建立后多久还没收到第一个字节，就认定对方已经走了。
  ///
  /// 这个判定必须有：对方点了发送、等了一会没人接收就撤了（或手机被系统杀掉、
  /// 换了网络），我们把 200 写回去时**不会报错**——数据进了内核缓冲，RST 之后
  /// 也只是丢掉。所以"写回应答失败"这条路抓不到这种情况，只能靠时间。
  /// 局域网里正常的传输在 1 秒内就会开始，30 秒已经足够宽松。
  final Duration neverStartedAfter;
  final Future<ReceiveDecision> Function(IncomingRequest request) onIncoming;

  /// 一次接收会话刚建立（还没收到第一个字节）。界面靠它提前挂上进度，
  /// 否则小文件"还没看见进度就传完了"，大文件则是前几秒界面毫无反应。
  final void Function(TransferSession session)? onStarted;
  final void Function(TransferSession session) onProgress;
  final void Function(TransferSession session) onFinished;
  final void Function(String message) onLog;

  /// 收到一条文字/剪贴板消息（官方 LocalSend 的 prepare-upload + preview）。
  ///
  /// 不写盘、不产生 [TransferSession]，但"要不要接"和文件一样要过接收策略：
  /// 陌生人第一条消息会走 [onIncoming] 询问，用户点接收后才落到会话里。
  final void Function(IncomingMessage message) onMessage;

  /// 判断"这台设备之前已经和本机建立过会话"。
  ///
  /// 文字消息用得着：已经聊过的对端说明用户此前接受过它，再逐条弹窗会让
  /// 聊天没法用；陌生对端则必须先问一次。文件接收不看这个回调，仍按策略走。
  final bool Function(WispDevice sender)? isKnownPeer;

  /// 入站 TOFU：同一个「别名 + IP」以前是哪张证书。
  ///
  /// 与发送侧共用同一张固定表（[PeerTrust] 的键口径），只是方向反过来——
  /// 以前只有"我要发给谁"会停下来问，"别人发给我"是闭着眼收的。
  final TrustCheck Function(WispDevice sender, String declared)? onTrustCheck;

  /// 回连核对发送方证书的执行者。测试注入用；生产走默认实现。
  final InboundIdentityProbe? identityProbe;

  final IdentityCache _identityCache = IdentityCache();

  /// 对方主动来握手（单播 HTTP register）时回调。
  ///
  /// 这一步是双向发现的关键一环：官方 LocalSend 收到我们的组播广播后，
  /// **只会**用单播 HTTP 回应，不会在组播里再发一遍。
  /// 之前这里只打了条日志就丢掉，结果就是"谁也发现不了"。
  final void Function(WispDevice device)? onRegistered;

  HttpServer? _server;
  final Map<String, _ReceiveSession> _sessions = <String, _ReceiveSession>{};
  final Map<String, String> _tokenIndex = <String, String>{};

  bool get isRunning => _server != null;
  bool get isSecure => _secure;

  /// 实际监听端口。`settings.port` 为 0（让系统挑空闲口）时，
  /// 绑定完成后从这里读真实值。
  int? get boundPort => _server?.port;

  bool _secure = false;

  /// 僵死会话清理器（见 [_sweepStaleSessions]）。
  Timer? _sweeper;

  Future<void> start() async {
    if (_server != null) return;
    final SecurityContext? context = settings.encryption ? await WispTls.context() : null;
    try {
      if (context != null) {
        _server = await HttpServer.bindSecure(InternetAddress.anyIPv4, settings.port, context);
        _secure = true;
      } else {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, settings.port);
        _secure = false;
      }
      _server!.idleTimeout = const Duration(seconds: 30);
      unawaited(_listen());
      // 会话不会自己消失：只是 prepare 过、对端断网/被杀/切了 WiFi 的那种，
      // 既不上传也不取消，会一直挂在 _sessions 里（还有它的 token）。
      // 每分钟扫一次，连续三次没有任何进展就判死，避免"越用越怪"。
      _sweeper ??= Timer.periodic(
        const Duration(seconds: 60),
        (Timer _) => _sweepStaleSessions(),
      );
      // 续传账本跟着接收目录走：启动时挂上并清一次过期残片。
      unawaited(_primeResume());
    } on SocketException catch (e) {
      onLog('接收服务启动失败：${e.osError?.message ?? e.message}');
    }
  }

  /// 把账本挂到当前接收目录，并清掉超过 7 天的半截文件。
  ///
  /// 清理只针对"用户已经不管了"的残留；正在续的条目更新时间是新的，
  /// 不会被这一趟删掉。
  Future<void> _primeResume() async {
    try {
      final Directory dir = await _resolveDirectory();
      await resume.attach(dir);
      final int removed = await resume.gc();
      if (removed > 0) {
        onLog('清掉了 $removed 份过期的续传半截文件');
      }
    } catch (e) {
      onLog('续传账本初始化失败（不影响正常收发）：$e');
    }
  }

  /// 设置页要显示的续传缓存占用。
  Future<int> resumeCacheBytes() async {
    try {
      await resume.attach(await _resolveDirectory());
    } catch (_) {
      // noqa: SWALLOW 目录不可用就按 0 报，界面不该因为这个转圈。
    }
    return resume.bytes;
  }

  /// 设置页「清理续传缓存」：删掉所有半截文件。
  Future<void> clearResumeCache() async {
    try {
      await resume.attach(await _resolveDirectory());
    } catch (_) {
      return;
    }
    await resume.clear();
  }

  /// 停止接收。改端口、退出应用时用；会话一并作废，
  /// 未完成的传输 token 随之失效——对端会拿到 403，符合预期。
  Future<void> stop() async {
    final HttpServer? server = _server;
    _server = null;
    _secure = false;
    _sweeper?.cancel();
    _sweeper = null;
    _sessions.clear();
    _tokenIndex.clear();
    await server?.close(force: true);
  }

  /// 给测试用：正常路径上由 1 分钟一次的定时器驱动，测试里直接连打三次。
  void debugSweepStaleSessions() => _sweepStaleSessions();

  /// 清掉"准备了但再也没动静"的会话。
  ///
  /// 判死条件分两类：
  /// 1. 确认接收后 [neverStartedAfter] 内一个字节都没来——对方在拿到 200 之后
  ///    就走了，界面会停一条永动的"接收中"；
  /// 2. 连续 3 次扫描（约 3 分钟）doneBytes 都没变，且当前没有正在进行的上传
  ///    （有上传的会话交给它自己的错误路径收尾，这里硬删会和 raf 写入抢文件）。
  void _sweepStaleSessions() {
    const int staleSweeps = 3;
    final int total = _sessions.length;
    final Map<String, String> dead = <String, String>{};
    final DateTime now = DateTime.now();
    for (final MapEntry<String, _ReceiveSession> entry in _sessions.entries) {
      final _ReceiveSession session = entry.value;
      if (session.inFlight > 0) continue;
      if (session.session.status.isFinished) {
        dead[entry.key] = session.session.error ?? '传输已结束';
        continue;
      }
      if (!session.touched &&
          now.difference(session.createdAt) >= neverStartedAfter) {
        dead[entry.key] = '对方确认后一直没有开始传输（可能中途退出、锁屏被回收或'
            '换了网络）。让对方重新发一次';
        continue;
      }
      if (session.session.doneBytes != session.lastSeenBytes) {
        session.lastSeenBytes = session.session.doneBytes;
        session.idleSweeps = 0;
        continue;
      }
      session.idleSweeps++;
      if (session.idleSweeps >= staleSweeps) {
        dead[entry.key] = '对方在 $staleSweeps 分钟里没有任何进展'
            '（可能断网、切了 WiFi，或者应用被系统杀掉了）';
      }
    }
    for (final MapEntry<String, String> gone in dead.entries) {
      final String id = gone.key;
      final _ReceiveSession? session = _sessions[id];
      if (session == null) continue;
      session.session.status = TransferStatus.failed;
      session.session.error = gone.value;
      if (session.markFinished()) onFinished(session.session);
      _dropSession(id);
    }
    if (dead.isNotEmpty) {
      onLog('清理了 ${dead.length} 个僵死会话（清理前共 $total 个）');
    }
  }

  /// 证书来自 assets/certs（见 [WispTls]）；缺失时退回 HTTP。
  Future<void> _listen() async {
    final HttpServer? server = _server;
    if (server == null) return;
    await for (final HttpRequest request in server) {
      unawaited(_handle(request));
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final String path = request.uri.path;
    try {
      switch (path) {
        case WispProtocol.registerPath:
          await _handleRegister(request);
          return;
        case WispProtocol.infoPath:
          await _json(request, 200, _selfInfo());
          return;
        case WispProtocol.prepareUploadPath:
          await _handlePrepare(request);
          return;
        case WispProtocol.uploadPath:
          await _handleUpload(request);
          return;
        case WispProtocol.cancelPath:
          await _handleCancel(request);
          return;
        default:
          await _json(request, 404, <String, dynamic>{'message': 'not found'});
      }
    } catch (e) {
      onLog('请求处理失败（$path）：$e');
      await _json(request, 500, <String, dynamic>{'message': 'internal error'});
    }
  }

  Map<String, dynamic> _selfInfo() => <String, dynamic>{
        'alias': settings.alias,
        'version': WispProtocol.version,
        'deviceModel': DiscoveryService.platformLabel(),
        'deviceType': settings.deviceKind.name,
        'fingerprint': settings.fingerprint,
        'port': settings.port,
        'protocol': _secure ? 'https' : 'http',
        'download': false,
        if (settings.hasUsername) 'username': settings.username.trim(),
      };

  Future<void> _handleRegister(HttpRequest request) async {
    final String body = await utf8.decoder.bind(request).join();
    final Map<String, dynamic>? payload = _decode(body);
    final String remoteIp = request.connectionInfo?.remoteAddress.address ?? '';

    // 用户名不同就装作这里没有服务：连"我们是谁"都不回。
    // 只做界面过滤远远不够——对方扫一遍网段，凭 200 响应就知道我们在。
    final String theirs = (payload?['username'] as String?) ?? '';
    if (!sameUsernameScope(settings.username, theirs)) {
      onLog('拒绝 $remoteIp 的发现请求：用户名不一致'
          '（本机「${_scopeLabel()}」，对方「${theirs.trim().isEmpty ? '未设置' : theirs.trim()}」）');
      await _json(request, 403, <String, dynamic>{'message': 'username mismatch'});
      return;
    }

    // 对方主动来握手 —— 这就是官方 LocalSend 的发现回应方式。
    // 之前这里只打日志就丢掉了，导致双方互相看不见。
    if (payload != null) {
      // register 响应里通常不带 port，用 TCP 源端口补上（对方服务监听的那个端口）。
      final int remotePort = (payload['port'] as num?)?.toInt() ??
          request.connectionInfo?.remotePort ??
          settings.port;
      final WispDevice device =
          WispDevice.fromJson(payload, ip: remoteIp).copyWith(port: remotePort);
      onRegistered?.call(device);
    }
    await _json(request, 200, _selfInfo());
  }

  /// 日志里怎么称呼本机的用户名范围。
  String _scopeLabel() => settings.hasUsername ? settings.username.trim() : '未设置';

  Future<void> _handlePrepare(HttpRequest request) async {
    final String body = await utf8.decoder.bind(request).join();
    final Map<String, dynamic>? payload = _decode(body);
    if (payload == null) {
      await _json(request, 400, <String, dynamic>{'message': 'invalid body'});
      return;
    }

    final String remoteIp = request.connectionInfo?.remoteAddress.address ?? '';
    final Map<String, dynamic> info = (payload['info'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final Map<String, dynamic> rawFiles = (payload['files'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    if (rawFiles.isEmpty) {
      await _json(request, 204, <String, dynamic>{});
      return;
    }

    final List<TransferFile> files = rawFiles.entries
        .map((MapEntry<String, dynamic> e) =>
            TransferFile.fromProtocolJson(e.key, (e.value as Map<String, dynamic>?) ?? <String, dynamic>{}))
        .toList();

    final WispDevice sender = WispDevice.fromJson(info, ip: remoteIp);

    // 入站请求里的 `request.certificate` 只有在服务端**主动索取客户端证书**
    // 时才非空；Dart 的 HttpClient 不支持配置客户端证书，所以我们从不索取，
    // 这里实际上恒为 null。保留这段是为了将来真做 mTLS 时能直接生效。
    //
    // 2.10.0 起"验证发送方"改走另一条路（见下面 _verifySender）：回连对方的
    // info 端点，看那边端上摆的证书哈希是不是它声明的指纹。
    final bool? certOk =
        WispTls.certMatchesClaim(request.certificate, info['fingerprint'] as String?);
    if (certOk == false) {
      onLog('拒绝 $remoteIp 的请求：证书与它声明的指纹不一致');
      await _json(request, 403, <String, dynamic>{'message': 'certificate mismatch'});
      return;
    }

    // 用户名不同直接拒绝。发现阶段两边已经互相看不见了，这里再挡一道，
    // 防止有人拿着旧记录（或从组播报文里看到的地址）绕过发现直接推文件。
    if (!sameUsernameScope(settings.username, sender.username)) {
      onLog('拒绝 $remoteIp 的传输请求：用户名不一致'
          '（本机「${_scopeLabel()}」，对方「${sender.username.trim().isEmpty ? '未设置' : sender.username.trim()}」）');
      await _json(request, 403, <String, dynamic>{'message': 'username mismatch'});
      return;
    }

    // 2.10.0 入站身份：回连核对证书 + TOFU。
    //
    // 顺序有讲究：核对（可拒）在询问之前，用户看到的弹层就已经带了结论；
    // TOFU 只影响"要不要问"和"弹层怎么写"，不自己替用户做接收决定。
    final InboundIdentity identity = await _verifySender(sender);
    if (!identity.allowsTransfer) {
      onLog('拒绝 $remoteIp 的传输请求：这个地址上的证书不是它声明的指纹'
          '（声明 ${_shortFp(identity.declared)}，实际 ${_shortFp(identity.actual ?? '')}）');
      await _json(request, 403, <String, dynamic>{'message': 'identity mismatch'});
      return;
    }
    final TrustCheck trust = onTrustCheck?.call(sender, identity.declared) ??
        const TrustCheck(TrustVerdict.unknown);
    if (identity.verdict == IdentityVerdict.verified) {
      onLog('已核对 $remoteIp 的身份：证书哈希与它声明的指纹一致');
    } else if (identity.verdict == IdentityVerdict.unreachable) {
      onLog('没能核对 $remoteIp 的证书：回连没有应答（照收，但要告诉用户）');
    }
    if (trust.verdict == TrustVerdict.changed) {
      onLog('$remoteIp（${sender.alias}）换了证书：上次 '
          '${_shortFp(trust.pinned?.fingerprint ?? '')}，这次 '
          '${_shortFp(identity.declared)}');
    }

    // 官方 LocalSend 的文字/剪贴板消息：prepare-upload 里恰好一个 text/plain
    // 文件、正文内联在 preview。
    //
    // 它和文件一样要过接收策略——早期版本把这段放在 PIN/询问之前直接落到会话，
    // 结果是同网段同用户名的任何设备都能不经同意往你列表里塞消息并弹通知，
    // 而设置页"接收前需要输入 PIN"只对文件成立。
    // 两条差异保留：
    // * 不校验 PIN：PIN 的语义是"往磁盘写文件"，消息不写盘；
    // * 已经聊过的对端不再逐条询问（[isKnownPeer]）：那条会话本身就是用户
    //   之前点过"接收"的结果，每句都弹层会没法聊天。
    final bool isTextMessage = files.length == 1 &&
        files.first.mime == WispProtocol.textFileType &&
        files.first.preview != null;

    // 免确认白名单按 fingerprint（对端自报值，是"免打扰"不是身份认证）判定，
    // 且文件数/字节数必须在护栏内；超限回落询问，防被灌盘。PIN / 用户名范围 /
    // 证书校验都在上面独立执行，自动接收不会绕过它们。
    //
    // 2.10.0 多一条：**同一位置换了证书**时一律回落询问。白名单认的是指纹，
    // 换了证书的冒充者本来就进不了白名单；这里再挡一道，防的是"用户把新证书
    // 形的随机串加进了白名单"这种自找的情况。
    final int totalBytes =
        files.fold<int>(0, (int sum, TransferFile f) => sum + f.size);
    final bool autoAccept = trust.verdict != TrustVerdict.changed &&
        settings.shouldAutoAccept(
          fingerprint: sender.fingerprint,
          fileCount: files.length,
          totalBytes: totalBytes,
        );

    if (isTextMessage) {
      final String text = files.first.preview!;
      if (text.trim().isEmpty) {
        await _json(request, 400, <String, dynamic>{'message': 'empty message'});
        return;
      }
      if (text.length > WispProtocol.maxMessageChars) {
        await _json(request, 413, <String, dynamic>{'message': 'message too large'});
        return;
      }
      final bool knownPeer = isKnownPeer?.call(sender) ?? false;
      final ReceiveDecision decision = autoAccept || knownPeer
          ? const ReceiveDecision.accept()
          : await onIncoming(
              IncomingRequest(
                sender: sender,
                files: files,
                text: text,
                identity: identity,
                trust: trust,
              ),
            );
      if (decision.rejected) {
        onLog('拒绝 $remoteIp 的文字消息：用户选择不接收');
        await _json(request, 403, <String, dynamic>{'message': 'rejected'});
        return;
      }
      if (decision.pinRequired) {
        await _json(request, 401, <String, dynamic>{'message': 'pin required'});
        return;
      }
      // 官方消息报文没有时间字段，以收到时间为准。
      onMessage(IncomingMessage(
        id: files.first.id,
        text: text,
        time: DateTime.now(),
        sender: sender,
      ));
      await _json(request, 204, <String, dynamic>{});
      return;
    }

    // PIN 校验：协议里 PIN 走 query，缺失或错误都回 401。
    if (settings.pinEnabled && settings.pin.isNotEmpty) {
      final String? pin = request.uri.queryParameters['pin'];
      if (pin != settings.pin) {
        await _json(request, 401, <String, dynamic>{'message': 'pin required'});
        return;
      }
    }

    final IncomingRequest incoming = IncomingRequest(
      sender: sender,
      files: files,
      identity: identity,
      trust: trust,
    );
    final ReceiveDecision decision = autoAccept
        ? ReceiveDecision.accept(fileIds: files.map((TransferFile f) => f.id).toSet())
        : await onIncoming(incoming);

    if (decision.rejected) {
      await _json(request, 403, <String, dynamic>{'message': 'rejected'});
      return;
    }
    if (decision.pinRequired) {
      await _json(request, 401, <String, dynamic>{'message': 'pin required'});
      return;
    }

    final Set<String> accepted =
        decision.fileIds ?? files.map((TransferFile f) => f.id).toSet();
    if (accepted.isEmpty) {
      // 协议 4.1 "Finished (No file transfer needed)"：一个文件都不接就回 204，
      // 官方空 accept 正是这个语义；不要回 403 把正常空清单误判成"拒绝"。
      await _json(request, 204, <String, dynamic>{});
      return;
    }

    final String sessionId = _newId();
    final List<TransferFile> acceptedFiles =
        files.where((TransferFile f) => accepted.contains(f.id)).toList();

    final Directory dir = await _resolveDirectory();
    // 账本先挂上：下面要按"已经收到多少"给每个文件算继续点。
    await resume.attach(dir);

    // 断点续传：给每个文件算一个续传身份，再问账本"收到了多少"。
    // 账本里没有、或半截文件已经不可信，就从 0 开始——宁可重传，
    // 也不能拼出一个内容对不上的文件。
    final String peerId = _peerIdentity(sender);
    final Map<String, String> resumeKeys = <String, String>{};
    final Map<String, int> resumeOffsets = <String, int>{};
    for (final TransferFile file in acceptedFiles) {
      final String key = ResumeStore.keyFor(
        peer: peerId,
        name: file.name,
        size: file.size,
        mtimeMs: file.mtimeMs,
      );
      resumeKeys[file.id] = key;
      final ResumeEntry? entry = await resume.lookup(key);
      final int offset = entry?.bytes ?? 0;
      if (offset > 0) resumeOffsets[file.id] = offset;
      // 先登记再收：进程中途被杀时账本里至少有"这个文件叫什么、多大"，
      // 光靠 .part 恢复不出文件名，那份半截就只能当垃圾清掉。
      await resume.record(
        key: key,
        name: file.name,
        size: file.size,
        bytes: offset,
        peerAlias: sender.alias,
      );
    }

    // 空间预检：用户点了接收、发送方也已经开传之前就把"装不下"说出来。
    // 以前要等写到一半才由系统报磁盘满，半截文件还要删——失败得毫无价值。
    // 读不到可用空间（FFI 不支持、路径不存在）时 free 为 null，按旧行为放行。
    // 续传的字节已经躺在盘上了，不能重复算进"还需要多少"，否则一个传了
    // 九成的 4 GB 文件会被自己的预检挡在门外。
    final int neededBytes = acceptedFiles.fold<int>(
      0,
      (int sum, TransferFile f) => sum + f.size - (resumeOffsets[f.id] ?? 0),
    );
    final int? freeBytes = await DiskSpace.freeBytes(dir.path);
    final int? shortfall = DiskSpace.shortfall(needed: neededBytes, free: freeBytes);
    if (shortfall != null && shortfall > 0) {
      onLog('拒绝 $remoteIp 的传输：接收目录空间不足，还差 ${Format.bytes(shortfall)}'
          '（${dir.path}）');
      await _json(request, 507, <String, dynamic>{
        'message': 'insufficient storage',
        'shortfall': shortfall,
        'free': freeBytes,
      });
      return;
    }

    final TransferSession session = TransferSession(
      id: sessionId,
      peerAlias: sender.alias,
      peerIp: sender.ip,
      direction: TransferDirection.incoming,
      files: acceptedFiles,
      peerKind: sender.kind,
      status: TransferStatus.active,
      peerFingerprint: sender.fingerprint,
    );

    final Map<String, String> tokens = <String, String>{};
    for (final TransferFile file in acceptedFiles) {
      final String token = _newId();
      tokens[file.id] = token;
      session.tokens[file.id] = token;
      _tokenIndex['$sessionId:${file.id}'] = token;
    }

    session.saveDir = dir.path;
    _sessions[sessionId] = _ReceiveSession(
      session: session,
      directory: dir,
      resumeKeys: resumeKeys,
    );
    onStarted?.call(session);
    onProgress(session);

    await _json(request, 200, <String, dynamic>{
      'sessionId': sessionId,
      'files': tokens,
      // 顶层新增字段：官方客户端会忽略它，Wisp 之间靠它知道"这几个文件能接着传"。
      // 不塞进 files 里是为了守住 files 的既有形状（fileId → token 字符串）。
      if (resumeOffsets.isNotEmpty) 'resumeOffsets': resumeOffsets,
    });
  }

  /// 回连核对发送方证书（2.10.0）。
  ///
  /// 走缓存是因为同一个对端紧接着还会发 upload / cancel / 文字消息，
  /// 每条都重连一次会把这 1.2 秒叠成一片；缓存键含声明的指纹，
  /// 对方一换证书就必然重新核对。
  Future<InboundIdentity> _verifySender(WispDevice sender) {
    final InboundIdentityProbe probe =
        identityProbe ?? const InboundIdentityProbe();
    return _identityCache.check(sender, probe.verify);
  }

  /// 日志里指纹只露前 8 位：整串 64 位塞进日志行会把结论挤没。
  static String _shortFp(String fp) =>
      fp.isEmpty ? '（无）' : '${fp.substring(0, fp.length < 8 ? fp.length : 8)}…';

  /// 续传身份里的"谁发的"。
  ///
  /// 有真正的证书哈希就用它（2.7.0 起每台设备独立证书，换设备一定不同）；
  /// 老版本的 32 位随机串也照用（至少能区分不同安装）；都没有才退回
  /// 别名 + IP——这种情况下换 IP 会认不出是同一台，属于已知的退化。
  String _peerIdentity(WispDevice sender) {
    final String fp = sender.fingerprint.trim().toLowerCase();
    if (fp.isNotEmpty) return fp;
    return '${sender.alias.trim().toLowerCase()}@${sender.ip.trim()}';
  }

  Future<void> _handleUpload(HttpRequest request) async {
    final String? sessionId = request.uri.queryParameters['sessionId'];
    final String? fileId = request.uri.queryParameters['fileId'];
    final String? token = request.uri.queryParameters['token'];

    if (sessionId == null || fileId == null || token == null) {
      await _json(request, 400, <String, dynamic>{'message': 'missing parameters'});
      return;
    }
    final _ReceiveSession? session = _sessions[sessionId];
    if (session == null) {
      onLog('上传被拒（403）：会话 $sessionId 不存在或已过期');
      await _json(request, 403, <String, dynamic>{'message': 'invalid session'});
      return;
    }
    if (_tokenIndex['$sessionId:$fileId'] != token) {
      onLog('上传被拒（403）：文件 $fileId 的 token 不匹配');
      await _json(request, 403, <String, dynamic>{'message': 'invalid token'});
      return;
    }

    final TransferFile? file = session.session.files
        .cast<TransferFile?>()
        .firstWhere((TransferFile? f) => f?.id == fileId, orElse: () => null);
    if (file == null) {
      await _json(request, 403, <String, dynamic>{'message': 'unknown file'});
      return;
    }

    session.inFlight++;
    session.touched = true;
    final File target = await _reserveFile(session.directory, file.name);

    // 断点续传的落地方式：内容先写进 `.wisp-resume/<key>.part`，长度和校验
    // 都对得上才改名成最终文件。要是直接写到目标文件名，"续传"就没有立足点
    // ——失败时要么在下载目录里留半截垃圾，要么删掉、下次只能从头再来。
    final String key = session.resumeKeys[fileId] ?? '';
    final File part = key.isEmpty ? target : resume.partFile(key);
    final int requested =
        int.tryParse(request.uri.queryParameters['offset'] ?? '') ?? 0;

    // 写盘用 RandomAccessFile 的异步接口，而不是 IOSink：
    // IOSink.add 实际是在主 isolate 里同步写，1MB 要几百毫秒（模拟器共享存储
    // 只有 3.1MB/s），这期间 socket 上的数据没人读，吞吐就被压到 0.4MB/s。
    // writeFrom 走 dart:io 的 IO 线程池，await 期间事件循环照常收包。
    RandomAccessFile? raf;
    final _DigestSink digestSink = _DigestSink();
    ByteConversionSink? hasher;

    // 攒批写盘：HTTP 上传的块在 TLS 下平均只有 3KB 左右，一块一写等于把
    // 100MB 拆成三万多系统调用。攒到 1MB 写一次，写次数降两个数量级。
    const int writeBatchBytes = 1 << 20;
    final BytesBuilder pending = BytesBuilder(copy: true);
    // 进度回调同样不该按块触发：一秒钟上千次 notifyListeners 会把界面和事件
    // 循环一起拖垮，这里限到 10Hz，够看又不抖。
    const Duration progressInterval = Duration(milliseconds: 100);
    Stopwatch? progressClock;
    bool committed = false;

    try {
      int offset = requested < 0 ? 0 : requested;
      int have = 0;
      try {
        if (await part.exists()) have = await part.length();
      } catch (_) {
        have = 0;
      }

      // 位置对不上时，把本机的真实位置回给对端，让它从那儿接着发。
      // 这个 409 不是失败：发送端拿到 offset 会自动重来一次，用户看不见。
      if (offset != have) {
        if (offset != 0) {
          onLog('续传位置对不上（对端说 $offset，本机有 $have），已让对端按实际位置重来');
          await _json(request, 409, <String, dynamic>{
            'message': 'resume mismatch',
            'offset': have,
          });
          return;
        }
        // offset == 0：对端要从头传（老客户端根本不带这个参数）。
        // 语义就是"重传"，旧半截不能留着，否则新旧内容会被拼在一起。
        if (have > 0) {
          try {
            await part.delete();
          } catch (_) {
            // noqa: SWALLOW 删不掉就往后写覆盖（下面用 FileMode.write 截断）。
          }
        }
        have = 0;
      }

      file.sent = have;
      if (have > 0) {
        // 续传：这次会话里省下来的字节数，界面要如实说"续传了多少"。
        session.session.resumedBytes += have;
      }

      raf = await part.open(mode: have == 0 ? FileMode.write : FileMode.append);
      hasher = sha256.startChunkedConversion(digestSink);

      // 续传时 sha256 要覆盖整份内容，而前半截的摘要早就没了（进程重启过）。
      // 只能把已有半截读一遍灌进哈希器：本地顺序读，比整份重传便宜两个数量级。
      if (have > 0 && (file.sha256 ?? '').isNotEmpty) {
        await for (final List<int> chunk in part.openRead(0, have)) {
          hasher.add(chunk);
        }
      }

      await for (final List<int> chunk in request) {
        pending.add(chunk);
        if (pending.length >= writeBatchBytes) {
          await raf.writeFrom(pending.takeBytes());
        }
        hasher.add(chunk);
        file.sent += chunk.length;
        session.session.sample();
        progressClock ??= Stopwatch()..start();
        if (progressClock.elapsed >= progressInterval) {
          progressClock.reset();
          onProgress(session.session);
        }
      }
      if (pending.isNotEmpty) await raf.writeFrom(pending.takeBytes());
      await raf.flush();
      await raf.close();
      raf = null;
      hasher.close();
      hasher = null;
      onProgress(session.session);

      final String? expected = file.sha256;
      final String? actual = digestSink.value?.toString();

      // 失败收尾必须把会话也落定：否则这条会话永远挂在"进行中"，
      // 界面停在一个不会动的进度条上，看起来就像应用卡死了。
      //
      // [keepPartial] 决定这份内容还有没有续传价值：对方断开时留着（下次
      // 接着传），内容本身不对时删掉（拼下去只会更坏）。
      Future<void> abortSession(
        String reason,
        int status,
        String message, {
        bool keepPartial = true,
        Map<String, dynamic> extra = const <String, dynamic>{},
      }) async {
        if (!keepPartial) await resume.discard(key);
        session.session.status = TransferStatus.failed;
        session.session.error = reason;
        if (session.markFinished()) onFinished(session.session);
        _dropSession(sessionId);
        await _json(request, status, <String, dynamic>{'message': message, ...extra});
      }

      // 长度先对一遍：对端半路断开时，HTTP 流会正常结束，不看长度就会把
      // 半个文件当成功留在下载目录里——老客户端（不带 sha256）尤其会中招。
      if (file.sent > file.size) {
        await abortSession(
          '对方发来的内容比声明的 ${file.size} 字节还多，这次的内容不可信，已丢弃',
          400,
          'oversize upload',
          keepPartial: false,
        );
        return;
      }
      if (file.sent < file.size) {
        // 半截内容留着，并把"收到哪儿了"回给对端：它下一次带 offset 来就能接着传。
        if (key.isNotEmpty) {
          await resume.record(
            key: key,
            name: file.name,
            size: file.size,
            bytes: file.sent,
            peerAlias: session.session.peerAlias,
          );
        }
        await abortSession(
          '对方只发出了 ${file.sent} / ${file.size} 字节就断开了'
          '（下次再发会自动接着传）',
          400,
          'incomplete upload',
          extra: <String, dynamic>{'offset': file.sent},
        );
        return;
      }
      if (expected != null && expected.isNotEmpty && actual != expected) {
        await abortSession('文件校验不通过（收到的内容与对方声明的不一致）', 422,
            'checksum mismatch', keepPartial: false);
        return;
      }

      // 内容确认无误：半截文件这一刻才变成正式文件。
      if (key.isNotEmpty) {
        await resume.commit(key, target);
      }
      committed = true;

      // 校验通过才记：这个 fileId 的真实落盘路径（safeFileName 改名 / 重名
      // 加后缀后的路径）。放在 onFinished 之前，保证生成历史记录时已填好；
      // 失败或校验不符时绝不记录。
      //
      // Android 上这里还要再走一步：把文件从 `Android/data/<包名>/...` 发布到
      // 系统「下载」目录。私有目录对文件管理器、相册、第三方 App 全部不可见，
      // 用户传完却哪儿都找不到文件——先写私有目录是为了写得可靠（分块、算
      // 哈希、验长度），发布只是为了让它"看得见"。
      String savedPath = target.path;
      if (Platform.isAndroid) {
        final String fileName = target.uri.pathSegments.isEmpty
            ? target.path.split(Platform.pathSeparator).last
            : target.uri.pathSegments.last;
        final String? published = await WispAndroid.publishFile(
          target.path,
          name: fileName,
          mime: file.mime,
        );
        if (published != null && published.isNotEmpty) {
          savedPath = published;
          // 历史记录里的"所在文件夹"也要跟着换成公共目录，否则用户点
          // 「打开所在文件夹」还是会被带到那个看不见的私有目录。
          final int cut = published.lastIndexOf(Platform.pathSeparator);
          if (cut > 0) session.session.saveDir = published.substring(0, cut);
          // 私有目录那份只保证写盘可靠，发布成功后不该再占用户空间。
          try {
            await target.delete();
          } catch (_) {
            // noqa: SWALLOW 删不掉也不影响用户：公共目录里那份才是他要的。
          }
        } else {
          onLog('没能放进系统「下载」目录，文件仍留在应用私有目录：${target.path}');
        }
      }
      session.session.savedPaths[fileId] = savedPath;

      session.session.status = session.session.progress >= 1
          ? TransferStatus.completed
          : TransferStatus.active;
      request.response.statusCode = 200;
      await request.response.close();

      if (session.session.status == TransferStatus.completed) {
        if (session.markFinished()) onFinished(session.session);
        _dropSession(sessionId);
      }
    } catch (e) {
      try {
        await raf?.close();
      } catch (_) {
        // noqa: SWALLOW 文件句柄已经坏了，忽略。
      }
      // 半截内容留在 .wisp-resume 里（不占用户看得见的下载目录），
      // 下次同一个文件再发一次就能接着传；过期的由 GC 清。
      if (!committed && key.isNotEmpty) {
        try {
          final File p = part;
          if (await p.exists()) {
            await resume.record(
              key: key,
              name: file.name,
              size: file.size,
              bytes: await p.length(),
              peerAlias: session.session.peerAlias,
            );
          }
        } catch (_) {
          // noqa: SWALLOW 记不上就算了：账本只是加速，不是正确性的前提。
        }
      }
      session.session.status = TransferStatus.failed;
      // 对端中途断掉（切网、被杀、锁屏）走的是 SocketException/HttpException，
      // 原文对用户毫无意义，界面上要写清"是对方断了"而不是"写盘失败"。
      session.session.error = (e is SocketException || e is HttpException)
          ? '对方中途断开了连接（可能切了网络、应用被切到后台或已被关闭）'
          : '保存文件失败：$e';
      if (session.markFinished()) onFinished(session.session);
      _dropSession(sessionId);
      try {
        await _json(request, 500, <String, dynamic>{'message': 'write failed'});
      } catch (_) {
        // noqa: SWALLOW 对端已经走了，响应写不回去是正常的。
      }
    } finally {
      // 上传请求结束（成功/失败/早退）都要放手，清理器才敢判死这个会话。
      session.inFlight--;
      _releaseReserved(target);
    }
  }

  // ---------------------------------------------------------------------------
  // 落盘文件名的分配（跨会话）
  // ---------------------------------------------------------------------------

  /// 每个保存目录里"已经被这次进程占住"的文件名。
  ///
  /// 光看 `File.exists()` 不够：两台设备同时发 IMG_0001.jpg 时，两侧都还没
  /// 落地、都查到不存在，于是拿到同一个名字，互相覆盖——最后至少一方校验
  /// 不过，目录里还留着半截文件。这里把"查重 + 占位"串行化。
  final Map<String, Set<String>> _reserved = <String, Set<String>>{};
  Future<void> _reserveLock = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() body) {
    final Future<T> result = _reserveLock.then((_) => body());
    // 锁链本身不能因为某次分配失败而断掉。
    _reserveLock = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  /// 同名文件不覆盖，追加 (1)(2) 后缀。
  ///
  /// [name] 来自对端报文，**不可信**：先过 [safeFileName] 收成纯文件名，
  /// 再由 [_child] 兜底断言落点仍在会话目录内。
  Future<File> _reserveFile(Directory dir, String name) {
    return _serialized(() async {
      final String root = dir.absolute.path;
      final Set<String> used =
          _reserved.putIfAbsent(root, () => <String>{});
      final String safe = safeFileName(name);
      String candidate = safe;
      int index = 1;
      File target = _child(dir, candidate);
      while (used.contains(candidate) || await target.exists()) {
        final int dot = safe.lastIndexOf('.');
        candidate = dot <= 0
            ? '$safe ($index)'
            : '${safe.substring(0, dot)} ($index)${safe.substring(dot)}';
        index++;
        target = _child(dir, candidate);
      }
      used.add(candidate);
      return target;
    });
  }

  /// 这次上传结束了：名字要么已经落成文件（exists 会挡住同名），要么被删掉。
  /// 不释放的话这张表会随进程寿命一路变长。
  void _releaseReserved(File target) {
    final String root = target.parent.absolute.path;
    final Set<String>? used = _reserved[root];
    if (used == null) return;
    used.remove(target.uri.pathSegments.last);
    if (used.isEmpty) _reserved.remove(root);
  }

  /// 把文件名拼进会话目录，并断言没有逃出去。
  File _child(Directory dir, String name) {
    final String root = dir.absolute.path;
    final File file = File('$root${Platform.pathSeparator}$name');
    if (!file.absolute.path.startsWith('$root${Platform.pathSeparator}')) {
      throw StateError('拒绝写入会话目录之外的路径：$name');
    }
    return file;
  }

  Future<void> _handleCancel(HttpRequest request) async {
    final String? sessionId = request.uri.queryParameters['sessionId'];
    if (sessionId != null) {
      final _ReceiveSession? session = _sessions[sessionId];
      if (session != null) {
        // 用户主动取消就等于放弃这次传输：半截内容没有续传价值了，
        // 连账本一起清掉，别让「续传缓存」里留着用户已经不要的东西。
        for (final String key in session.resumeKeys.values) {
          await resume.discard(key);
        }
        _dropSession(sessionId);
        session.session.status = TransferStatus.canceled;
        if (session.markFinished()) onFinished(session.session);
      }
    }
    request.response.statusCode = 200;
    await request.response.close();
  }

  /// 读请求体，超过 [limit] 字节就放弃（返回 null）。
  ///
  /// 不能直接 `utf8.decoder.bind(request).join()`：对端可以用 chunked 编码
  /// 声明一个假的 Content-Length，或者干脆不声明，join 会一直读到内存爆掉。
  ///
  /// 私有文字消息端点退役后这里暂时没有调用点，但保留给将来任何"带 body
  /// 上限"的端点复用，别删。
  // ignore: unused_element
  Future<String?> _readCapped(HttpRequest request, int limit) async {
    // contentLength 未知时是 -1，比较自然不成立，落到下面的流式计数。
    if (request.contentLength > limit) return null;
    final BytesBuilder builder = BytesBuilder(copy: false);
    await for (final List<int> chunk in request) {
      builder.add(chunk);
      if (builder.length > limit) return null;
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  /// 实际落盘目录（设置里的自定义目录 → 系统下载目录 → 文档 → 临时）。
  /// 接收弹层的空间预检要用同一条解析链，否则提示的是"另一个盘"的剩余空间。
  Future<String> receiveDirectoryPath() async => (await _resolveDirectory()).path;

  Future<Directory> _resolveDirectory() async {
    final String? configured = settings.saveDirectory;
    if (configured != null && configured.isNotEmpty) {
      final Directory dir = Directory(configured);
      if (await dir.exists()) return dir;
    }
    // path_provider 在个别平台上会抛"不支持"而不是返回 null，
    // 兜底逐级降级：下载目录 → 文档目录 → 系统临时目录，总之要有个能落盘的地方。
    try {
      final Directory? downloads = await getDownloadsDirectory();
      if (downloads != null) {
        final Directory wisp = Directory('${downloads.path}${Platform.pathSeparator}Wisp');
        if (!await wisp.exists()) await wisp.create(recursive: true);
        return wisp;
      }
      final Directory docs = await getApplicationDocumentsDirectory();
      return docs;
    } catch (_) {
      final Directory temp =
          Directory('${Directory.systemTemp.path}${Platform.pathSeparator}Wisp');
      if (!await temp.exists()) await temp.create(recursive: true);
      return temp;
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

  Future<void> _json(HttpRequest request, int status, Map<String, dynamic> body) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    if (body.isNotEmpty) request.response.write(jsonEncode(body));
    await request.response.close();
  }

  String _newId() {
    final int now = DateTime.now().microsecondsSinceEpoch;
    return now.toRadixString(16) + (now % 977).toRadixString(16);
  }

  /// 丢掉一个接收会话，同时把它的文件 token 一起清掉。
  ///
  /// token 索引是跟着会话走的：只删会话不删 token，这张表会随着每次传输
  /// 单调变大，长期挂着不关的客户端会慢慢吃掉内存。
  void _dropSession(String sessionId) {
    _sessions.remove(sessionId);
    final String prefix = '$sessionId:';
    _tokenIndex.removeWhere((String key, String _) => key.startsWith(prefix));
  }

  Future<void> dispose() async {
    _sweeper?.cancel();
    _sweeper = null;
    for (final _ReceiveSession session in _sessions.values) {
      session.session.cancel();
    }
    _sessions.clear();
    _tokenIndex.clear();
    await _server?.close(force: true);
    _server = null;
  }
}

class _ReceiveSession {
  _ReceiveSession({
    required this.session,
    required this.directory,
    Map<String, String> resumeKeys = const <String, String>{},
  }) : resumeKeys = Map<String, String>.from(resumeKeys);

  final TransferSession session;
  final Directory directory;

  /// 每个文件的续传身份（fileId → key）。上传按 offset 续写和落盘改名都要它。
  final Map<String, String> resumeKeys;
  bool _finished = false;

  /// 正在进行的上传数：>0 时清理器不许碰这个会话。
  int inFlight = 0;

  /// 清理器上次看到的字节数，用来判断"还有没有进展"。
  int lastSeenBytes = 0;
  int idleSweeps = 0;

  /// 会话建立时刻：确认接收后迟迟不来第一个字节，就靠它判"对方已经走了"。
  final DateTime createdAt = DateTime.now();

  /// 是否真的收到过上传请求。没有它就只能用"3 分钟没进展"兜底，
  /// 而那种情况用户会先看到一条永动的"接收中"。
  bool touched = false;

  /// 完成回调只允许发一次，返回这次是否轮到它。
  ///
  /// 发送端是两个 worker 并发上传的，多个文件几乎同时结束时都会看到
  /// `progress >= 1`，各自回调一次——接收端历史里就会出现两条一模一样的
  /// 记录。这里用一次性闸门收口。
  bool markFinished() {
    if (_finished) return false;
    _finished = true;
    return true;
  }
}

/// 收集 sha256 摘要的小 sink。
class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
