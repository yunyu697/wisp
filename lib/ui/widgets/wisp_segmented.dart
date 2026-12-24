import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';

/// 分段控件条目。[count] 为可选的尾部计数（如文件页「全部 12」）。
class WispSegmentItem<T> {
  const WispSegmentItem({required this.value, required this.label, this.count});

  final T value;
  final String label;
  final int? count;
}

/// Ant Segmented：灰底容器 + 选中白块，统一一套规格（8 圆角、选中项
/// 黑 6% / blur8 / dy2 软投影）。设置页三处与文件页筛选都走这里，避免
/// 圆角、阴影各写一套再漂。
class WispSegmented<T> extends StatelessWidget {
  const WispSegmented({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
  });

  final List<WispSegmentItem<T>> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: WispColors.surfaceAlt(context),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: <Widget>[
          for (final WispSegmentItem<T> item in items)
            Expanded(child: _segment(context, item)),
        ],
      ),
    );
  }

  Widget _segment(BuildContext context, WispSegmentItem<T> item) {
    final bool selected = value == item.value;
    final Color tint = selected
        ? WispColors.accent(context)
        : WispColors.secondaryText(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(item.value);
      },
      child: AnimatedContainer(
        duration: WispMotion.base,
        curve: WispMotion.enter,
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? WispColors.surface(context) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: selected
              ? <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              item.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: tint,
              ),
            ),
            if (item.count != null) ...<Widget>[
              const SizedBox(width: 4),
              Text(
                '${item.count}',
                style: TextStyle(
                  fontSize: 12,
                  color: tint.withValues(alpha: selected ? 0.9 : 0.6),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
