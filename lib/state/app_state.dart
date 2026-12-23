import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../core/constants.dart';
import '../core/debug_walkthrough.dart';
import '../core/username_scope.dart';
import '../core/utils/format.dart';
import '../core/utils/pickers.dart';
import '../models/contact.dart';
import '../models/device.dart';
import '../models/message.dart';
import '../models/network.dart';
import '../models/transfer.dart';
import '../services/desktop_service.dart';
import '../services/contact_book.dart';
import '../services/disk_space.dart';
import '../services/discovery_service.dart';
import '../services/draft_service.dart';
import '../services/search_history_service.dart';
import '../services/drop_targets.dart';
import '../services/history_service.dart';
import '../services/launch_at_login.dart';
import '../services/message_service.dart';
import '../services/notification_router.dart';
import '../services/receiver_service.dart';
import '../services/sender_service.dart';
import '../services/settings_service.dart';
import '../services/tls_service.dart';
import '../services/trust_store.dart';
import '../core/release_notes.dart';
import '../services/update_installer.dart';
import '../services/update_service.dart';

/// 全局状态中枢。
///
/// 界面只读这里的字段、只调这里的方法；
/// 网络层通过回调把事件推回来，避免 UI 直接摸 socket。
class AppState extends ChangeNotifier {
  AppState()
      : _launchAtLogin = LaunchAtLoginState(
          // 桌面三端都实现了登录自启，启动时先显示开关；真实状态在
          // initialize() 里回查系统后再覆盖。移动端没有这个能力，直接不显示。
          supported: DesktopService.platform != DesktopPlatform.mobile,
          enabled: false,
        );

  final SettingsService _settingsService = SettingsService();
  final HistoryService _historyService = HistoryService();
  final MessageService _messageService = MessageService();
  final DraftService _draftService = DraftService();
  final SearchHistoryService _searchHistory = SearchHistoryService();
  final ContactBook _contactBook = ContactBook();

  WispSettings settings = WispSettings.defaults();
  bool ready = false;
  String? localIp;
  String? banner;

  /// 主窗口此刻是否真的能被用户看到（收进托盘、最小化、静默启动时都是 false）。
  ///
  /// 初始值给 true：还没收到原生事件时宁可继续画，也不要让界面一启动就是
  /// 静止的——真隐藏了原生层会立刻推一条 false 过来。
  bool mainWindowVisible = true;

  /// 主窗口是否处于最大化态（自绘标题栏据此切换最大化 / 还原字形）。
  bool windowMaximized = false;

  /// 本机证书的 SHA-256 指纹（形如 F0:08:…），证书缺失时为 null。
  String? certFingerprint;

  /// 证书来自哪里：本机独立生成 / 安装包内置（共享）/ 无。
  /// 设置页据此说明「这张私钥只在这台机器上」，不说空话。
  WispCertSource certSource = WispCertSource.none;

  /// 当前这条接收请求所在目录的可用字节数；null 表示读不到（不做判断）。
  int? incomingFreeBytes;

  /// 当前这条请求还差多少字节才装得下；0 表示够用，null 表示不知道。
  int? incomingShortfall;

  /// TOFU 固定表：`别名@IP → 首次见到的证书指纹`。
  ///
  /// 键与判定都在 [PeerTrust] 里，这里只持有数据，避免状态类里长出一套规则。
  final Map<String, PinnedPeer> pinnedPeers = <String, PinnedPeer>{};
  final TrustStore _trustStore = TrustStore();

  /// 证书变了的时候由界面层挂上来的确认弹层。
  ///
  /// 状态层不该直接开对话框（它没有 context），但"要不要发"的决定必须和发送
  /// 绑在一起；所以这里留一个回调，由 HomeShell 提供一个真正的弹层。
  /// 返回 true 表示用户确认"对方重装过，继续发并更新固定值"。
  Future<bool> Function(WispDevice device, PinnedPeer pinned)? onTrustConflict;

  final List<WispDevice> devices = <WispDevice>[];
  final List<TransferFile> draft = <TransferFile>[];
  final List<TransferSession> sessions = <TransferSession>[];
  final List<TransferRecord> history = <TransferRecord>[];

  /// 统一账本：文字、图片、文件都只是这里的一条 [ChatMessage]。
  /// 文字走官方 preview 通道、文件走标准 files 通道，但本地不再分两套账。
  /// [history] 仍然双写保留，供「记录」页与"再次发送"使用。
  final List<Conversation> conversations = <Conversation>[];

  /// 按 fingerprint 持久化的联系人簿：离线、换局域网都不丢身份。
  /// 无 fingerprint 的老设备不入簿，只开「未保留」会话。
  final List<Contact> contacts = <Contact>[];

  /// 当前打开的会话（[Conversation.peerKey]）。null 表示不在聊天页。
  String? activeChatKey;

  /// 每个会话里"写了一半还没发"的输入内容。
  ///
  /// 只在内存里改，落盘走 500ms 防抖——打字时每一下都写 SharedPreferences
  /// 会把磁盘打成筛子，而草稿又不需要毫秒级持久化。
  final Map<String, String> _messageDrafts = <String, String>{};
  Timer? _draftFlush;

  /// 最近搜过的词（新的在前），只给列表页搜索框聚焦时用。
  ///
  /// 和草稿一样是"临时态"，但淘汰规则不同：草稿按最近写入淘汰，
  /// 这里按"同一个词只留一条、新的挪到最前"（见 [rememberSearch]）。
  final List<String> searchHistory = <String>[];

  /// 记一次搜索。同一个词（大小写、首尾空格都不敏感）只留一条，挪到最前。
  void rememberSearch(String query) {
    final String word = query.trim();
    if (word.isEmpty) return;
    final int existing = searchHistory
        .indexWhere((String w) => w.toLowerCase() == word.toLowerCase());
    if (existing == 0) return;
    if (existing > 0) searchHistory.removeAt(existing);
    searchHistory.insert(0, word);
    if (searchHistory.length > SearchHistoryService.keepLimit) {
      searchHistory.removeRange(SearchHistoryService.keepLimit, searchHistory.length);
    }
    unawaited(_searchHistory.save(searchHistory));
    notifyListeners();
  }

  /// 删掉一条最近搜索，其余不动。
  ///
  /// 做这一条是因为只有一个「清除」时，删错一个词得把整块历史抹掉重敲——
  /// 用户真正想做的往往只是"这条别再出现了"。
  void removeSearch(String query) {
    final String word = query.trim();
    if (word.isEmpty) return;
    final int existing =
        searchHistory.indexWhere((String w) => w.toLowerCase() == word.toLowerCase());
    if (existing < 0) return;
    searchHistory.removeAt(existing);
    unawaited(_searchHistory.save(searchHistory));
    notifyListeners();
  }

  /// 清空最近搜索。
  void clearSearchHistory() {
    if (searchHistory.isEmpty) return;
    searchHistory.clear();
    unawaited(_searchHistory.save(searchHistory));
    notifyListeners();
  }

  /// 这个会话的草稿（没有就是空串）。
  String draftOf(String peerKey) => _messageDrafts[peerKey] ?? '';

  /// 记录/清除草稿。传空串等于删掉。
  ///
  /// 会通知监听方：会话列表的摘要行要立刻显示「[草稿] …」，
  /// 不能等下次别的事件顺手刷新。
  void setMessageDraft(String peerKey, String text) {
    final String before = draftOf(peerKey);
    if (text.trim().isEmpty) {
      if (before.isEmpty) return;
      _messageDrafts.remove(peerKey);
    } else {
      if (before == text) return;
      // remove + [] 让这条挪到 Map 末尾，落盘时按"最近写入"淘汰最旧的那条。
      _messageDrafts.remove(peerKey);
      _messageDrafts[peerKey] = text;
    }
    _draftFlush?.cancel();
    _draftFlush = Timer(const Duration(milliseconds: 500), () {
      unawaited(_draftService.save(_messageDrafts));
    });
    notifyListeners();
  }

  /// 所有会话的未读总数，底栏「消息」上的角标用它。
  int get unreadMessages =>
      conversations.fold(0, (int sum, Conversation c) => sum + c.unread);

  /// 每准备好一批待发内容就 +1（拖拽进来、历史里重发），外壳据此打开发送页。
  /// 只在变化时翻页，避免每次 notify 都把用户拽回这一页。
  int composeTick = 0;

  /// 「联系人」页请求打开某个会话：[openConversationKey] 是目标 peerKey，
  /// [openConversationTick] 让「会话」页能识别新请求（同一个 key 可能请求两次）。
  String? openConversationKey;
  int _openConversationTick = 0;
  int get openConversationTick => _openConversationTick;

  void requestOpenConversation(String peerKey) {
    openConversationKey = peerKey;
    _openConversationTick++;
    notifyListeners();
  }

  /// 发送页要自动选中的设备 IP：历史里"再次发送"时对端仍在线就顺手选上。
  /// SendPage 用掉后置回 null。
  String? preferredPeerIp;

  IncomingRequest? incoming;

  /// 等待用户确认的请求队列：同一网段里多台设备同时发时不丢请求。
  final List<IncomingRequest> _incomingQueue = <IncomingRequest>[];
  TransferSession? activeSession;

  DiscoveryService? _discovery;
  ReceiverService? _receiver;
  final Set<String> _finished = <String>{};
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  /// 设备最后一次被看到后多久算离线。组播 announce 是 3~5 秒一次，
  /// 给到 60 秒是留足丢包与休眠唤醒的余量。
  static const Duration _deviceTtl = Duration(seconds: 60);

  /// 定期巡检：清理离线设备 + 检测本机地址变化。
  Timer? _sweepTimer;
  String? _watchedIp;
  bool _restartingNetwork = false;

  /// 自动检查更新的兜底轮询：应用长期不重启时也能按频率到点。
  Timer? _updateTimer;

  /// 自动检查发现的新版本信息。null = 没查到新版本（或还没查/已关闭）。
  WispUpdateInfo? pendingUpdate;

  /// 防抖：同一时刻只允许一次检查在飞（启动与轮询可能撞车）。
  bool _updateCheckInFlight = false;

  // 桌面通知状态机：常驻悬浮球与贴球气泡已整体退役，现在只有通知卡一条通道。
  // _toastShown / _toastAccepted —— 询问卡是否在展、用户是否已确认接收。
  // _progressSurfaceShown —— 确认后的进度卡是否已创建。
  // _desktopSuppressed —— 用户回到了主窗口：桌面提醒退场并停止推进。
  bool _toastShown = false;
  bool _toastAccepted = false;
  bool _progressSurfaceShown = false;
  bool _desktopSuppressed = false;
  DateTime _lastProgressUpdate = DateTime.fromMillisecondsSinceEpoch(0);

  /// 可用的网卡列表，供设置页选择。
  List<NetworkInterfaceInfo> interfaces = <NetworkInterfaceInfo>[];

  bool get isScanning => _discovery?.isRunning ?? false;
  bool get receiverRunning => _receiver?.isRunning ?? false;
  bool get encrypted => _receiver?.isSecure ?? false;

  /// 组播是否可用。不可用时界面要提示改用扫描模式。
  bool get multicastAvailable => _discovery?.multicastAvailable ?? false;

  /// 最近一次收到别的设备广播的时间（诊断用：为空说明一个包都没进来）。
  DateTime? get discoveryLastPeerAt => _discovery?.lastPeerAt;

  /// 最近一次成功发出广播的时间（诊断用：为空说明组播发不出去）。
  DateTime? get discoveryLastAnnounceAt => _discovery?.lastAnnounceAt;

  /// 因为用户名不匹配而被隐藏掉的设备数量。
  int get hiddenByUsername => _filteredKeys.length;

  final Set<String> _filteredKeys = <String>{};

  int get draftBytes =>
      draft.fold(0, (int sum, TransferFile f) => sum + f.size);

  // ---------------------------------------------------------------------------
  // 生命周期
  // ---------------------------------------------------------------------------

  Future<void> init() async {
    settings = await _settingsService.load();
    // 静默启动：读完设置就立刻表态，原生层正等着这句话决定要不要显示窗口。
    // 放在最前面，是因为它决定了"用户第一眼看到什么"，别的初始化都更慢。
    await DesktopService.setStartupVisible(!settings.silentStart);
    // 2.7.0：证书改成"每台设备一张"。首次启动在这里现场生成（一次性，约一秒），
    // 之后直接复用应用支持目录里的那张；生成不了才回退安装包内置的共享证书，
    // 状态记在 certSource 里，设置页要如实说出来。
    certSource = await WispTls.ensureDeviceCertificate();
    // 对外声明的指纹必须与真实证书同源：老配置里存的是 32 位随机串，这里换成
    // 证书的 SHA-256，并立刻落盘——否则重启后又会拿旧串去覆盖。
    final String? declared = await WispTls.fingerprint();
    if (declared != null) {
      final String compact = WispTls.normalizeFingerprint(declared);
      if (settings.fingerprint != compact) {
        settings = settings.copyWith(fingerprint: compact);
        await _settingsService.save(settings);
      }
    }
    history
      ..clear()
      ..addAll(await _historyService.load());
    conversations
      ..clear()
      ..addAll(await _messageService.load());
    // 上次"装完但没来得及清记录"的更新包：版本已经追平就顺手清掉。
    unawaited(WispUpdateInstaller.pruneInstalledPendingApk());
    contacts
      ..clear()
      ..addAll(await _contactBook.load());
    // 草稿在会话之前读：列表第一帧就要能显示「[草稿] …」。
    _messageDrafts
      ..clear()
      ..addAll(await _draftService.load());
    searchHistory
      ..clear()
      ..addAll(await _searchHistory.load());
    // TOFU 固定表：随每次成功握手长出来，读不到就当空表（下次重新固定）。
    pinnedPeers
      ..clear()
      ..addAll(await _trustStore.load());
    // 2.2.9 及以前「一发现就入簿」，升级后这批从没往来过的设备不该再冒充联系人：
    // 有会话的补联系人，没会话的临时条目清掉。真实会话永不自动归档。
    final int reconciled = _reconcileContacts();
    if (ContactBook.archiveIdle(
          contacts,
          DateTime.now(),
          keepIds: conversations.map((Conversation c) => c.peerKey).toSet(),
        ) >
        0) {
      unawaited(_contactBook.save(contacts));
    } else if (reconciled > 0) {
      unawaited(_contactBook.save(contacts));
    }
    interfaces = await NetworkInterfaceInfo.list();
    localIp = await DiscoveryService.resolveLocalIp(settings.networkInterface);
    // 证书指纹：设置页要显示，两端对指纹时用。
    certFingerprint = await WispTls.fingerprint();
    // 托盘开关保存在本地设置里，启动时同步给原生层。
    await DesktopService.setMinimizeToTray(settings.minimizeToTray);
    // 原生层事件（窗口可见性、通知卡按钮、拖拽、托盘）统一从这里回来。
    DesktopService.setEventHandler(_onDesktopEvent);
    await _startNetwork();
    _watchedIp = localIp;
    _startSweep();
    // 续传缓存占用：设置页要显示，启动后补一次真实读数。
    unawaited(refreshResumeCache());
    // 服务守护的真实状态以服务管理器为准，启动时回查一次。
    _serviceStatus = await DesktopService.serviceStatus();
    // 开机启动同理，以系统登录项为准（用户可能在系统设置里改过）。
    _launchAtLogin = await LaunchAtLogin.status();
    ready = true;
    notifyListeners();
    // 版本检查放最后台跑，不挡启动。
    unawaited(_autoUpdateCheck());
    _startUpdatePolling();
  }

  Future<void> _startNetwork() async {
    await _discovery?.dispose();
    await _receiver?.dispose();

    final ReceiverService receiver = ReceiverService(
      settings: settings,
      onIncoming: (IncomingRequest request) {
        handleIncomingRequest(request);
        return request.decision;
      },
      onStarted: (TransferSession session) {
        // 接收方这一刻以前只在桌面通知卡上看得到进度，应用里一片安静；
        // 收进 sessions 之后，会话行的副标题和聊天页进度条都能直接读它。
        sessions.insert(0, session);
        notifyListeners();
      },
      onProgress: (TransferSession session) {
        _updateDesktopProgress(session);
        _throttleNotify();
      },
      onFinished: (TransferSession session) {
        _finishSession(session);
        _notifyDesktopFinished(session);
        notifyListeners();
      },
      onLog: (String message) => _log(message),
      // 对方主动握手时也要进设备列表——这是发现官方客户端的唯一途径。
      onRegistered: _upsertDevice,
      onMessage: _handleIncomingMessage,
      // 已经有过会话的对端不再逐条确认文字消息——否则聊天气泡每发一句都要
      // 对方点一次"接收"。陌生人首条消息仍然走接收弹层。
      isKnownPeer: (WispDevice sender) => conversationOf(sender.key) != null,
      // 入站 TOFU（2.10.0）：与发送侧共用一张固定表，判定规则同样走
      // [PeerTrust.check]。这里只出结论，问不问、收不收由弹层和用户决定。
      onTrustCheck: (WispDevice sender, String declared) => PeerTrust.check(
        alias: sender.alias,
        ip: sender.ip,
        claimed: declared,
        pins: pinnedPeers,
      ),
    );

    final DiscoveryService discovery = DiscoveryService(
      settings: settings,
      onDevice: _upsertDevice,
      onError: _log,
      secure: receiver.isSecure,
    );

    _receiver = receiver;
    _discovery = discovery;

    await receiver.start();
    // 接收端可能因为缺证书从 https 退回 http，announce 的 protocol 必须跟着变。
    discovery.secure = receiver.isSecure;
    await discovery.start();
    notifyListeners();
  }

  /// 定期巡检：清掉久未刷新的设备，并在本机地址变化后重建发现链路。
  void _startSweep() {
    _sweepTimer?.cancel();
    _sweepTimer = Timer.periodic(const Duration(seconds: 15), (_) => _sweep());
  }

  Future<void> _sweep() async {
    // 1) 离线设备不能一直挂在列表里——那会让人以为"发现功能坏了"。
    final DateTime now = DateTime.now();
    final List<String> expired = <String>[];
    devices.removeWhere((WispDevice d) {
      final DateTime? seen = d.lastSeen;
      if (seen == null) return false;
      final bool stale = now.difference(seen) > _deviceTtl;
      if (stale) expired.add(d.key);
      return stale;
    });
    if (expired.isNotEmpty) {
      _filteredKeys.removeAll(expired);
      notifyListeners();
    }

    // 2) 换 Wi-Fi、插拔网线、VPN 启停都会让本机地址变化。
    //    组播 socket 还绑在旧地址上就永远发现不到人，必须自动重建链路。
    if (!ready || _restartingNetwork) return;
    final String? current =
        await DiscoveryService.resolveLocalIp(settings.networkInterface);
    if (current == null || current == _watchedIp) return;
    _watchedIp = current;
    localIp = current;
    _restartingNetwork = true;
    try {
      await _startNetwork();
      notifyListeners();
    } finally {
      _restartingNetwork = false;
    }
  }

  /// 加入或更新一台设备。设置了识别用户名时，只保留同名用户的设备。
  void _upsertDevice(WispDevice device) {
    if (device.fingerprint == settings.fingerprint) return;

    // 用户名范围：同名才互相可见（空对空算同名，空对非空算不同）。
    // 发现与接收两端已经按这条规则拦过了，这里再兜一次——别处（手动连接、
    // 测试、以后新增的入口）漏进来的设备不能靠"没人拦"就显示出来。
    if (!sameUsernameScope(settings.username, device.username)) {
      _filteredKeys.add(device.key);
      notifyListeners();
      return;
    }
    _filteredKeys.remove(device.key);

    final int index = devices.indexWhere((WispDevice d) => d.key == device.key);
    if (index >= 0) {
      devices[index] = device;
    } else {
      devices.add(device);
    }
    devices.sort((WispDevice a, WispDevice b) => a.alias.compareTo(b.alias));
    // 发现只更新「这一刻在线的是谁」，不写联系人簿：
    // 一发现就入簿会把联系人页塞满从没说过话的设备，也让「未保留」失去意义。
    // 真正入簿在 _noteTraffic（有消息/文件往来时）。
    notifyListeners();
  }

  /// 供测试直接喂进一台设备，走和真实发现完全一样的过滤逻辑。
  @visibleForTesting
  void acceptDeviceForTest(WispDevice device) => _upsertDevice(device);

  /// 供测试喂原生事件，走和真实通道完全一样的处理逻辑。
  @visibleForTesting
  Future<void> handleDesktopEventForTest(
          String event, Map<Object?, Object?> args) =>
      _onDesktopEvent(event, args);

  /// 传输进度不能按块刷新：一次 notifyListeners 会重建整棵树，实测 10Hz
  /// 时接收端被自己的界面拖到 1MB/s（30MB 花了 28.8 秒），降到 2Hz 后同样
  /// 的文件 6.3 秒传完。500ms 一次对肉眼仍是连续进度，代价却小一个数量级。
  void _throttleNotify() {
    final DateTime now = DateTime.now();
    if (now.difference(_lastNotify).inMilliseconds < 500) return;
    _lastNotify = now;
    notifyListeners();
  }

  void _log(String message) {
    banner = message;
    notifyListeners();
  }

  void clearBanner() {
    if (banner == null) return;
    banner = null;
    notifyListeners();
  }

  /// 手动重扫网段（组播被墙时的主要救命手段）。
  Future<void> rescan() async {
    interfaces = await NetworkInterfaceInfo.list();
    await _discovery?.scanSubnet();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 更新检查
  // ---------------------------------------------------------------------------

  /// 应用长时间挂着不重启时，每 30 分钟看一眼"到点了吗"；
  /// 真正的网络请求由 [_autoUpdateCheck] 按频率闸门放行，轮询本身零成本。
  void _startUpdatePolling() {
    _updateTimer?.cancel();
    _updateTimer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => unawaited(_autoUpdateCheck()),
    );
  }

  /// 按用户设置的频率自动检查更新。
  ///
  /// * 频率关闭或没到点：直接返回，不发任何网络请求；
  /// * 检查完成就记时间（失败也算，避免断网时反复请求）；
  /// * 查到更新：存进 [pendingUpdate]，弹一条不打扰的 SnackBar；
  /// * 请求期间用户改了频率设置：丢弃结果，等下一轮。
  Future<void> _autoUpdateCheck() async {
    if (_updateCheckInFlight) return;
    final int hours = settings.updateCheckHours;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (!WispUpdateCadence.isDue(
      hours,
      settings.lastUpdateCheckMs,
      now,
    )) {
      return;
    }

    _updateCheckInFlight = true;
    try {
      final WispUpdateInfo? info = await WispUpdateService.check();
      // 检查期间频率设置被改动了：这次结果不再可信，也不落时间戳。
      if (settings.updateCheckHours != hours) return;
      await updateSettings(settings.copyWith(lastUpdateCheckMs: now));
      if (info != null &&
          WispUpdateService.isNewer(
              info.latestVersion, WispReleaseNotes.currentVersion)) {
        pendingUpdate = info;
        banner = '发现新版本 v${info.latestVersion}，到 设置 → 关于 查看更新内容与下载';
        notifyListeners();
      }
    } finally {
      _updateCheckInFlight = false;
    }
  }

  /// 修改自动检查频率。落到下次到点前，已挂起的提醒不受影响。
  Future<void> setUpdateCheckHours(int hours) =>
      updateSettings(settings.copyWith(updateCheckHours: hours));

  /// 手动「检查更新」成功后调用：刷新上次检查时间，与自动检查共用闸门，
  /// 避免刚手动查完、启动定时器又立刻重复查一次。
  Future<void> markManualUpdateCheck() async {
    await updateSettings(
      settings.copyWith(
          lastUpdateCheckMs: DateTime.now().millisecondsSinceEpoch),
    );
  }

  // ---------------------------------------------------------------------------
  // 设置
  // ---------------------------------------------------------------------------

  Future<void> updateSettings(WispSettings next,
      {bool restartNetwork = false}) async {
    final bool networkChanged = settings.alias != next.alias ||
        settings.visible != next.visible ||
        settings.encryption != next.encryption ||
        settings.pin != next.pin ||
        settings.pinEnabled != next.pinEnabled ||
        settings.port != next.port ||
        settings.networkInterface != next.networkInterface ||
        settings.discoveryMode != next.discoveryMode ||
        settings.scanIntervalSeconds != next.scanIntervalSeconds ||
        settings.username != next.username;
    settings = next;
    await _settingsService.save(next);
    notifyListeners();
    if (restartNetwork && networkChanged) {
      await _startNetwork();
    }
  }

  Future<void> setThemeMode(ThemeMode mode) =>
      updateSettings(settings.copyWith(themeMode: mode));

  /// 列表密度：舒适 56 / 紧凑 44。
  Future<void> setDensity(WispDensity density) =>
      updateSettings(settings.copyWith(density: density));

  Future<void> setAlias(String alias) => updateSettings(
      settings.copyWith(
          alias: alias.trim().isEmpty ? settings.alias : alias.trim()),
      restartNetwork: true);

  /// 设置识别用户名。留空表示不设限。
  Future<void> setUsername(String username) async {
    final String value = username.trim();
    await updateSettings(settings.copyWith(username: value));
    // 用户名变了，之前被过滤掉的设备可能重新可见，清干净重新筛。
    _filteredKeys.clear();
    notifyListeners();
  }

  /// 修改监听端口。同机跑多个 LocalSend 时用得上。
  Future<void> setPort(int port) => updateSettings(
        settings.copyWith(port: port),
        restartNetwork: true,
      );

  /// 指定使用哪块网卡。传 null 表示自动。
  Future<void> setNetworkInterface(String? interfaceId) async {
    await updateSettings(
      settings.copyWith(
        networkInterface: interfaceId,
        clearNetworkInterface: interfaceId == null,
      ),
      restartNetwork: true,
    );
    localIp = await DiscoveryService.resolveLocalIp(settings.networkInterface);
    notifyListeners();
  }

  Future<void> setDiscoveryMode(DiscoveryMode mode) =>
      updateSettings(settings.copyWith(discoveryMode: mode),
          restartNetwork: true);

  Future<void> setScanInterval(int seconds) =>
      updateSettings(settings.copyWith(scanIntervalSeconds: seconds),
          restartNetwork: true);

  Future<void> setMinimizeToTray(bool value) async {
    await updateSettings(settings.copyWith(minimizeToTray: value));
    // 同步给原生层：托盘开关是窗口行为，得让 C++ 那边也知道。
    await DesktopService.setMinimizeToTray(value);
  }

  /// 静默启动：下次启动时不弹主窗口。
  ///
  /// 只影响"下一次启动"，当前这次窗口该在哪儿还在哪儿——用户点开关的时候
  /// 窗口正开着，把它藏起来只会莫名其妙。
  Future<void> setSilentStart(bool value) =>
      updateSettings(settings.copyWith(silentStart: value));

  /// 键盘走查的第 [index] 条过没过。位运算只写一份，见 [walkthroughMaskWith]。
  Future<void> setWalkthroughStep(int index, bool done) {
    final int next = walkthroughMaskWith(settings.walkthroughMask, index, done);
    if (next == settings.walkthroughMask) return Future<void>.value();
    return updateSettings(settings.copyWith(walkthroughMask: next));
  }

  /// 接收策略三态：真正生效的是 [WispSettings.receivePolicy]，
  /// 遗留的 autoAccept 布尔只跟着同步，供旧数据兼容。
  Future<void> setReceivePolicy(ReceivePolicy policy) => updateSettings(
        settings.copyWith(
          receivePolicy: policy,
          autoAccept: policy == ReceivePolicy.all,
        ),
      );

  /// 白名单只认 fingerprint：换 Wi-Fi、改别名都仍生效；不按 IP / 别名。
  /// 注意这是对端自报值，语义是「免打扰」不是身份认证，PIN 照旧生效。
  Future<void> toggleTrusted(String fingerprint) {
    final String id = fingerprint.trim();
    if (id.isEmpty) return Future<void>.value();
    final List<String> next = List<String>.from(settings.trustedFingerprints);
    final bool adding = !next.contains(id);
    if (adding) {
      next.add(id);
    } else {
      next.remove(id);
    }
    // 身份卡上打开「免确认接收」时，若策略还是「每次询问」白名单不会生效；
    // 顺手切到「仅白名单设备」，让开关所见即所得。
    final ReceivePolicy policy =
        adding && settings.receivePolicy == ReceivePolicy.ask
            ? ReceivePolicy.trusted
            : settings.receivePolicy;
    return updateSettings(settings.copyWith(
      trustedFingerprints: next,
      receivePolicy: policy,
    ));
  }

  /// 未保留 → 保留（也可反向取消保留）。
  Future<void> keepContact(String id, {bool keep = true}) async {
    final Contact? contact = ContactBook.byId(contacts, id);
    if (contact == null) return;
    contact.state = keep ? ContactState.kept : ContactState.temporary;
    contact.lastActive = DateTime.now();
    await _contactBook.save(contacts);
    notifyListeners();
  }

  Future<void> pinContact(String id, bool pinned) async {
    final Contact? contact = ContactBook.byId(contacts, id);
    if (contact == null) return;
    contact.pinned = pinned;
    // 置顶即视为「保留」：否则置顶一个未保留联系人，它仍可能被自动归档。
    if (pinned && contact.isTemporary) {
      contact.state = ContactState.kept;
      contact.stateBeforeArchive = null;
    }
    await _contactBook.save(contacts);
    notifyListeners();
  }

  /// 归档 / 取消归档：归档只是移出列表，聊天记录一条不删。
  Future<void> archiveContact(String id, {bool archive = true}) async {
    final Contact? contact = ContactBook.byId(contacts, id);
    if (contact == null) return;
    if (archive) {
      if (contact.state != ContactState.archived) {
        contact.stateBeforeArchive = contact.state;
      }
      contact.state = ContactState.archived;
    } else {
      final ContactState? previous = contact.stateBeforeArchive;
      contact.state = previous == null || previous == ContactState.archived
          ? ContactState.temporary
          : previous;
      contact.stateBeforeArchive = null;
    }
    await _contactBook.save(contacts);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 开机启动（状态一律以系统为准）
  // ---------------------------------------------------------------------------

  LaunchAtLoginState _launchAtLogin = LaunchAtLoginState.unsupported;
  bool get launchAtLoginSupported => _launchAtLogin.supported;
  bool get launchAtLoginEnabled => _launchAtLogin.enabled;
  bool get launchAtLoginBusy => _launchBusy;
  bool _launchBusy = false;

  /// 进入设置页时再查一次：用户很可能刚在**系统的**登录项设置里改过，
  /// 应用启动时那次回查已经过期了。
  Future<void> refreshLaunchAtLogin() async {
    final LaunchAtLoginState latest = await LaunchAtLogin.status();
    if (latest.supported == _launchAtLogin.supported &&
        latest.enabled == _launchAtLogin.enabled) {
      return;
    }
    _launchAtLogin = latest;
    notifyListeners();
  }

  /// 返回 false 表示没生效。设置页会回滚开关并提示，不会留下"看起来开了、
  /// 下次开机却没启动"的状态。
  Future<bool> setLaunchAtLogin(bool enabled) async {
    if (_launchBusy) return false;
    _launchBusy = true;
    notifyListeners();
    try {
      final bool ok = await LaunchAtLogin.set(enabled);
      // 不信任"写成功"：写完回查系统，状态没变就当没生效。
      _launchAtLogin = await LaunchAtLogin.status();
      return ok && _launchAtLogin.enabled == enabled;
    } finally {
      _launchBusy = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // 服务守护（Windows 服务）
  // ---------------------------------------------------------------------------

  /// 守护服务状态：0=未安装 1=已安装未运行 2=运行中。
  int _serviceStatus = 0;
  int get serviceStatus => _serviceStatus;
  bool get serviceBusy => _serviceBusy;
  bool _serviceBusy = false;

  /// 安装/卸载守护服务。返回 false 表示没完成（常见：用户在 UAC 里取消）。
  Future<bool> setServiceGuard(bool install) async {
    if (_serviceBusy) return false;
    _serviceBusy = true;
    notifyListeners();
    try {
      final bool ok = install
          ? await DesktopService.installService()
          : await DesktopService.uninstallService();
      _serviceStatus = await DesktopService.serviceStatus();
      if (ok) {
        await updateSettings(
            settings.copyWith(installAsService: _serviceStatus != 0));
      }
      return ok;
    } finally {
      _serviceBusy = false;
      notifyListeners();
    }
  }

  /// 重启守护服务。返回 false 表示没完成（未安装、UAC 被取消、或服务卡在停止中）。
  Future<bool> restartServiceGuard() async {
    if (_serviceBusy) return false;
    _serviceBusy = true;
    notifyListeners();
    try {
      final bool ok = await DesktopService.restartService();
      _serviceStatus = await DesktopService.serviceStatus();
      return ok;
    } finally {
      _serviceBusy = false;
      notifyListeners();
    }
  }

  Future<void> setVisible(bool visible) =>
      updateSettings(settings.copyWith(visible: visible), restartNetwork: true);

  Future<void> setEncryption(bool value) async {
    if (value && certFingerprint == null) {
      certFingerprint = await WispTls.fingerprint();
      if (certFingerprint == null) return;
    }
    await updateSettings(
      settings.copyWith(encryption: value),
      restartNetwork: true,
    );
  }

  /// 重新生成本机证书（相当于换一张新身份证）：重载指纹、把新指纹写回设置、
  /// 重启接收服务。对端会看到指纹变化——这正是 TOFU 要问用户确认的场景。
  Future<bool> regenerateCertificate() async {
    final bool ok = await WispTls.generate();
    certSource = WispTls.source;
    certFingerprint = await WispTls.fingerprint();
    if (ok && certFingerprint != null) {
      final String compact = WispTls.normalizeFingerprint(certFingerprint!);
      if (settings.fingerprint != compact) {
        settings = settings.copyWith(fingerprint: compact);
        await _settingsService.save(settings);
      }
      await _startNetwork();
    }
    notifyListeners();
    return ok && certFingerprint != null;
  }

  Future<void> setPin(bool enabled, {String? pin}) => updateSettings(
        settings.copyWith(pinEnabled: enabled, pin: pin ?? settings.pin),
        restartNetwork: true,
      );

  /// 设置页的"自动接收"开关：同时把遗留的 autoAccept 与新的接收策略同步，
  /// 开=全部自动、关=每次询问。真正生效的是 [WispSettings.receivePolicy]。
  Future<void> setAutoAccept(bool value) => updateSettings(settings.copyWith(
        autoAccept: value,
        receivePolicy: value ? ReceivePolicy.all : ReceivePolicy.ask,
      ));

  Future<void> setSaveDirectory(String? path) =>
      updateSettings(settings.copyWith(saveDirectory: path));

  // ---------------------------------------------------------------------------
  // 待发送列表
  // ---------------------------------------------------------------------------

  void addFiles(List<TransferFile> files) {
    for (final TransferFile file in files) {
      final bool exists = draft
          .any((TransferFile f) => f.path == file.path && f.name == file.name);
      if (!exists) draft.add(file);
    }
    notifyListeners();
  }

  /// 拖拽进来的路径（原生层回调）：展开文件夹、并入待发清单，并通知外壳切到发送页。
  ///
  /// `composeTick` 是给 HomeShell 的信号——它只在变化时翻页，避免把"翻页"这件事
  /// 耦合进状态机，也避免用户在别的页面时被静默吞掉。
  ///
  /// **例外一（优先级最高）：落在某一台设备上（会话行 / 联系人卡片）时，先把那台
  /// 设备的会话打开，再把文件直接发给它**。[dropPoint] 是 Flutter 逻辑坐标，由原生
  /// `WM_DROPFILES` 的松手位置换算而来；为空表示原生没给坐标（macOS 暂未回传）。
  ///
  /// 落点判断必须排在"活跃会话直发"之前：聊天页开着 A 会话时把文件扔到会话行 B，
  /// 用户指的是 B。早期版本先判活跃会话，落点被忽略，文件静默发给了 A。
  ///
  /// **例外二：没有落在任何设备上、但当前正打开某个会话时，直接发给这台设备**。
  /// 对端已经由会话确定，再弹一次「发给谁」纯属多余（用户实测反馈）。这条链路
  /// 不进 draft、不动 composeTick，完全绕过发送页。
  ///
  /// 都不满足时退回"加入待发清单 → 打开发送页"。
  ///
  /// [sendOverride] 仅用于测试注入发送实现；生产走 [sendTo]。
  Future<void> addDroppedPaths(
    List<String> paths, {
    Offset? dropPoint,
    Future<String?> Function(WispDevice device, List<TransferFile> files)?
        sendOverride,
  }) async {
    if (paths.isEmpty) return;
    final List<TransferFile> incoming = <TransferFile>[];
    for (final String path in paths) {
      incoming.addAll(await Pickers.fromPaths(<String>[path]));
    }
    if (incoming.isEmpty) {
      banner = '拖进来的内容没有可发送的文件（快捷方式或没有读取权限）';
      notifyListeners();
      return;
    }
    // 先看落点，再看活跃会话：用户把文件扔到哪台设备身上，目标就是那台设备。
    if (dropPoint != null) {
      final String? peerKey = WispDropTargets.hitTest(dropPoint);
      if (peerKey != null) {
        await _dropOntoPeer(peerKey, incoming, sendOverride: sendOverride);
        return;
      }
    }
    final WispDevice? chatDevice = deviceForActiveChat();
    if (chatDevice != null) {
      final Future<String?> Function(WispDevice, List<TransferFile>) send =
          sendOverride ??
              (WispDevice device, List<TransferFile> files) =>
                  sendTo(device, files: files);
      unawaited(() async {
        final String? error = await send(chatDevice, incoming);
        banner = error ??
            (incoming.length == 1
                ? '已把 1 个文件发给 ${chatDevice.alias}'
                : '已把 ${incoming.length} 个文件发给 ${chatDevice.alias}');
        notifyListeners();
      }());
      return;
    }
    final int before = draft.length;
    addFiles(incoming);
    final int added = draft.length - before;
    if (added == 0) {
      banner = '这些内容已经在待发清单里了';
      notifyListeners();
      return;
    }
    composeTick++;
    banner = added == 1 ? '已加入 1 个文件，选一台设备发出去' : '已加入 $added 个文件，选一台设备发出去';
    notifyListeners();
  }

  /// 文件落在某台设备上：先把它的会话打开（没有就新建），再直接发。
  ///
  /// 打开会话和发送是两个独立动作，顺序不能反：会话先开，用户才能看到"正在
  /// 发给他"的过程；如果对方已经离线，这里只开会话、不假装发送成功。
  Future<void> _dropOntoPeer(
    String peerKey,
    List<TransferFile> files, {
    Future<String?> Function(WispDevice device, List<TransferFile> files)?
        sendOverride,
  }) async {
    WispDevice? target;
    for (final WispDevice device in devices) {
      if (device.key == peerKey) {
        target = device;
        break;
      }
    }
    if (target == null) {
      // 离线：会话照开（历史还能看），但绝不假装发出去了，也不偷偷塞进待发
      // 清单——那样用户下次打开发送页会莫名其妙多出几个文件。
      final Conversation? conversation = conversationOf(peerKey);
      final Contact? contact = ContactBook.byId(contacts, peerKey);
      final String alias = conversation?.peerAlias ?? contact?.alias ?? '这台设备';
      final String ip = conversation?.peerIp ??
          (contact != null && contact.knownIps.isNotEmpty
              ? contact.knownIps.last
              : '');
      if (deviceForActiveChat()?.key != peerKey) {
        openChat(WispDevice(alias: alias, ip: ip, fingerprint: peerKey));
        requestOpenConversation(peerKey);
      }
      banner = '$alias 不在附近，这次没发出去';
      notifyListeners();
      return;
    }

    // 会话已经开着就不必再开一遍：重复 requestOpenConversation 会让聊天页重新
    // 走一次进入动画并回到顶部，用户看到的是"文件发出去的同时页面刷新了"。
    if (deviceForActiveChat()?.key != target.key) {
      openChat(target);
      requestOpenConversation(target.key);
    }
    final Future<String?> Function(WispDevice, List<TransferFile>) send =
        sendOverride ??
            (WispDevice device, List<TransferFile> list) =>
                sendTo(device, files: list);
    final String? error = await send(target, files);
    banner = error ??
        (files.length == 1
            ? '已把 1 个文件发给 ${target.alias}'
            : '已把 ${files.length} 个文件发给 ${target.alias}');
    notifyListeners();
  }

  /// 一条历史记录还原成待发文件（「再次发送 / 继续传输」共用同一份）。
  ///
  /// 只收还在原位的文件：用户可能已经把其中几个移走或删了，剩下的照样能发。
  List<TransferFile> filesFromRecord(TransferRecord record) {
    final List<TransferFile> files = <TransferFile>[];
    for (int i = 0; i < record.paths.length; i++) {
      final String path = record.paths[i];
      final File file = File(path);
      if (!file.existsSync()) continue;
      // 名字要用记录里那份：文件夹展开时它是「根目录/相对路径」，
      // 光看 path 会丢掉层级，接收端就还原不出目录结构了。
      final String name = i < record.fileNames.length
          ? record.fileNames[i]
          : path.split(Platform.pathSeparator).last;
      files.add(TransferFile(
        id: path,
        name: name,
        size: file.lengthSync(),
        path: path,
        mime: Pickers.mimeFor(name),
      ));
    }
    return files;
  }

  /// 按 IP 找一台在线设备（先看记录里记下的 IP，再按别名兜底）。
  WispDevice? deviceForRecord(TransferRecord record) {
    final String? ip = record.peerIp;
    if (ip != null && ip.isNotEmpty) {
      for (final WispDevice device in devices) {
        if (device.ip == ip) return device;
      }
    }
    for (final WispDevice device in devices) {
      if (device.alias == record.peerAlias) return device;
    }
    return null;
  }

  /// 这条记录能不能「继续传输」：只有断在半路的出站记录才有这个说法。
  ///
  /// 三个条件缺一不可——发出去过的、没成功的、源文件还在、对端此刻在线。
  /// 能续多少不在这里估：那要等 prepare 应答里对端报的 resumeOffsets，
  /// 提前给一个数就是编的。
  bool canContinueRecord(TransferRecord record) =>
      record.direction == TransferDirection.outgoing &&
      !record.success &&
      record.existingPaths.isNotEmpty &&
      deviceForRecord(record) != null;

  /// 继续传输：把这条记录里的文件直接推给对端。
  ///
  /// 与「再次发送」的分工：那个只是把文件放回待发清单，用户还得再挑设备、
  /// 再点发送；断线续传要的是"接着上次那条跑"，一次就到传输中。
  /// 走的是同一条 prepare-upload，对端在应答里给 resumeOffsets，
  /// 它已经收下的字节不会再传一遍。
  ///
  /// 返回提示文案，null 表示已经发起来了。
  Future<String?> continueRecord(TransferRecord record) async {
    final WispDevice? device = deviceForRecord(record);
    if (device == null) return '${record.peerAlias} 现在不在附近，等它上线再继续';
    final List<TransferFile> files = filesFromRecord(record);
    if (files.isEmpty) return '这些文件已经不在原来的位置了';
    // 先把界面切到这个对端的会话：进度挂在会话上，用户才看得到在续。
    openChat(device);
    return sendTo(device, files: files);
  }

  /// 把一条历史记录的源文件放回待发清单（不清空用户已经选好的内容）。
  /// 返回提示文案，null 表示已经放进去了。
  Future<String?> resendFromRecord(TransferRecord record) async {
    final List<TransferFile> files = filesFromRecord(record);
    if (files.isEmpty) return '这些文件已经不在原来的位置了';
    final int before = draft.length;
    addFiles(files);
    final int added = draft.length - before;
    if (added == 0) {
      banner = '这些内容已经在待发清单里了';
      notifyListeners();
      return null;
    }
    preferredPeerIp = _peerIpFor(record);
    composeTick++;
    banner = added == 1 ? '已放回 1 个文件，选一台设备发出去' : '已放回 $added 个文件，选一台设备发出去';
    notifyListeners();
    return null;
  }

  /// 这台对端身上正在进行的传输（收发都算），没有就返回 null。
  ///
  /// 会话列表与聊天页共用：进度只有这一个来源，列表里一行字、会话里一条
  /// 进度条，读的是同一份 session，不会再出现"两处数字不一样"。
  TransferSession? liveSessionFor(String? peerKey) {
    if (peerKey == null || peerKey.isEmpty) return null;
    for (final TransferSession session in sessions) {
      if (session.status.isFinished) continue;
      if (session.peerFingerprint == peerKey || session.peerIp == peerKey) {
        return session;
      }
    }
    return null;
  }

  /// 当前正在看的会话对应设备；没有打开会话 / 对端离线时返回 null。
  /// [activeChatKey] 由 ChatPage 的 enterChat / leaveChat 维护。
  WispDevice? deviceForActiveChat() {
    final String? key = activeChatKey;
    if (key == null) return null;
    final Conversation? conversation = conversationOf(key);
    if (conversation == null) return null;
    return deviceForConversation(conversation);
  }

  /// 对端还在线就返回它的 IP，让发送页直接选中；不在线返回 null（用户自己挑）。
  String? _peerIpFor(TransferRecord record) {
    for (final WispDevice device in devices) {
      if (record.peerIp != null && device.ip == record.peerIp) return device.ip;
    }
    for (final WispDevice device in devices) {
      if (device.alias == record.peerAlias) return device.ip;
    }
    return null;
  }

  void removeFile(TransferFile file) {
    draft.remove(file);
    notifyListeners();
  }

  void clearDraft() {
    draft.clear();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 发送
  // ---------------------------------------------------------------------------

  /// 发送端要如实上报本机端口与实际协议：对端拿这两个字段决定回连地址。
  /// 曾经写死 53317/https，改过端口或退回 HTTP 时对端会连错地方。
  SenderService _sender() => SenderService(
        alias: settings.alias,
        fingerprint: settings.fingerprint,
        deviceKind: settings.deviceKind.name,
        port: settings.port,
        secure: encrypted,
      );

  /// 发送到某台设备。返回错误文案（null 表示已发起或完成）。
  ///
  // ---------------------------------------------------------------------------
  // TOFU：首次连接固定
  //
  // 独立证书解决了"私钥所有安装都有"，剩下的是"第一次见到的到底是谁"。
  // 规则：首次成功握手时记住 (别名, IP) 对应的证书指纹；之后同一位置换了证书
  // 就停下来问用户，而不是默默连上去。接收端仍然无法验证发送方（Dart 的
  // HttpClient 不支持客户端证书），这条边界写在 README 的已知取舍里。
  // ---------------------------------------------------------------------------

  /// 发送前的信任闸门。返回 null 表示可以发；返回字符串表示这次不发。
  Future<String?> _trustGate(WispDevice device) async {
    final TrustCheck check = PeerTrust.check(
      alias: device.alias,
      ip: device.ip,
      claimed: device.fingerprint,
      pins: pinnedPeers,
    );
    if (check.verdict != TrustVerdict.changed) return null;
    final PinnedPeer pinned = check.pinned!;
    final bool ok = await (onTrustConflict?.call(device, pinned) ?? false);
    if (!ok) {
      return '${device.alias} 的证书和上次不一致，已中止这次发送。'
          '如果对方刚重装过 Wisp，确认后可以继续；否则同网段可能有设备在冒充它';
    }
    await _pinPeer(device);
    return null;
  }

  /// 固定一台设备的证书。只接受真实的证书哈希形状，老客户端的随机串不记。
  Future<void> _pinPeer(WispDevice device) async {
    final String claim = device.fingerprint.trim().toLowerCase();
    if (!WispSettings.isSha256Fingerprint(claim)) return;
    pinnedPeers[PeerTrust.keyOf(device.alias, device.ip)] = PinnedPeer(
      alias: device.alias,
      ip: device.ip,
      fingerprint: claim,
      pinnedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await _trustStore.save(pinnedPeers);
  }

  /// 用户主动解除固定：下次连接重新"首次信任"。
  Future<void> forgetPinnedPeer(PinnedPeer peer) async {
    pinnedPeers.remove(PeerTrust.keyOf(peer.alias, peer.ip));
    await _trustStore.save(pinnedPeers);
    notifyListeners();
  }

  /// 断点续传缓存的占用（半截文件总和）。
  ///
  /// 只有真的有缓存时才在设置页露一行——没有半截文件时那一行毫无信息量，
  /// 白白把「接收」分组撑长。
  int resumeCacheBytes = 0;

  Future<void> refreshResumeCache() async {
    final int size = await _receiver?.resumeCacheBytes() ?? 0;
    if (size == resumeCacheBytes) return;
    resumeCacheBytes = size;
    notifyListeners();
  }

  /// 用户主动清空续传缓存：删掉所有半截文件，代价是那些文件下次要重传。
  Future<void> clearResumeCache() async {
    await _receiver?.clearResumeCache();
    await refreshResumeCache();
  }

  /// [files] 为空时发送待发清单 [draft]（SendPage / 重发流程）；
  /// 传入 [files] 时直发这批文件（聊天 composer 附件），**不动 draft**。
  Future<String?> sendTo(
    WispDevice device, {
    String? pin,
    List<TransferFile>? files,
  }) async {
    final bool usesDraft = files == null;
    final List<TransferFile> payload = usesDraft
        ? List<TransferFile>.from(draft)
        : List<TransferFile>.from(files);
    if (payload.isEmpty) return '还没有选择文件';

    final String? blocked = await _trustGate(device);
    if (blocked != null) return blocked;

    final TransferSession session = TransferSession(
      id: DateTime.now().microsecondsSinceEpoch.toRadixString(16),
      peerAlias: device.alias,
      peerIp: device.ip,
      direction: TransferDirection.outgoing,
      files: payload,
      peerKind: device.kind,
      status: TransferStatus.pending,
      peerFingerprint: device.fingerprint,
    );
    sessions.insert(0, session);
    activeSession = session;
    notifyListeners();

    final SenderService sender = _sender();

    try {
      session.status = TransferStatus.waiting;
      notifyListeners();
      await sender.prepare(session, device, pin: pin);
      // 走到这里说明 TLS 握手已通过"对端证书 == 它声明的指纹"这道校验，
      // 现在才值得记下这张证书——还没握手成功就固定，等于把伪造的声明当真。
      await _pinPeer(device);
      if (session.status == TransferStatus.completed) {
        _finishSession(session, clearDraft: usesDraft);
        return null;
      }
      await sender.uploadAll(
        session,
        device,
        onProgress: _throttleNotify,
        isCanceled: () => session.status == TransferStatus.canceled,
      );
      _finishSession(session, clearDraft: usesDraft);
      return null;
    } on SendFailure catch (e) {
      session.status = TransferStatus.failed;
      session.error = e.message;
      if (e.pinRequired) {
        // PIN 缺失不算失败：移除这条临时会话，等用户在弹窗里输入后重发。
        sessions.remove(session);
        activeSession = null;
      } else {
        _finishSession(session, clearDraft: usesDraft);
      }
      notifyListeners();
      return e.message;
    } catch (e) {
      session.status = TransferStatus.failed;
      // 原始 SocketException 文本对用户没有意义，统一翻成能照做的说法。
      final String message = SenderService.describeFailure(e);
      session.error = message;
      _finishSession(session, clearDraft: usesDraft);
      return message;
    }
  }

  Future<void> cancelSession(TransferSession session) async {
    session.cancel();
    notifyListeners();
    final WispDevice? device = devices.cast<WispDevice?>().firstWhere(
          (WispDevice? d) => d?.ip == session.peerIp,
          orElse: () => null,
        );
    if (device != null) {
      final SenderService sender = _sender();
      await sender.cancel(session, device);
    }
    _finishSession(session);
  }

  void _finishSession(TransferSession session, {bool clearDraft = true}) {
    // 取消和正常结束可能都会走到这里，用集合保证只记一次。
    if (!_finished.add(session.id)) return;
    // 这份集合只是去重用的，不能无限长。
    if (_finished.length > 256) {
      _finished
        ..clear()
        ..add(session.id);
    }
    if (session.status == TransferStatus.pending ||
        session.status == TransferStatus.waiting) {
      session.status = TransferStatus.canceled;
    }
    final bool success = session.status == TransferStatus.completed;
    // 直发（聊天 composer 附件）不经过 draft，成功与否都不能清用户的待发清单。
    if (session.direction == TransferDirection.outgoing &&
        success &&
        clearDraft) {
      draft.clear();
    }
    final TransferRecord record = TransferRecord(
      id: session.id,
      peerAlias: session.peerAlias,
      direction: session.direction,
      fileNames: session.files.map((TransferFile f) => f.name).toList(),
      bytes: session.doneBytes,
      time: DateTime.now(),
      success: success,
      // 出站记源文件路径（"再次发送"要用）；入站按 fileId 从 savedPaths 取
      // 真实落盘路径（safeFileName 改名 / 重名加后缀后的路径）。两者都与
      // fileNames 下标严格对齐，缺失用空字符串占位而不是过滤掉，否则重发 /
      // 打开目录时文件名会整体错位一格。
      paths: session.direction == TransferDirection.outgoing
          ? session.files.map((TransferFile f) => f.path ?? '').toList()
          : session.files
              .map((TransferFile f) => session.savedPaths[f.id] ?? '')
              .toList(),
      saveDir: session.saveDir,
      peerIp: session.peerIp,
    );
    history.insert(0, record);
    // 统一账本：一次文件传输也是一条聊天消息。文字走 preview、文件走 files，
    // 但本地只有 conversations 这一份账；history 双写保留给「记录」页与重发。
    final Conversation conversation = _ensureConversation(
      _peerKeyFor(session),
      session.peerAlias,
      session.peerIp,
    );
    // 传完（或尝试过）一次文件就是一次真实往来：这台设备从此刻进联系人簿。
    final WispDevice? live = deviceForConversation(conversation);
    _noteTraffic(
      session.peerFingerprint ?? live?.fingerprint ?? '',
      session.peerAlias,
      session.peerIp,
      kind: live?.kind ?? DeviceKind.unknown,
    );
    conversation.add(ChatMessage(
      id: 'files-${session.id}',
      direction: session.direction == TransferDirection.outgoing
          ? MessageDirection.outgoing
          : MessageDirection.incoming,
      text: '',
      time: record.time,
      // 失败原因必须跟着消息一起落盘：以前这里只用默认值（已发送），
      // 精心写好的"对方没确认接收""证书指纹不符"到这一步就全丢了，
      // 用户只看到一条没有任何解释的失败记录，只能来问"为什么没传过去"。
      status: success ? MessageStatus.sent : MessageStatus.failed,
      error: success
          ? null
          : (session.error ??
              (session.status == TransferStatus.canceled
                  ? '这次传输被取消了，没有传完'
                  : '这次传输没有完成')),
      attachments: <ChatAttachment>[
        for (int i = 0; i < session.files.length; i++)
          ChatAttachment(
            name: session.files[i].name,
            size: session.files[i].size,
            path: i < record.paths.length ? record.paths[i] : '',
            mime: session.files[i].mime,
          ),
      ],
    ));
    _sortConversations();
    unawaited(_messageService.save(conversations));
    // 超出 HistoryService.limit 的只是"归档"，记录不删：内存与磁盘都全量保留，
    // 主列表按建议数量展示即可。P1 再做归档分区与搜索，绝不在这里截断删除。
    // 结束的会话不必再留在内存里：sessions 只为进行中的传输服务。
    sessions.removeWhere(
        (TransferSession s) => s != session && s.status.isFinished);
    unawaited(_historyService.save(history));
    // 一次传输收尾后，续传缓存可能刚长出（或刚被清掉）一份半截文件。
    unawaited(refreshResumeCache());
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 消息（IM 式聊天，消息本身不落文件）
  // ---------------------------------------------------------------------------

  /// 会话归属：优先用对端 certificate fingerprint（永不退化成 IP 的身份），
  /// 老设备没有 fingerprint 时退回当前在线设备的 key，最后才是 IP。
  String _peerKeyFor(TransferSession session) {
    final String own = (session.peerFingerprint ?? '').trim();
    if (own.isNotEmpty) return own;
    for (final WispDevice device in devices) {
      if (device.ip == session.peerIp) return device.key;
    }
    return session.peerIp;
  }

  /// 一次真实往来：从这一刻起，对端才算联系人。
  ///
  /// 发现（[_upsertDevice]）刻意不写联系人簿；只有收发消息、传完一次文件才走这里。
  /// 只有 IP 的老设备不按地址认人，继续以「未保留」形态存在。
  void _noteTraffic(
    String id,
    String alias,
    String ip, {
    DeviceKind kind = DeviceKind.unknown,
  }) {
    final String key = id.trim();
    if (!ContactBook.isStableId(key)) return;
    ContactBook.upsert(
      contacts,
      WispDevice(alias: alias, ip: ip, fingerprint: key, kind: kind),
    );
    unawaited(_contactBook.save(contacts));
  }

  /// 启动迁移：把联系人簿和真实会话对齐。
  ///
  /// 1) 有消息、却还没有联系人的老会话（2.2.9 前删过记录 / 从没入簿）：补一条。
  /// 2) 「未保留、没置顶、也没有任何会话」的条目，是旧版「发现即入簿」留下的
  ///    脏数据；按新口径它从来就不是联系人，直接清掉（保留/归档不动）。
  /// 返回改动条数，调用方据此决定是否落盘。
  int _reconcileContacts() {
    int changed = 0;
    final Set<String> conversationKeys = <String>{};
    for (final Conversation conversation in conversations) {
      conversationKeys.add(conversation.peerKey);
      if (conversation.messages.isEmpty) continue;
      if (!ContactBook.isStableId(conversation.peerKey)) continue;
      if (ContactBook.byId(contacts, conversation.peerKey) != null) continue;
      contacts.add(Contact(
        id: conversation.peerKey,
        alias: conversation.peerAlias,
        kind: DeviceKind.unknown,
        firstSeen: conversation.messages.first.time,
        lastActive: conversation.messages.last.time,
      )..noteIp(conversation.peerIp));
      changed += 1;
    }
    final int before = contacts.length;
    contacts.removeWhere((Contact contact) =>
        contact.isTemporary &&
        !contact.pinned &&
        !conversationKeys.contains(contact.id));
    changed += before - contacts.length;
    return changed;
  }

  @visibleForTesting
  int reconcileContactsForTest() => _reconcileContacts();

  /// 找会话对应的联系人。老会话按 IP 存时，用当前在线设备补出 fingerprint。
  Contact? contactOf(String peerKey) {
    final Contact? direct = ContactBook.byId(contacts, peerKey);
    if (direct != null) return direct;
    final Conversation? conversation = conversationOf(peerKey);
    if (conversation == null) return null;
    for (final WispDevice device in devices) {
      if (device.ip == conversation.peerIp) {
        return ContactBook.byId(contacts, device.fingerprint);
      }
    }
    return null;
  }

  Conversation? conversationOf(String peerKey) {
    for (final Conversation conversation in conversations) {
      if (conversation.peerKey == peerKey) return conversation;
    }
    return null;
  }

  /// 会话对应的设备（先按指纹找，再退回 IP）。
  ///
  /// 找不到说明对端已经离线：界面据此把输入框置灰，而不是让用户敲完一大段
  /// 话再收到一句"连接失败"。
  WispDevice? deviceForConversation(Conversation conversation) {
    for (final WispDevice device in devices) {
      if (device.key == conversation.peerKey) return device;
    }
    for (final WispDevice device in devices) {
      if (device.ip == conversation.peerIp) return device;
    }
    return null;
  }

  /// 打开（没有就新建）与某台设备的会话，并清掉未读。
  Conversation openChat(WispDevice device) {
    final Conversation conversation =
        _ensureConversation(device.key, device.alias, device.ip);
    enterChat(conversation.peerKey);
    return conversation;
  }

  /// 联系人**不在线**时也能打开它的会话：看历史、等它上线。
  ///
  /// 联系人页以前要求「设备在线且没有会话」才能建会话，离线联系人点了就
  /// 什么都不发生（连提示都没刷出来）。会话键就是联系人 id（证书指纹），
  /// 不需要伪造一台在线设备；聊天页会自己把输入框置灰。
  Conversation openChatForContact(Contact contact) {
    final Conversation conversation = _ensureConversation(
      contact.id,
      contact.alias,
      contact.knownIps.isEmpty ? '' : contact.knownIps.first,
    );
    enterChat(conversation.peerKey);
    return conversation;
  }

  /// 进入聊天页：把这条会话标记为"正在看"。
  ///
  /// 之后到达的消息不再计未读、也不再弹桌面提醒——用户正盯着它看，
  /// 再提醒一次就是打扰。
  void enterChat(String peerKey) {
    activeChatKey = peerKey;
    final Conversation? conversation = conversationOf(peerKey);
    if (conversation != null && conversation.unread > 0) {
      conversation.unread = 0;
    }
    notifyListeners();
  }

  /// 离开聊天页。之后到达的消息重新计未读。
  void leaveChat() {
    activeChatKey = null;
  }

  void deleteConversation(String peerKey) {
    conversations.removeWhere((Conversation c) => c.peerKey == peerKey);
    if (activeChatKey == peerKey) activeChatKey = null;
    // 会话没了，草稿也一起走：留着只会在列表上凭空多出一行"写到一半"。
    if (_messageDrafts.remove(peerKey) != null) {
      unawaited(_draftService.save(_messageDrafts));
    }
    unawaited(_messageService.save(conversations));
    notifyListeners();
  }

  /// 只删本地这一条消息，不动会话和对方设备。
  /// 聊天软件的基本操作：收到一条没用的消息，不该只能删掉整段对话。
  void deleteMessage(String peerKey, String messageId) {
    final Conversation? conversation = conversationOf(peerKey);
    if (conversation == null) return;
    final int before = conversation.messages.length;
    conversation.messages.removeWhere((ChatMessage m) => m.id == messageId);
    if (conversation.messages.length == before) return;
    unawaited(_messageService.save(conversations));
    notifyListeners();
  }

  Conversation _ensureConversation(String key, String alias, String ip) {
    final Conversation? existing = conversationOf(key);
    if (existing != null) {
      existing.peerAlias = alias;
      existing.peerIp = ip;
      return existing;
    }
    final Conversation fresh =
        Conversation(peerKey: key, peerAlias: alias, peerIp: ip);
    conversations.insert(0, fresh);
    return fresh;
  }

  void _sortConversations() {
    conversations.sort(
        (Conversation a, Conversation b) => b.lastTime.compareTo(a.lastTime));
  }

  /// 读剪贴板里的纯文本，没有就返回 null。
  Future<String?> clipboardText() async {
    try {
      final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
      final String? text = data?.text;
      if (text == null || text.trim().isEmpty) return null;
      return text;
    } catch (_) {
      // 个别平台（无头 Linux、被策略禁用的会话）读剪贴板会抛异常。
      return null;
    }
  }

  /// 把当前剪贴板内容作为一条消息发出去。
  Future<String?> sendClipboard(WispDevice device) async {
    final String? text = await clipboardText();
    if (text == null) return '剪贴板里没有文字';
    return sendText(device, text);
  }

  /// 发送一条文本消息。返回错误文案（null 表示已送达）。
  ///
  /// 与 [sendTo] 的区别是根本性的：这里不建 [TransferSession]、不进
  /// [draft]、不写传输历史、不落任何文件——消息就是一段话，直接进会话。
  Future<String?> sendText(WispDevice device, String text) async {
    final String value = text.trim();
    if (value.isEmpty) return '没有可发送的内容';
    if (value.length > WispProtocol.maxMessageChars) {
      return '内容太长，最多 ${WispProtocol.maxMessageChars ~/ 1024}K 字符';
    }

    final Conversation conversation =
        _ensureConversation(device.key, device.alias, device.ip);
    // 发出第一条消息才算认识：光被发现、被点开都不写联系人簿。
    _noteTraffic(device.fingerprint, device.alias, device.ip,
        kind: device.kind);
    final DateTime now = DateTime.now();
    final ChatMessage message = ChatMessage(
      id: '${now.microsecondsSinceEpoch.toRadixString(16)}-${_messageSeq++}',
      direction: MessageDirection.outgoing,
      text: value,
      time: now,
      status: MessageStatus.sending,
    );
    conversation.add(message);
    _sortConversations();
    notifyListeners();
    return _deliver(device, message);
  }

  /// 重发一条失败的消息（气泡上点一下就走这里）。
  Future<String?> resendMessage(WispDevice device, ChatMessage message) async {
    if (message.status == MessageStatus.sending) return null;

    // 文件消息不能当文字重发。
    // 以前这里一律走 _deliver（只发文字），于是点了"发送失败，点这里重试"
    // 实际是给对方发一条空文本，文件一个字节都没动，用户还以为在重传。
    if (message.hasAttachments) {
      final List<TransferFile> files = <TransferFile>[];
      for (final ChatAttachment attachment in message.attachments) {
        final String path = attachment.path.trim();
        if (path.isEmpty) continue;
        final File file = File(path);
        if (!file.existsSync()) continue;
        files.add(TransferFile(
          id: path,
          name: attachment.name,
          size: file.lengthSync(),
          path: path,
          mime: attachment.mime,
        ));
      }
      if (files.isEmpty) {
        return '这条消息里的文件已经不在原来的位置了，重新选一次文件发送';
      }
      return sendTo(device, files: files);
    }

    return _deliver(device, message);
  }

  /// 真正投递：更新状态 → 发请求 → 落盘。
  ///
  /// 发送中/成功/失败都只改这一条消息的 [MessageStatus]，不动列表顺序——
  /// 重发一条两小时前的消息，它应该还在原来的位置，而不是跳到最底下。
  Future<String?> _deliver(WispDevice device, ChatMessage message) async {
    final String? blocked = await _trustGate(device);
    if (blocked != null) {
      message.status = MessageStatus.failed;
      message.error = blocked;
      unawaited(_messageService.save(conversations));
      notifyListeners();
      return blocked;
    }
    message.status = MessageStatus.sending;
    message.error = null;
    notifyListeners();

    String? error;
    try {
      await _sender().sendTextMessage(
        device,
        id: message.id,
        text: message.text,
        timeMs: message.time.millisecondsSinceEpoch,
      );
      await _pinPeer(device);
      message.status = MessageStatus.sent;
      message.error = null;
    } on SendFailure catch (e) {
      message.status = MessageStatus.failed;
      message.error = e.message;
      error = e.message;
    } catch (e) {
      message.status = MessageStatus.failed;
      final String failure = SenderService.describeFailure(e);
      message.error = failure;
      error = failure;
    } finally {
      unawaited(_messageService.save(conversations));
      notifyListeners();
    }
    return error;
  }

  /// 消息 id 的自增后缀：同一毫秒内连发两条时，光靠时间戳会撞 id。
  int _messageSeq = 0;

  /// 收到一条消息：入会话、计未读、必要时在桌面上提醒一下。
  void _handleIncomingMessage(IncomingMessage message) {
    // 能发消息过来，说明对方此刻可达：并进设备列表，用户可以直接回。
    _upsertDevice(message.sender);
    // 对方主动发来消息，这条会话就有真实往来——此刻入簿，不必等用户回。
    _noteTraffic(
      message.sender.fingerprint,
      message.sender.alias,
      message.sender.ip,
      kind: message.sender.kind,
    );

    final Conversation conversation = _ensureConversation(
      message.sender.key,
      message.sender.alias,
      message.sender.ip,
    );
    conversation.add(ChatMessage(
      id: message.id,
      direction: MessageDirection.incoming,
      text: message.text,
      time: message.time,
    ));
    // 聊天页正开着这条会话、而且窗口真的在用户眼前：不记未读也不弹桌面。
    final bool focused =
        activeChatKey == conversation.peerKey && mainWindowVisible;
    if (!focused) conversation.unread += 1;
    _sortConversations();
    unawaited(_messageService.save(conversations));
    notifyListeners();
    if (!focused) unawaited(_notifyDesktopMessage(message));
  }

  /// 供测试直接喂一条入站消息，走和网络回调完全一样的处理逻辑。
  @visibleForTesting
  void receiveMessageForTest(IncomingMessage message) =>
      _handleIncomingMessage(message);

  /// 供测试/截图直接灌一段会话历史。
  ///
  /// 刻意**不**走 [_handleIncomingMessage]：那条路径会弹桌面提醒、还会落盘，
  /// 在 widget 测试里既不想要一条 150ms 的重试定时器，也不需要写 SharedPreferences。
  @visibleForTesting
  void seedConversationForTest(Conversation conversation) {
    conversations
        .removeWhere((Conversation c) => c.peerKey == conversation.peerKey);
    conversations.add(conversation);
    _sortConversations();
    notifyListeners();
  }

  /// 供测试验证「一次文件传输 = 一条聊天消息」的并账路径。
  /// 走的是和真实传输结束完全一样的 [_finishSession]，不另写一份逻辑。
  @visibleForTesting
  void finishSessionForTest(TransferSession session) => _finishSession(session);

  /// 桌面提醒：窗口不在眼前时弹一条纯通知（没有按钮，到点自己收）。
  ///
  /// 刻意不点托盘闪烁：消息不是"等你决定"的事，闪到用户点开才停反而烦人。
  Future<void> _notifyDesktopMessage(IncomingMessage message) async {
    // 正在传文件时一律不弹：通知卡上有「接收」「打开目录」这类按钮，
    // 被一条纯消息顶掉就等于让用户点不到。消息已经进会话并计了未读。
    if (sessions.any((TransferSession s) => s.status.isRunning)) return;

    final DesktopWindowState state = await DesktopService.windowState();
    final NotificationSurface surface = decideIncomingSurface(state);
    if (surface == NotificationSurface.inApp) return;
    // 还有文件请求挂在通知卡上时，别用纯消息把它顶掉。
    if (incoming != null) return;
    await _desktopNotice(
      title: message.sender.alias,
      body: _messagePreview(message.text),
      mode: DesktopService.bubbleInfo,
    );
  }

  /// 桌面通知里那一行摘要：压掉换行、截断。
  String _messagePreview(String text) {
    final String flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.length <= 80) return flat;
    return '${flat.substring(0, 80)}…';
  }

  // ---------------------------------------------------------------------------
  // 接收
  // ---------------------------------------------------------------------------

  /// 收到接收请求的统一入口：网络回调和自测都走这里。
  ///
  /// 单独抽出来是为了让自测能驱动**真实**的通知分流逻辑
  /// （decideIncomingSurface + 桌面流程状态机），而不是绕过它直接调原生通道。
  void handleIncomingRequest(IncomingRequest request) {
    // 同一网段里两台设备同时发是常态。这个槽位以前是直接覆盖的：后到的
    // 请求把前一条顶掉，前一条的 Completer 永远不会 resolve，对端就一直
    // 停在"正在连接"上，这边却像什么都没发生。现在排队，一条一条问。
    _incomingQueue.add(request);
    if (incoming == null) {
      _presentIncoming(_incomingQueue.first);
    } else {
      notifyListeners();
    }
  }

  /// 把某一条请求推到用户眼前（重置这一条流程的桌面状态）。
  void _presentIncoming(IncomingRequest request) {
    incoming = request;
    // 空间读数是"这一条请求"的：换一条就清空，别把上一条的剩余空间挂上去。
    incomingFreeBytes = null;
    incomingShortfall = null;
    unawaited(_measureIncomingSpace(request));
    // 每次都是全新的一条流程：先把上一条流程的桌面状态清干净。
    _toastShown = false;
    _toastAccepted = false;
    _progressSurfaceShown = false;
    _desktopSuppressed = false;
    unawaited(_notifyDesktopIncoming(request));
    notifyListeners();
  }

  /// 接收目录还装不装得下：在弹层推开之前读一次，让"装不下"出现在用户点
  /// 接收之前，而不是写到一半才由系统报磁盘满。
  ///
  /// 文字消息不落盘，直接跳过；读不到可用空间时保持 null（不判断、不阻拦）。
  Future<void> _measureIncomingSpace(IncomingRequest request) async {
    if (request.isMessage) return;
    final String? dir = await _receiver?.receiveDirectoryPath();
    if (dir == null) return;
    final int? free = await DiskSpace.freeBytes(dir);
    final int needed =
        request.files.fold<int>(0, (int sum, TransferFile f) => sum + f.size);
    // 读数回来时可能已经换成下一条请求了（前一条被拒/被收），别覆盖。
    if (!identical(incoming, request)) return;
    incomingFreeBytes = free;
    incomingShortfall = DiskSpace.shortfall(needed: needed, free: free);
    notifyListeners();
  }

  /// 当前这条处理完了：从队列里摘掉，把下一条顶上来。
  void _settleIncoming(ReceiveDecision decision) {
    final IncomingRequest? current = incoming;
    if (current == null) return;
    current.resolve(decision);
    _incomingQueue.remove(current);
    incoming = null;
    if (_incomingQueue.isEmpty) {
      notifyListeners();
      return;
    }
    _presentIncoming(_incomingQueue.first);
  }

  /// 等待用户确认的请求条数（含当前这条）。
  int get incomingQueueLength => _incomingQueue.length;

  /// 传输结束后的桌面收尾（网络层和自测都走这里）。
  void handleTransferFinished(TransferSession session) {
    _notifyDesktopFinished(session);
  }

  void acceptIncoming({Set<String>? fileIds}) {
    final IncomingRequest? request = incoming;
    if (request == null) return;
    unawaited(DesktopService.setTrayFlashing(false));
    // 已确认接收：通知卡从「询问」推进到进度态（卡片本身不收）。
    if (_toastShown) _toastAccepted = true;
    // 入站 TOFU（2.10.0）：用户收下了这台设备的东西，就把它的证书记下来，
    // 下次同一位置换证书才有的比。只在用户点「接收」时记——被拒的那台
    // 不该进固定表。老版本报的随机串形状记不进去（_pinPeer 自己会跳过）。
    unawaited(_pinPeer(request.sender));
    _settleIncoming(ReceiveDecision.accept(fileIds: fileIds));
  }

  void rejectIncoming() {
    if (incoming == null) return;
    unawaited(DesktopService.setTrayFlashing(false));
    _toastShown = false;
    _toastAccepted = false;
    _progressSurfaceShown = false;
    _settleIncoming(const ReceiveDecision.reject());
  }

  // ---------------------------------------------------------------------------
  // 桌面集成：托盘闪烁 / 通知卡片
  // ---------------------------------------------------------------------------

  /// 收到接收请求时的桌面提醒分流（互斥，绝不重复打扰）：
  /// * 主窗口开着且是当前激活窗口 → 什么都不做，应用内弹层就是通知；
  /// * 其它（主窗口没开 / 开着但被切走）→ 托盘闪烁 + 右下角通知卡片。
  ///
  /// 常驻悬浮球与贴球气泡已整体退役，判定逻辑集中在 [decideIncomingSurface]，
  /// 这里是唯一的调用点。
  Future<void> _notifyDesktopIncoming(IncomingRequest request) async {
    final DesktopWindowState state = await DesktopService.windowState();
    final NotificationSurface surface = decideIncomingSurface(state);
    if (surface == NotificationSurface.inApp) return;

    final int total =
        request.files.fold(0, (int sum, TransferFile f) => sum + f.size);
    final String title = request.isMessage ? '收到一条消息' : '收到传输请求';
    final String body = request.isMessage
        ? '${request.sender.alias} 想给你发一条消息'
        : '${request.sender.alias} 想发送 ${request.files.length} 个文件（${Format.bytes(total)}）';
    await DesktopService.setTrayFlashing(true);
    _toastShown = true;
    await _desktopNotice(
      title: title,
      body: body,
      mode: DesktopService.bubbleAsk,
    );
  }

  // ---------------------------------------------------------------------------
  // 通知卡的"发 → 查 → 没出来就重发"闭环
  // ---------------------------------------------------------------------------

  /// 让通知卡显示一段内容。
  ///
  /// 两条硬约束，都是用户投诉过的：
  /// 1. 弹完必须**确认它真的画出来了**（visible + drawn）。以前是"发一次就
  ///    当成功"，原生层没画出来时这一次请求就悄无声息地过去了，用户得等
  ///    下一次请求才看到通知——也就是"要第二次才会出现"。
  /// 2. 改内容时如果原来那张已经不在了（超时收掉了），必须改成全新弹一张；
  ///    否则 update 是空操作，发送方取消/传输完成这类结局提示会被吞掉。
  Future<void> _desktopNotice({
    required String title,
    required String body,
    required int mode,
    bool isUpdate = false,
    String progress = '',
  }) async {
    // 常驻悬浮球退役后只有一条通道，which 固定为 toast。
    const String which = 'toast';
    if (isUpdate && await _surfaceReady(which)) {
      await DesktopService.updateToast(body, mode: mode, progress: progress);
      if (await _surfaceReady(which)) return;
      // 更新没生效（那张刚好被收走了），落到下面重新弹一张。
    }
    for (int attempt = 0; attempt < 2; attempt++) {
      await DesktopService.showToast(title, body,
          mode: mode, progress: progress);
      if (await _surfaceReady(which)) return;
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
  }

  /// 原生层确认通知卡已经真的画出来了。
  ///
  /// 只看 visible 会被"窗口在、内容空"骗过去，所以两个条件都要满足。
  Future<bool> _surfaceReady(String which) async {
    final Map<String, Object?> status = await DesktopService.surfaceStatus();
    final Object? raw = status[which];
    if (raw is! Map) return false;
    return raw['visible'] == true && raw['drawn'] == true;
  }

  /// 接收中的高频进度回调：同步刷新通知卡（200ms 节流）。
  /// 确认后的第一跳负责把进度卡创建出来。
  void _updateDesktopProgress(TransferSession session) {
    if (!_toastAccepted ||
        session.direction != TransferDirection.incoming) {
      return;
    }
    if (session.status.isFinished || _desktopSuppressed) return;
    final DateTime now = DateTime.now();
    if (_progressSurfaceShown &&
        now.difference(_lastProgressUpdate).inMilliseconds < 200) {
      return;
    }
    _lastProgressUpdate = now;
    final int percent = (session.progress * 100).round();
    final String speed = session.bytesPerSecond > 0
        ? ' · ${Format.bytes(session.bytesPerSecond)}/s'
        : '';
    final String progress = '$percent%$speed';
    if (!_progressSurfaceShown) {
      _progressSurfaceShown = true;
      unawaited(_desktopNotice(
        title: '正在接收',
        body: '${session.peerAlias} 发来的 ${session.files.length} 个文件',
        mode: DesktopService.bubbleProgress,
        progress: progress,
      ));
    } else {
      unawaited(_desktopNotice(
        title: '正在接收',
        body: '正在接收 ${session.peerAlias} 的 ${session.files.length} 个文件…',
        mode: DesktopService.bubbleProgress,
        progress: progress,
        isUpdate: true,
      ));
    }
  }

  /// 接收流程结束：完成态切"打开目录"，取消/中断态显示提示
  /// （原生层 3 秒后自动收起）。
  void _notifyDesktopFinished(TransferSession session) {
    if (session.direction != TransferDirection.incoming) return;
    // 本次流程有没有在桌面上露过面。用户全程看着主窗口就不必打扰。
    final bool surfaceActive = _toastAccepted || _toastShown;
    _toastShown = false;
    _toastAccepted = false;
    _progressSurfaceShown = false;
    if (_desktopSuppressed || !surfaceActive) return;
    if (session.status == TransferStatus.completed) {
      unawaited(_desktopNotice(
        title: '接收完成',
        body: '${session.files.length} 个文件已保存，是否打开保存目录？',
        mode: DesktopService.bubbleDone,
      ));
    } else {
      // 发送方取消（/cancel）或连接中断：在原卡上显示提示，
      // 原生层按 mode=canceled 的存活时间（3 秒）自动收起，回到原状态。
      // 原来那张卡要是已经超时收掉了，就新弹一张——不然这条提示会被吞掉。
      final String hint = session.status == TransferStatus.canceled
          ? '${session.peerAlias} 取消了发送'
          : '与 ${session.peerAlias} 的连接中断，传输未完成';
      unawaited(_desktopNotice(
        title: '传输已结束',
        body: hint,
        mode: DesktopService.bubbleCanceled,
        isUpdate: true,
      ));
    }
  }

  /// 原生层推回的事件统一入口。
  Future<void> _onDesktopEvent(String event, Map<Object?, Object?> args) async {
    switch (event) {
      case 'onWindowVisibility':
        // 窗口藏起来了就把 ticker 静音：主界面那圈雷达是无限动画，
        // 没人看还照画，空转吃掉 25~50% CPU。
        final bool visible = args['visible'] != false;
        if (visible != mainWindowVisible) {
          mainWindowVisible = visible;
          notifyListeners();
        }
        break;
      case 'onWindowRestored':
        // 用户回到主窗口：桌面提醒退场，后续进度/完成由主窗口呈现。
        _desktopSuppressed = true;
        _toastShown = false;
        _toastAccepted = false;
        break;
      case 'onWindowMaximized':
        final bool maximized = args['maximized'] == true;
        if (maximized != windowMaximized) {
          windowMaximized = maximized;
          notifyListeners();
        }
        break;
      case 'onBubbleAction':
        // 事件名沿用原生层旧值（通知卡按钮），不要再引入新名称。
        final String action = args['action']?.toString() ?? '';
        if (action == 'accept' && incoming != null) {
          _toastAccepted = true;
          _progressSurfaceShown = false;
          acceptIncoming();
        } else if (action == 'dismiss') {
          rejectIncoming();
        } else if (action == 'openFolder') {
          await _openSaveFolder();
        }
        break;
      case 'onFilesDropped':
        // 主窗口接到拖拽：路径交给状态机展开、入清单，外壳会切到发送页。
        // 原生还会给松手位置（客户区物理像素）：有坐标才可能命中"落在那台
        // 设备的行上"，没有就老实退回发送页。
        final Object? raw = args['paths'];
        if (raw is List<Object?>) {
          await addDroppedPaths(
            raw.whereType<String>().toList(),
            dropPoint: _dropPointFrom(args),
          );
        }
        break;
      case 'onToastClicked':
        // C++ 层已恢复窗口并停掉闪烁/卡片，这里同步状态即可。
        _desktopSuppressed = true;
        _toastShown = false;
        _toastAccepted = false;
        break;
    }
  }

  /// 原生拖拽回传的松手位置 → Flutter 逻辑坐标。
  ///
  /// 原生给的是**物理像素**（`DragQueryPoint` 的客户区坐标），必须除以
  /// devicePixelRatio 才能和界面上的 Offset 比较；100% 缩放下两者恰好相等，
  /// 所以在高分屏上"看起来能用、实际偏到别的行"是最容易漏测的一种。
  /// 拿不到视图（测试环境）就当作没有坐标，退回旧行为。
  Offset? _dropPointFrom(Map<Object?, Object?> args) {
    final double? x = (args['x'] as num?)?.toDouble();
    final double? y = (args['y'] as num?)?.toDouble();
    if (x == null || y == null) return null;
    final views = WidgetsBinding.instance.platformDispatcher.views;
    final double ratio = views.isEmpty
        ? 1
        : (views.first.devicePixelRatio <= 0
            ? 1
            : views.first.devicePixelRatio);
    return Offset(x / ratio, y / ratio);
  }

  /// 打开接收目录。用户没配置就用 下载/Wisp，和接收端逻辑保持一致。
  Future<void> _openSaveFolder() async {
    String? path = settings.saveDirectory;
    if (path == null || path.isEmpty || !Directory(path).existsSync()) {
      final Directory? downloads = await getDownloadsDirectory();
      path = downloads == null
          ? null
          : '${downloads.path}${Platform.pathSeparator}Wisp';
    }
    if (path == null || !Directory(path).existsSync()) return;
    await _openDirectory(path);
  }

  /// 用系统文件管理器打开一个目录。三平台各自的原生命令。
  Future<void> _openDirectory(String path) async {
    if (Platform.isWindows) {
      await Process.run('explorer.exe', <String>[path]);
    } else if (Platform.isMacOS) {
      await Process.run('open', <String>[path]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', <String>[path]);
    }
  }

  // ---------------------------------------------------------------------------
  // 历史
  // ---------------------------------------------------------------------------

  /// 打开某条历史记录对应的目录：入站用它当时的落盘目录，
  /// 出站用源文件所在目录（文件被移走就提示，不猜）。
  Future<void> openRecordFolder(TransferRecord record) async {
    String? dir;
    final String? saved = record.saveDir;
    if (saved != null && Directory(saved).existsSync()) dir = saved;
    if (dir == null) {
      final List<String> existing = record.existingPaths;
      if (existing.isNotEmpty) dir = File(existing.first).parent.path;
    }
    if (dir == null) {
      banner = '这些文件已经不在原来的位置了';
      notifyListeners();
      return;
    }
    await _openDirectory(dir);
  }

  void removeHistory(String id) {
    history.removeWhere((TransferRecord r) => r.id == id);
    unawaited(_historyService.save(history));
    notifyListeners();
  }

  void clearHistory() {
    history.clear();
    unawaited(_historyService.save(history));
    notifyListeners();
  }

  /// 手动输入 IP 连接（组播被墙时的最后手段）。
  Future<String?> connectManually(String input) async {
    final String target = input.trim();
    if (target.isEmpty) return '请输入 IP 地址';
    final RegExp ipv4 = RegExp(r'^(\d{1,3}\.){3}\d{1,3}$');
    if (!ipv4.hasMatch(target)) return 'IP 格式不正确';

    for (final String scheme in <String>['https', 'http']) {
      try {
        final HttpClient client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 2)
          ..badCertificateCallback =
              (X509Certificate c, String h, int p) => true;
        final Uri uri = Uri.parse(
            '$scheme://$target:${settings.port}${WispProtocol.infoPath}');
        final HttpClientRequest request = await client.getUrl(uri);
        final HttpClientResponse response = await request.close();
        if (response.statusCode != 200) continue;
        final String body = await response.transform(utf8.decoder).join();
        final X509Certificate? cert = response.certificate;
        client.close(force: true);
        if (body.isEmpty) continue;
        final Object? decoded = jsonDecode(body);
        final Map<String, dynamic> payload = decoded is Map<String, dynamic>
            ? <String, dynamic>{...decoded, 'protocol': scheme}
            : <String, dynamic>{'alias': target, 'protocol': scheme};
        // 手动连接同样要比对证书与声明指纹：这条路径是"组播被墙时的最后手段"，
        // 也最容易被诱导连到一台假设备上。
        if (WispTls.certMatchesClaim(cert, payload['fingerprint'] as String?) ==
            false) {
          _log('$target 出示的证书与它声明的指纹不一致，已忽略');
          continue;
        }
        final WispDevice peer = WispDevice.fromJson(payload, ip: target);
        if (!sameUsernameScope(settings.username, peer.username)) {
          // 手动连接不静默丢弃：用户是特意敲了 IP 的，得说清为什么连不上。
          return '${peer.alias} 属于其他用户（用户名不一致），已拒绝连接';
        }
        _upsertDevice(peer);
        return null;
      } catch (_) {
        continue;
      }
    }
    return '连不上 $target，请检查端口 53317 是否被拦截';
  }

  @override
  void dispose() {
    _sweepTimer?.cancel();
    _updateTimer?.cancel();
    // 关窗口前把还压在防抖窗口里的草稿落盘：结束一次进程等于结束一次打字。
    _draftFlush?.cancel();
    if (_messageDrafts.isNotEmpty) {
      unawaited(_draftService.save(_messageDrafts));
    }
    _discovery?.dispose();
    _receiver?.dispose();
    super.dispose();
  }
}
