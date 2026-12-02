import 'dart:ui' show Offset, Rect;

/// 「文件拖到哪台设备上」的命中表。
///
/// 为什么不能直接用 Flutter 的 `DragTarget`：Windows 的资源管理器拖拽根本不走
/// Flutter 的手势系统——原生接的是 `WM_DROPFILES`，把路径和松手坐标直接回传
/// Dart（见 `windows/runner/flutter_window.cpp`）。拖拽会话里系统直接枚举注册过
/// `DragAcceptFiles` 的窗口，`hitTest` 根本不参与，所以 Flutter 侧的 DragTarget
/// 永远收不到这次拖拽。
///
/// 因此只能按坐标自己命中：各个列表行把"我是哪台设备 + 我的位置怎么算"登记进来，
/// 松手时**当场**取真实矩形再判断。不缓存 Rect 是有意的——列表滚动、窗口缩放、
/// 横竖屏切换都会让缓存过期，而过期的命中表会把文件发给错误的人。
class WispDropTargets {
  WispDropTargets._();

  static final Map<Object, _Zone> _zones = <Object, _Zone>{};

  /// 登记一块可投放区域。[token] 用 State 自己（或任何稳定对象），用它注销。
  /// [rect] 每次命中时才调用，必须返回当前真实位置。
  static void register(Object token, String peerKey, Rect? Function() rect) {
    _zones[token] = _Zone(peerKey: peerKey, rect: rect);
  }

  static void unregister(Object token) {
    _zones.remove(token);
  }

  /// 命中最靠里的那块（嵌套时取面积最小的），返回它的 peerKey。
  ///
  /// [point] 是 Flutter 逻辑坐标（已经除过 devicePixelRatio）。
  static String? hitTest(Offset point) {
    String? hit;
    double bestArea = double.infinity;
    for (final _Zone zone in _zones.values.toList(growable: false)) {
      final Rect? rect = zone.rect();
      if (rect == null || rect.isEmpty || !rect.contains(point)) continue;
      final double area = rect.width * rect.height;
      if (area < bestArea) {
        bestArea = area;
        hit = zone.peerKey;
      }
    }
    return hit;
  }

  /// 测试用：清空登记，避免用例之间互相污染。
  static void reset() => _zones.clear();

  /// 测试用：当前登记数量。
  static int get registeredCount => _zones.length;
}

class _Zone {
  const _Zone({required this.peerKey, required this.rect});

  final String peerKey;
  final Rect? Function() rect;
}
