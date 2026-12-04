import 'package:flutter/material.dart';

import '../../core/design/app_motion.dart';

/// 单元素入场：淡入 + 6px 上浮。
///
/// 只在首次构建时跑一次；重建（选中、hover、滚动复用）不会重放，
/// 所以列表滚动不会变成「一路都在跳」。
class WispRise extends StatefulWidget {
  const WispRise({
    super.key,
    required this.child,
    this.offset = 6,
    this.duration = WispMotion.fast,
    this.delay,
  });

  final Widget child;
  final double offset;
  final Duration duration;
  final Duration? delay;

  @override
  State<WispRise> createState() => _WispRiseState();
}

class _WispRiseState extends State<WispRise>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: WispMotion.enter);

  @override
  void initState() {
    super.initState();
    if (widget.delay == null) {
      _controller.forward();
    } else {
      Future<void>.delayed(widget.delay!, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      builder: (BuildContext context, Widget? child) {
        final double t = _curve.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, widget.offset * (1 - t)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// 整页切场：淡入 + 轻微上浮，用于四栏导航之间切换。
///
/// [active] 由 true 变 true 的重建不重播；只有从「不是当前页」变成
/// 「当前页」才跑一次，因此来回点同一项不会闪。
class WispPageEntrance extends StatefulWidget {
  const WispPageEntrance({
    super.key,
    required this.active,
    required this.child,
  });

  final bool active;
  final Widget child;

  @override
  State<WispPageEntrance> createState() => _WispPageEntranceState();
}

class _WispPageEntranceState extends State<WispPageEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: WispMotion.base,
  );
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: WispMotion.enter);

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.value = 1;
  }

  @override
  void didUpdateWidget(WispPageEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      builder: (BuildContext context, Widget? child) {
        final double t = _curve.value;
        return Opacity(
          opacity: t,
          // 0.006 屏高 ≈ 5px@844，够被看见又不拖慢节奏。
          child: FractionalTranslation(
            translation: Offset(0, 0.006 * (1 - t)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
