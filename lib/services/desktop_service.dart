import 'dart:io';

import 'package:flutter/services.dart';

/// 主窗口的当前状态，用于决定通知走哪条通道。
///
/// 常驻悬浮球已退役：ballEnabled / ballExpanded / ballSnapped 三个字段
/// 仅保留签名兼容（app_state.dart 等仍在并行改造中引用），恒为 false，
/// 不参与任何通知判定。
class DesktopWindowState {
  const DesktopWindowState({
    required this.visible,
    required this.active,
    required this.ballEnabled,
    required this.ballExpanded,
    required this.ballSnapped,
  });

  /// 拿不到原生状态时的兜底值。
  ///
  /// 注意这里刻意**不**当成"用户在看着主窗口"：拿不到状态就静默不打扰，
  /// 等于把通知吞掉——用户反馈过"要第二次才会出现"，最怕的就是这种
  /// 一次被吞掉、第二次状态正常才弹出来。宁可多弹一次，也不能一声不吭。
  static const DesktopWindowState unknown = DesktopWindowState(
    visible: false,
    active: false,
    ballEnabled: false,
    ballExpanded: false,
    ballSnapped: false,
  );

  final bool visible;
  final bool active;
  // 已退役，仅保留字段兼容：常驻悬浮球整体下线后恒为 false。
  final bool ballEnabled;
  final bool ballExpanded;
  final bool ballSnapped;

  /// 主窗口开着且正被使用 —— 只有这种情况才不打扰桌面。
  bool get userIsLooking => visible && active;
}

/// 桌面能力按平台分档。测试里要能模拟"跑在 macOS 上"，所以单独抽出来，
/// 不直接读 `Platform`。
enum DesktopPlatform { windows, macos, linux, mobile }

/// 与桌面原生层通信的小通道。
///
/// 管两类事：
/// 1. 托盘（点关闭最小化到托盘、图标闪烁）；
/// 2. 桌面通知卡（右下角 toast 的询问/进度/完成三种状态）。
///
/// 常驻悬浮球与贴球询问气泡已整体退役：下面仍保留一批球/气泡方法的签名
/// 只为兼容（app_state.dart 等仍在并行改造中引用），但一律不再调用原生通道，
/// 直接空操作返回。非桌面平台没有实现，调用会被静默忽略。
class DesktopService {
  const DesktopService._();

  static const MethodChannel _channel = MethodChannel('wisp/desktop');

  /// 这些设置项背后都要原生实现，而各平台实现的并不是同一批。
  ///
  /// * Windows：自绘分层通知卡 + 托盘 + 服务守护，全都有；
  /// * macOS：菜单栏驻留 + `WispOverlay.swift` 里的 NSPanel 通知卡，
  ///   但没有托盘最小化、静默启动和 SCM 服务；
  /// * Linux：通道都没接。
  ///
  /// 设置页据此隐藏开关：**一个点了没反应的开关比没有更糟**——用户会以为
  /// 功能坏了，反复开关、然后来信反馈"没效果"。
  ///
  /// 常驻悬浮球已退役：恒返回 false（保留 getter 只为兼容仍在并行改造中的
  /// 设置页引用）。_desktopOverride 仅由测试注入，退役后不再影响本结果。
  static bool get supportsFloatingBall => false;

  /// 关窗收进托盘。macOS 关窗后是驻留菜单栏（不需要开关），
  /// Linux 没有托盘实现。
  static bool get supportsTrayMinimize =>
      _desktopOverride ?? (platform == DesktopPlatform.windows);

  /// 静默启动：原生层要能"首帧画好先不显示，等 Dart 表态"。
  static bool get supportsSilentStart =>
      _desktopOverride ?? (platform == DesktopPlatform.windows);

  /// 守护服务：Windows 服务（SCM），其它平台没有这个东西。
  static bool get supportsServiceGuard =>
      _desktopOverride ?? (platform == DesktopPlatform.windows);

  static bool? _desktopOverride;

  static DesktopPlatform? _platformOverride;

  /// 当前（或测试里模拟的）平台。开机启动等能力也按它分派，所以对外可见。
  static DesktopPlatform get platform {
    final DesktopPlatform? forced = _platformOverride;
    if (forced != null) return forced;
    if (Platform.isWindows) return DesktopPlatform.windows;
    if (Platform.isMacOS) return DesktopPlatform.macos;
    if (Platform.isLinux) return DesktopPlatform.linux;
    return DesktopPlatform.mobile;
  }

  /// 仅供测试注入平台能力（默认跟随当前平台）。
  static void debugSetDesktopCapabilities(bool? value) => _desktopOverride = value;

  /// 仅供测试模拟"跑在某个平台上"：能力门控取决于平台，而测试机只有一种。
  static void debugSetDesktopPlatform(DesktopPlatform? value) =>
      _platformOverride = value;

  /// 兼容旧名字（早期只有悬浮球这一个开关需要门控）。
  static void debugSetSupportsFloatingBall(bool? value) =>
      _desktopOverride = value;

  /// 原生层推回来的事件。AppState 启动时注册一次。
  static void Function(String event, Map<Object?, Object?> args)? _eventHandler;

  /// 点关闭按钮时是否最小化到系统托盘。
  static Future<void> setMinimizeToTray(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setMinimizeToTray', <String, bool>{'enabled': enabled});
    } on MissingPluginException {
      // noqa: SWALLOW 该平台没有实现这个能力，忽略。
    } on PlatformException {
      // noqa: SWALLOW 原生层报错不应该影响主流程。
    }
  }

  /// 启动时要不要显示主窗口（静默启动传 false）。
  ///
  /// 原生层把首帧画好之后**先不显示**，等这个调用表态——设置只有 Dart 侧知道，
  /// 原生层自己猜会先闪一下窗口再藏起来。原生侧有 1.5s 兜底：Dart 一直不说话
  /// 就照常显示，绝不会把窗口永久藏住。
  static Future<void> setStartupVisible(bool visible) async {
    try {
      await _channel.invokeMethod<void>(
          'setStartupVisible', <String, bool>{'visible': visible});
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 把主窗口显示出来并前置（托盘点击时用）。
  static Future<void> showWindow() async {
    try {
      await _channel.invokeMethod<void>('showWindow');
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 自绘标题栏：最小化主窗口。
  static Future<void> minimizeWindow() async {
    try {
      await _channel.invokeMethod<void>('windowMinimize');
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 自绘标题栏：最大化 / 还原切换。
  static Future<void> toggleMaximizeWindow() async {
    try {
      await _channel.invokeMethod<void>('windowToggleMaximize');
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 自绘标题栏：走与系统关闭按钮同一条 WM_CLOSE 路径（按设置收托盘或退出）。
  static Future<void> closeWindow() async {
    try {
      await _channel.invokeMethod<void>('windowClose');
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 自绘标题栏：把拖曳交给系统标题条循环（点住标题带拖动 / 双击最大化）。
  static Future<void> startDragWindow() async {
    try {
      await _channel.invokeMethod<void>('windowStartDrag');
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 主窗口当前是否最大化（标题栏据此切换最大化 / 还原字形）。
  static Future<bool> isWindowMaximized() async {
    try {
      return await _channel.invokeMethod<bool>('windowMaximized') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 启动一个本地安装程序（自动更新用）。
  ///
  /// Windows 必须走原生 ShellExecuteW（runas）：安装器要求管理员权限，
  /// CreateProcess 直接启动带 admin 清单的 exe 会报 ERROR_ELEVATION_REQUIRED，
  /// 而这是唯一会正常弹 UAC 的路径。
  /// 原生侧只放行 .exe，防止这个口子被用来开任意文件。
  static Future<bool> runInstaller(String path, {List<String> args = const <String>[]}) async {
    try {
      final bool? ok = await _channel.invokeMethod<bool>('runInstaller', <String, dynamic>{
        'path': path,
        'args': args.join(' '),
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 当前平台是否支持托盘等桌面能力。
  static Future<bool> isSupported() async {
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 开机启动：向原生层查**系统里**的真实状态。
  ///
  /// 返回 null 表示这个平台没有原生实现；有的话带 `supported` / `enabled`。
  /// 状态一律以系统为准：用户完全可能在系统设置里手动关掉登录项，
  /// 拿本地设置当真就会显示一个骗人的开关。
  static Future<Map<String, Object?>?> launchAtLoginStatus() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>(
              'launchAtLoginStatus');
      if (raw == null) return null;
      return raw.map((Object? k, Object? v) =>
          MapEntry<String, Object?>('$k', v));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 打开/关闭开机启动。返回 false 表示原生层没写成功（不是"没变化"）。
  static Future<bool> setLaunchAtLogin(bool enabled) async {
    try {
      final Object? ok = await _channel.invokeMethod<Object?>(
          'setLaunchAtLogin', <String, bool>{'enabled': enabled});
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 主窗口当前是否可见（可见时收到请求只弹应用内弹层，不打扰桌面）。
  ///
  /// **拿不到状态时必须返回 false**，不能返回 true。
  ///
  /// 这里的"保守处理"很容易写反：返回 true 等于告诉调用方"用户正看着主
  /// 窗口"，于是桌面通知被判定为多余而**直接吞掉**——用户看到的就是
  /// "通知要下一次才出现"。拿不到状态时宁可多弹一次桌面通知，也不要静默。
  ///
  /// （通知分流实际走的是 [windowState]，这个方法保留给"只关心可见性"
  /// 的场景，语义必须与之一致。）
  static Future<bool> isWindowVisible() async {
    try {
      return await _channel.invokeMethod<bool>('isWindowVisible') ?? false;
    } on MissingPluginException {
      return false; // 无法判断时不打扰桌面。
    } on PlatformException {
      return false;
    }
  }

  /// 通知分流需要的完整桌面状态。
  ///
  /// 只判断"可见"是不够的：窗口可见但被别的程序盖住时，用户根本看不到应用内
  /// 弹层，这时必须弹桌面通知。所以还要知道它是不是当前激活窗口。
  ///
  /// 常驻悬浮球已退役：下面三个 ball* 字段恒填 false（仅保留字段兼容），
  /// 不再从原生返回值里读，也不参与 decideIncomingSurface 的判定。
  static Future<DesktopWindowState> windowState() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('windowState');
      if (raw == null) return DesktopWindowState.unknown;
      return DesktopWindowState(
        visible: raw['visible'] == true,
        active: raw['active'] == true,
        ballEnabled: false,
        ballExpanded: false,
        ballSnapped: false,
      );
    } on MissingPluginException {
      return DesktopWindowState.unknown;
    } on PlatformException {
      return DesktopWindowState.unknown;
    }
  }

  /// 桌面通知卡窗口的可见性与矩形。自测入口用它断言"通知真的弹出来了"。
  static Future<Map<String, Object?>> debugWindows() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('debugWindows');
      if (raw == null) return <String, Object?>{};
      return raw.map((Object? k, Object? v) => MapEntry<String, Object?>('$k', v));
    } on MissingPluginException {
      return <String, Object?>{};
    } on PlatformException {
      return <String, Object?>{};
    }
  }

  /// 自测用：把主窗口隐藏/显示出来（复现托盘态收到请求的场景）。
  static Future<void> debugSetMainVisible(bool visible) async {
    try {
      await _channel.invokeMethod<void>(
          'debugSetMainVisible', <String, bool>{'visible': visible});
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 自测用：把主窗口置前（模拟用户点回主窗口）。
  static Future<void> debugFocusMain() async {
    try {
      await _channel.invokeMethod<void>('debugFocusMain');
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 自测用：把焦点挪到别的窗口（模拟主窗口开着但用户忙别的）。
  static Future<void> debugBlurMain() async {
    try {
      await _channel.invokeMethod<void>('debugBlurMain');
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 自测用：抓某个窗口（main/toast）的屏幕像素，返回 {ok, mean, dark}。
  /// mean=平均亮度，dark=接近纯黑的像素占比。原生层会同时存一张 PNG。
  static Future<Map<String, Object?>> debugCapture(String target) async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>(
              'debugCapture', <String, String>{'target': target});
      if (raw == null) return <String, Object?>{};
      return raw.map((Object? k, Object? v) => MapEntry<String, Object?>('$k', v));
    } on MissingPluginException {
      return <String, Object?>{};
    } on PlatformException {
      return <String, Object?>{};
    }
  }

  /// 自测用：悬浮球当前不透明度系数。
  ///
  /// 常驻悬浮球已退役：保留签名只为兼容，恒返回 1.0，不再调用原生通道。
  static Future<double> debugBallDim() async {
    return 1.0;
  }

  /// 托盘图标闪烁（有新传输请求时）。
  static Future<void> setTrayFlashing(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setTrayFlashing', <String, bool>{'enabled': enabled});
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 桌面通知卡的真实状态。
  ///
  /// 返回 {toast: {...}}，含 visible/active/drawn 与屏幕矩形。
  /// `drawn` 表示原生层确实把像素画上去了——只看 visible 会被"窗口在、
  /// 内容空"骗过去。贴球询问气泡与常驻悬浮球已整体退役，不再查询 bubble 键。
  static Future<Map<String, Object?>> surfaceStatus() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('surfaceStatus');
      if (raw == null) return <String, Object?>{};
      return raw.map((Object? k, Object? v) => MapEntry<String, Object?>('$k', v));
    } on MissingPluginException {
      return <String, Object?>{};
    } on PlatformException {
      return <String, Object?>{};
    }
  }

  /// 桌面右下角通知卡片。mode：0 询问接收 / 1 传输进度 / 2 传输完成。
  static Future<void> showToast(
    String title,
    String body, {
    int mode = bubbleAsk,
    String progress = '',
  }) async {
    try {
      await _channel.invokeMethod<void>('showToast', <String, dynamic>{
        'title': title,
        'body': body,
        'mode': mode,
        'progress': progress,
      });
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 更新已显示的通知卡片（进度/完成切换），并顺延存活时间。
  static Future<void> updateToast(
    String body, {
    int mode = bubbleProgress,
    String progress = '',
  }) async {
    try {
      await _channel.invokeMethod<void>('updateToast', <String, dynamic>{
        'body': body,
        'mode': mode,
        'progress': progress,
      });
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 收起通知卡片。
  static Future<void> hideToast() async {
    try {
      await _channel.invokeMethod<void>('hideToast');
    } on MissingPluginException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    } on PlatformException {
      // noqa: SWALLOW 原生通道调用：平台无实现或原生异常忽略，不打断主流程。
    }
  }

  /// 服务守护状态：0=未安装 1=已安装未运行 2=运行中。
  static Future<int> serviceStatus() async {
    try {
      final Object? status = await _channel.invokeMethod<Object?>('serviceStatus');
      return status is int ? status : 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  /// 安装并启动守护服务（会弹一次 UAC 授权）。失败（取消授权）返回 false。
  static Future<bool> installService() async {
    try {
      final Object? ok = await _channel.invokeMethod<Object?>('installService');
      return ok is bool && ok;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 重启守护服务（会弹一次 UAC 授权）。未安装或失败返回 false。
  static Future<bool> restartService() async {
    try {
      final Object? ok = await _channel.invokeMethod<Object?>('restartService');
      return ok is bool && ok;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 停止并卸载守护服务（会弹一次 UAC 授权）。失败返回 false。
  static Future<bool> uninstallService() async {
    try {
      final Object? ok =
          await _channel.invokeMethod<Object?>('uninstallService');
      return ok is bool && ok;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 显示/隐藏桌面悬浮球 —— **常驻悬浮球已退役**。
  ///
  /// 保留签名只为兼容 app_state.dart 等并行改造中的引用；函数体直接空操作，
  /// 不再调用原生通道（原生层的球窗口与通道分支已一并删除）。
  static Future<void> setFloatingBall(
    bool enabled, {
    int hoverDelayMs = 300,
    int? savedPosX,
    int? savedPosY,
    bool savedSnapped = false,
    int savedEdge = -1,
  }) async {
    // 已退役：所有参数仅作签名兼容，不再使用。
  }

  /// 有新传输请求时唤醒悬浮球 —— **常驻悬浮球已退役**，保留签名、空操作。
  static Future<void> showBallAlert() async {
    // 已退役：不再调用原生通道。
  }

  /// 通知流程结束收球 —— **常驻悬浮球已退役**，保留签名、空操作。
  static Future<void> collapseBall() async {
    // 已退役：不再调用原生通道。
  }

  /// 桌面通知卡消息的四种模式，与 C++ 层的 kCardMode* 一一对应。
  static const int bubbleAsk = 0;
  static const int bubbleProgress = 1;
  static const int bubbleDone = 2;

  /// 取消/中断提示：卡片只显示标题和正文，没有按钮与进度条，
  /// 原生层 3 秒后自动收起（ToastLifetimeMs）。
  static const int bubbleCanceled = 3;

  /// 纯通知（收到一条消息）：和 [bubbleCanceled] 是同一套渲染——没有按钮、
  /// 没有进度条、到点自己收——只是语义不同，所以单独给个名字。
  /// C++ 侧按数值判断，两个常量必须是同一个值。
  static const int bubbleInfo = 3;

  /// 在悬浮球旁边弹出气泡 —— **贴球气泡已退役**，保留签名、空操作。
  static Future<void> showBubble(
    String title,
    String body, {
    int mode = bubbleAsk,
    String progress = '',
  }) async {
    // 已退役：不再调用原生通道。
  }

  /// 更新已显示气泡 —— **贴球气泡已退役**，保留签名、空操作。
  static Future<void> updateBubble(
    String body, {
    int mode = bubbleProgress,
    String progress = '',
  }) async {
    // 已退役：不再调用原生通道。
  }

  /// 收起气泡 —— **贴球气泡已退役**，保留签名、空操作。
  static Future<void> hideBubble() async {
    // 已退役：不再调用原生通道。
  }

  /// 注册原生事件回调。事件名：
  /// * onBubbleAction — 用户在通知卡上点了按钮（沿用旧事件名），args 里有
  ///   action（accept / dismiss / openFolder）；
  /// * onFilesDropped — 文件被拖进主窗口，args['paths'] 是本地路径列表；
  /// * onToastClicked — 用户点了通知卡正文；
  /// * onWindowVisibility / onWindowRestored — 主窗口可见性与恢复。
  ///
  /// 常驻悬浮球与贴球气泡已退役：onBallClicked / onBallPosition /
  /// onBubbleTimeout 三个事件原生层不再发送。
  static void setEventHandler(void Function(String event, Map<Object?, Object?> args)? handler) {
    _eventHandler = handler;
    _channel.setMethodCallHandler(handler == null
        ? null
        : (MethodCall call) async {
            final void Function(String, Map<Object?, Object?>)? sink = _eventHandler;
            if (sink != null) {
              final Object? args = call.arguments;
              sink(
                call.method,
                args is Map<Object?, Object?> ? args : const <Object?, Object?>{},
              );
            }
          });
  }
}
