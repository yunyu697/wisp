import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';
import '../../models/device.dart';
import 'device_tile.dart';

/// 全应用统一的设备目标行：52 高、36 头像、两行文字。
///
/// 「新消息」选择器与发送弹层共用同一份结构，避免两套目标列表各自长歪。
class TargetRow extends StatelessWidget {
  const TargetRow({
    super.key,
    required this.device,
    required this.onTap,
    this.trailing,
    this.selected = false,
    this.onLongPress,
  });

  final WispDevice device;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool selected;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final Color accent = WispColors.accent(context);
    return Material(
      color: selected ? accent.withValues(alpha: 0.07) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(10),
        hoverColor: WispColors.surfaceAlt(context),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.28)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: <Widget>[
              DeviceAvatar(kind: device.kind, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      device.alias,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: WispColors.text(context),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${device.modelLabel} · ${device.ip}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: WispColors.secondaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
