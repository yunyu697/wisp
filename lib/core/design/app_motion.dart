import 'package:flutter/animation.dart';

/// 动效令牌 —— Ant Design 的 motion 口径。
///
/// `antd/es/theme/themes/seed.js`：motionUnit 0.1，于是
/// motionDurationFast 0.1s / mid 0.2s / slow 0.3s；曲线是
/// `cubic-bezier(0.215, 0.61, 0.355, 1)`（ease-out）与
/// `cubic-bezier(0.645, 0.045, 0.355, 1)`（ease-in-out）。
/// 没有回弹曲线：Ant 的控件不做 overshoot，那属于旧视觉层。
class WispMotion {
  const WispMotion._();

  /// motionDurationFast
  static const Duration instant = Duration(milliseconds: 100);

  /// motionDurationMid
  static const Duration fast = Duration(milliseconds: 200);

  /// motionDurationSlow
  static const Duration base = Duration(milliseconds: 300);

  /// 页面/侧栏这类大块位移，比 slow 再长一点，仍在 0.4s 内。
  static const Duration slow = Duration(milliseconds: 400);

  static const Duration page = Duration(milliseconds: 300);

  static const Curve enter = Cubic(0.215, 0.61, 0.355, 1);
  static const Curve exit = Cubic(0.645, 0.045, 0.355, 1);

  /// Ant 没有回弹，emphasis 保留名字但收敛为 ease-out，避免调用点改不到。
  static const Curve emphasis = Cubic(0.215, 0.61, 0.355, 1);

  /// 列表逐项入场：Ant 的列表没有 stagger，这里压到 20ms 且上限 6 项，
  /// 只做层次提示，不做表演。
  static Duration staggerDelay(int index) =>
      Duration(milliseconds: 20 * (index > 6 ? 6 : index));
}
