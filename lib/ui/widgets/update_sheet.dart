import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/release_notes.dart';
import '../../core/utils/external.dart';
import '../../services/update_installer.dart';
import '../../services/update_service.dart';

/// 「检查更新」弹层：打开即发起检查，无论成败都留一个下载出口
/// （一个「下载源」下拉 + 「打开下载页」，镜像不再铺成常驻链接）。
///
/// 发现新版本时提供三个动作：
/// · 一键更新 —— 下载安装包并自动完成安装（Windows 静默装完自动起新版；
///   macOS 挂载 dmg 拷进 /Applications）；
/// · 仅下载 —— 只把安装包下到本地，完成后提示安装方式；
/// · 打开下载页 —— 跳 GitHub Release 页面自己挑。
///
/// 下拉里每条线路都带实测延迟（[WispSourceProbe] 并行测一次，只量首包），
/// 让"选哪个镜像"不用靠猜。测速不影响校验：下载完仍然逐字节比 sha256。
///
/// [checkOverride] 供测试注入：null 走真实网络检查。
/// [onChecked] 在一次检查结束后回调（无论成败），
/// 用于刷新自动检查的时间戳，避免刚手动查完又被自动检查重复请求。
class UpdateSheet extends StatefulWidget {
  const UpdateSheet({
    super.key,
    this.checkOverride,
    this.onChecked,
    this.pendingOverride,
    this.showDesktopShortcut,
    this.speeds,
    String? currentVersion,
  }) : currentVersion = currentVersion ?? WispReleaseNotes.currentVersion;

  final Future<WispUpdateInfo?> Function()? checkOverride;
  final VoidCallback? onChecked;

  /// 注入各线路的测速结论（测试与基准图用）。非空时不再真的发探测请求——
  /// 否则同一张基准图会因为本机网络时快时慢而每跑一次变一次。
  final Map<String?, WispSourceSpeed>? speeds;

  /// 供测试注入「已下好的包」：真实实现要查磁盘与本地记录，测试里塞具体值
  /// 才能验证按钮形态，不必真的落一个安装包。
  final WispPendingApk? pendingOverride;

  /// 「当前 vX.Y.Z」里显示的版本。生产环境用真实版本；
  /// 测试传固定值，否则每发一版都要重画 golden（差几十像素，纯噪音）。
  final String currentVersion;

  /// 显式锁定是否显示桌面快捷方式勾选。null 时只在 Windows 显示——
  /// 其他平台的一键更新不走 Inno，这个开关没有意义。
  /// golden 测试传 true，避免同一张基准图随 CI 操作系统变形。
  final bool? showDesktopShortcut;

  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

enum _Phase { idle, downloading, installing, done, failed }

class _UpdateSheetState extends State<UpdateSheet> {
  late Future<WispUpdateInfo?> _future;

  _Phase _phase = _Phase.idle;
  double? _progress; // null = 总长未知，进度条转圈
  String _resultText = '';

  /// 用户在「下载源」下拉里选中的线路。默认官方直连。
  WispUpdateSourceOption _source = WispUpdateSource.downloadOptions.first;

  /// 各线路的测速结论，键是镜像前缀（官方源为 null）。
  /// 没有结论时按「测速中」显示，不拿 0 ms 或空白糊弄。
  Map<String?, WispSourceSpeed> _speeds = const <String?, WispSourceSpeed>{};

  /// 是否正在重测（只影响按钮形态，不影响已显示的旧数字）。
  bool _measuring = false;

  /// 「仅下载」下好的安装包路径——非空时才在结果区给出「安装」按钮。
  String? _downloadedPath;

  /// 已经下好但还没装成的包（本地持久化）。有它时，「一键更新」的位置
  /// 改成「继续安装 vX」——用户上次点取消、安装页被打断，也能从这里接着装。
  WispPendingApk? _pending;

  /// 最近一次检查拿到的清单，用来给下好的包记版本号与校验值。
  WispUpdateInfo? _latest;

  /// Windows 静默更新不显示 Inno 的任务页，这里单独给一个可选项。
  /// 默认勾选：升级自 2.4.0 的用户大多正是缺这个快捷方式。
  bool _desktopShortcut = true;

  @override
  void initState() {
    super.initState();
    _future = _check();
    final WispPendingApk? injected = widget.pendingOverride;
    if (injected != null) {
      _pending = injected;
    } else {
      unawaited(_loadPending());
    }
    final Map<String?, WispSourceSpeed>? injectedSpeeds = widget.speeds;
    if (injectedSpeeds != null) {
      _speeds = injectedSpeeds;
    } else {
      // 缓存还新鲜就直接显示旧数字，同时静默重测一次：用户看到的是数字，
      // 不是"测速中"三个字，网络没变时也不会白等一次。
      _speeds = WispSourceProbe.last;
      unawaited(_measureSpeeds(force: !WispSourceProbe.isFresh));
    }
  }

  /// 测一遍所有线路；结果按前缀并进 [_speeds]。
  Future<void> _measureSpeeds({bool force = false}) async {
    if (widget.speeds != null) return;
    setState(() => _measuring = true);
    final Map<String?, WispSourceSpeed> measured =
        await WispSourceProbe.measure(force: force);
    if (!mounted) return;
    setState(() {
      _speeds = measured;
      _measuring = false;
    });
  }

  /// 某条线路的结论；没测到就是「测速中」，不冒充 0 ms。
  WispSourceSpeed _speedOf(WispUpdateSourceOption option) =>
      _speeds[option.prefix] ?? WispSourceSpeed.pending(option.prefix);

  Future<void> _loadPending() async {
    final WispPendingApk? apk = await WispUpdateInstaller.pendingApk();
    if (!mounted) return;
    setState(() => _pending = apk);
  }

  Future<WispUpdateInfo?> _check() async {
    try {
      final WispUpdateInfo? info =
          await widget.checkOverride?.call() ?? await WispUpdateService.check();
      _latest = info;
      return info;
    } finally {
      widget.onChecked?.call();
    }
  }

  void _retry() => setState(() => _future = _check());

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 2),
              child: Text(
                '检查更新',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '当前 v${widget.currentVersion}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: FutureBuilder<WispUpdateInfo?>(
                  future: _future,
                  builder: (BuildContext context,
                      AsyncSnapshot<WispUpdateInfo?> snapshot) {
                    final Widget status = _statusBlock(context, snapshot);
                    final WispUpdateInfo? info = snapshot.data;
                    final bool newer = info != null &&
                        WispUpdateService.isNewer(
                            info.latestVersion, widget.currentVersion);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        status,
                        const SizedBox(height: 6),
                        _downloadSourceBlock(context),
                        if (newer) ...<Widget>[
                          const SizedBox(height: 6),
                          _actionArea(context),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 检查状态区：加载 / 已是最新 / 发现新版本 / 失败（带重试）。
  Widget _statusBlock(BuildContext context, AsyncSnapshot<WispUpdateInfo?> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            SizedBox(width: 10),
            Text('正在检查更新…'),
          ],
        ),
      );
    }

    final WispUpdateInfo? info = snapshot.data;
    if (info == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: <Widget>[
            Icon(WispIcons.cloudSlash,
                size: 18, color: WispColors.warningOf(context)),
            const SizedBox(width: 8),
            const Expanded(child: Text('连不上更新源，检查网络后重试')),
            TextButton(onPressed: _retry, child: const Text('重试')),
          ],
        ),
      );
    }

    final bool newer =
        WispUpdateService.isNewer(info.latestVersion, widget.currentVersion);
    if (!newer) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: <Widget>[
            Icon(WispIcons.checkCircle,
                size: 18, color: WispColors.successOf(context)),
            const SizedBox(width: 8),
            Expanded(child: Text('已是最新版本（v${info.latestVersion}）')),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: WispColors.teal,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'v${info.latestVersion}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: WispColors.onBrand,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '发现新版本',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: WispColors.teal,
                ),
              ),
            ],
          ),
          if (info.notes != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              info.notes!,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 三按钮动作区：一键更新 / 仅下载 / 打开下载页
  // ---------------------------------------------------------------------------

  Widget _actionArea(BuildContext context) {
    switch (_phase) {
      case _Phase.downloading:
        return _progressBlock(
          context,
          determinate: _progress,
          label: _progress == null
              ? '正在下载安装包…'
              : '正在下载安装包… ${(_progress! * 100).toStringAsFixed(0)}%',
        );
      case _Phase.installing:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
              SizedBox(width: 10),
              Text('下载完成，正在安装…'),
            ],
          ),
        );
      case _Phase.done:
      case _Phase.failed:
        final bool failed = _phase == _Phase.failed;
        // 「仅下载」下完之后：文件就在下载目录里，这里直接给出安装入口。
        // Android 也算「能装」——虽然最终要用户确认安装页，但我们可以
        // 直接拉起系统安装界面，不该让用户自己去下载目录翻 apk。
        final String? pending = failed ? null : _downloadedPath;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: WispUpdateResultCard(
            failed: failed,
            message: _resultText,
            onInstall: pending != null && WispUpdateInstaller.supportsInstall
                ? () => _install(pending, restart: true)
                : null,
            onDismiss: () => setState(() {
              _phase = _Phase.idle;
              _downloadedPath = null;
            }),
          ),
        );
      case _Phase.idle:
        final bool auto = WispUpdateInstaller.supportsAutoInstall;
        // 已经下好一个比当前新的包：直接给"接着装"，不再让用户等一遍下载。
        final WispPendingApk? ready = _pending;
        final bool hasReady = ready != null &&
            ready.version.isNotEmpty &&
            WispUpdateService.isNewer(ready.version, widget.currentVersion);
        return Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (hasReady) ...<Widget>[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => _install(ready.path, restart: auto),
                    child: Text(
                      '继续安装 v${ready.version}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '上次下载的安装包还在（${WispUpdateInstaller.describeArtifact(ready.path)}），'
                  '不用重新下载。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
              ],
              if (widget.showDesktopShortcut ?? Platform.isWindows) ...<Widget>[
                InkWell(
                  onTap: () =>
                      setState(() => _desktopShortcut = !_desktopShortcut),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: Checkbox(
                          value: _desktopShortcut,
                          onChanged: (bool? value) => setState(
                            () => _desktopShortcut = value ?? false,
                          ),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '安装后在桌面创建快捷方式',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Row(
                children: <Widget>[
                  if (auto && !hasReady) ...<Widget>[
                    // 不给按钮配图标：两等分的宽度里 icon 会把文字挤成省略号。
                    Expanded(
                      child: FilledButton(
                        onPressed: _autoUpdate,
                        child: const Text('一键更新', overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _downloadOnly,
                      child: Text(
                        hasReady ? '重新下载' : '仅下载',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
    }
  }

  /// 下载源一行：一个下拉（每条线路带实测延迟）+ 一个出口。
  ///
  /// 这是弹层里唯一的下载入口区：检查失败、已是最新时也在。镜像不再铺成
  /// 一列常驻链接——那列东西既占地方，又让人以为每条都要点一遍；选中的
  /// 线路同时决定「一键更新 / 仅下载 / 打开下载页」走哪条。
  ///
  /// 默认官方直连。选了镜像也会在它失败后自动退回官方源重试——镜像站
  /// 随时可能挂，让用户回来重选一遍纯属折腾。
  Widget _downloadSourceBlock(BuildContext context) {
    final bool anyBad =
        _speeds.values.any((WispSourceSpeed speed) => !speed.isOk);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(WispIcons.path,
                size: 16, color: WispColors.secondaryText(context)),
            const SizedBox(width: 6),
            Text('下载源', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<WispUpdateSourceOption>(
                  value: _source,
                  isDense: true,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(8),
                  style: Theme.of(context).textTheme.bodyMedium,
                  items: <DropdownMenuItem<WispUpdateSourceOption>>[
                    for (final WispUpdateSourceOption option
                        in WispUpdateSource.downloadOptions)
                      DropdownMenuItem<WispUpdateSourceOption>(
                        value: option,
                        child: _sourceItem(context, option),
                      ),
                  ],
                  // 收起态也带数字：用户不用为了看延迟先把列表打开。
                  // 名字优先截断——「官方源（推荐）」截成「官方源（推…」还能认，
                  // 数字截一半就成了错信息。
                  selectedItemBuilder: (BuildContext context) => <Widget>[
                    for (final WispUpdateSourceOption option
                        in WispUpdateSource.downloadOptions)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _sourceItem(context, option),
                      ),
                  ],
                  onChanged: (WispUpdateSourceOption? picked) {
                    if (picked == null || picked == _source) return;
                    setState(() => _source = picked);
                  },
                ),
              ),
            ),
            const SizedBox(width: 4),
            TextButton(
              onPressed: _openReleasePage,
              child: const Text('下载页', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Text(
                '镜像站是第三方加速服务，只代理下载地址（能看到请求来源 IP）；'
                '延迟只量首包，不代表下载速度。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            // 注入结论时不给「重测」：那种情况下本来就发不出真实请求，
            // 给了按钮只会点了没反应。
            if (!_measuring && anyBad && widget.speeds == null)
              TextButton(
                onPressed: () => _measureSpeeds(force: true),
                child: const Text('重测'),
              )
            else if (_measuring)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 2),
                child: Text('测速中…',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
          ],
        ),
      ],
    );
  }

  /// 下拉里的一条：名字 + 这一条线路的实测延迟。
  ///
  /// 延迟用等宽对齐的右列，未测通的不写 0 ms——「超时」「连不上」是结论，
  /// 不是"很快"。
  Widget _sourceItem(BuildContext context, WispUpdateSourceOption option) {
    final WispSourceSpeed speed = _speedOf(option);
    final bool bad =
        !speed.isOk && speed.verdict != WispSpeedVerdict.pending;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(
          child: Text(option.label, overflow: TextOverflow.ellipsis, maxLines: 1),
        ),
        const SizedBox(width: 10),
        Text(
          speed.label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: bad
                    ? WispColors.warningOf(context)
                    : WispColors.secondaryText(context),
              ),
        ),
      ],
    );
  }

  Widget _progressBlock(BuildContext context,
      {required double? determinate, required String label}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
            ],
          ),
          const SizedBox(height: 10),
          if (determinate != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: determinate.clamp(0.0, 1.0),
                minHeight: 6,
              ),
            )
          else
            const LinearProgressIndicator(minHeight: 6),
        ],
      ),
    );
  }

  /// 按当前选中的下载源下载；进度实时刷进 [_progress]。
  /// 失败时把 [_phase] 置为 failed 并返回 null。
  ///
  /// [verified] 为 true 时要求清单提供 sha256 并逐字节比对（一键更新必须走这条）；
  /// 「仅下载」放宽到"有校验值就比、没有就下"，用户自己决定装不装。
  /// [toUserDir] 为 true 时落到用户的默认下载目录（仅下载），否则落临时目录。
  Future<String?> _runDownload({
    required bool verified,
    required bool toUserDir,
  }) async {
    setState(() {
      _phase = _Phase.downloading;
      _progress = null;
    });
    try {
      final Directory dir = toUserDir
          ? await WispUpdateInstaller.userDownloadDir()
          : await WispUpdateInstaller.updateCacheDir();
      final String path = await WispUpdateInstaller.download(
        requireVerified: verified,
        source: _source,
        targetDir: dir,
        onProgress: (int received, int total) {
          if (!mounted) return;
          setState(() {
            _progress = total > 0 ? received / total : null;
          });
        },
      );
      // 下好就记下位置：装不装得成是下一件事，入口先留着。
      // 「仅下载」的包在用户下载目录，一键更新的包在应用支持目录，
      // 两种都能在下次打开时接着装。
      final WispPendingApk apk = WispPendingApk(
        path: path,
        version: _latest?.latestVersion ?? '',
        size: await File(path).length(),
        sha256: _latest?.expectedSha256 ?? '',
        downloadedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      await WispUpdateInstaller.rememberPendingApk(apk);
      if (mounted) setState(() => _pending = apk);
      return path;
    } catch (e) {
      if (!mounted) return null;
      setState(() {
        _phase = _Phase.failed;
        _resultText = '下载失败：$e';
      });
      return null;
    }
  }

  /// 一键更新：下载 + 自动安装 + 自动重启。
  Future<void> _autoUpdate() async {
    final String? path = await _runDownload(verified: true, toUserDir: false);
    if (path == null || !mounted) return;
    await _install(path);
  }

  /// 装一个已经下好的安装包。[restart] 为 true 时装完自动重启（macOS 需要
  /// 自己拉起新版；Windows 由安装器的静默启动项负责，restartPath 为 null）。
  Future<void> _install(String path, {bool restart = true}) async {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.installing;
      _downloadedPath = null;
    });
    UpdateInstallOutcome outcome;
    try {
      outcome = await WispUpdateInstaller.install(
        path,
        createDesktopShortcut:
            (widget.showDesktopShortcut ?? Platform.isWindows)
                ? _desktopShortcut
                : null,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _resultText = '安装失败：$e';
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _phase = outcome.ok ? _Phase.done : _Phase.failed;
      _resultText = outcome.message;
    });
    // 装成功了才清记录。Android 上"拉起安装页"也算 ok——真正装没装得等
    // 应用重启后版本号变没变，所以这里不清：留着入口，用户下次进来还能再点。
    if (outcome.ok && !Platform.isAndroid) {
      await WispUpdateInstaller.clearPendingApk();
      if (mounted) setState(() => _pending = null);
    }
    // 留一点时间让用户看清"正在重启"，否则窗口突然消失像是崩了。
    final String? restartTo = outcome.restartPath;
    if (restart && outcome.ok && restartTo != null) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (!mounted) return;
      await WispUpdateInstaller.restartInto(restartTo);
    }
  }

  /// 仅下载：下到用户的下载目录，下完在结果区给出「安装」按钮。
  Future<void> _downloadOnly() async {
    final String? path = await _runDownload(verified: false, toUserDir: true);
    if (path == null || !mounted) return;
    final String where = WispUpdateInstaller.describeArtifact(path);
    setState(() {
      _phase = _Phase.done;
      _downloadedPath = path;
      _resultText = WispUpdateInstaller.supportsInstall
          ? '安装包已保存到 $where，可以直接点「安装」。'
          : '安装包已保存到 $where，请手动安装。';
    });
  }

  /// 打开下载页：按当前选中的线路打开 Release 页面。
  ///
  /// 选了镜像就用镜像前缀包一层——用户在「下载源」里选了哪条，就说明他想
  /// 走哪条；页面本身打不开时仍然退回官方地址，别把人堵死。
  Future<void> _openReleasePage() async {
    final bool official = _source.isOfficial;
    ExternalOpenResult result =
        await openExternal(_source.apply(WispUpdateSource.releasePageUrl));
    if (!result.opened && !official) {
      result = await openExternal(WispUpdateSource.releasePageUrl);
    }
    if (!mounted) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (!result.opened) {
      messenger.showSnackBar(SnackBar(
        content: Text(result.message ?? '没能打开下载页面'),
        duration: const Duration(seconds: 6),
      ));
      return;
    }
    if (!official) {
      messenger.showSnackBar(const SnackBar(
        content: Text('已用加速镜像打开下载页（第三方服务，仅代理下载地址）'),
      ));
    }
  }
}

/// 下载/安装结束后的结果块：一行结论 + 可选「安装」按钮。
///
/// 单独拆成 public widget 是为了能被直接测试——「仅下载完成之后必须能给
/// 一键安装」是用户明确提过的诉求，而触发它需要走完整条下载链路
/// （widget 测试里 HttpClient 会被拦截，跑不成真下载）。
class WispUpdateResultCard extends StatelessWidget {
  const WispUpdateResultCard({
    super.key,
    required this.failed,
    required this.message,
    required this.onDismiss,
    this.onInstall,
  });

  final bool failed;
  final String message;

  /// 非空时显示「安装」按钮（安装包已下好、且该平台支持自动安装）。
  final VoidCallback? onInstall;

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              failed
                  ? WispIcons.warningCircle
                  : WispIcons.checkCircle,
              size: 18,
              color: failed ? WispColors.warningOf(context) : WispColors.successOf(context),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            if (onInstall != null) ...<Widget>[
              FilledButton(onPressed: onInstall, child: const Text('安装')),
              const SizedBox(width: 8),
            ],
            TextButton(
              onPressed: onDismiss,
              child: Text(failed ? '重试' : '关闭提示'),
            ),
          ],
        ),
      ],
    );
  }
}
