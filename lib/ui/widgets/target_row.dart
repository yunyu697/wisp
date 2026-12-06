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
    return Material(
      // 选中只换 Ant 的 colorPrimaryBg，不加描边：描边会让人以为是输入框。
      color: selected ? WispColors.selection(context) : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(8),
        hoverColor: WispColors.hover(context),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.transparent),
          ),
          child: Row(
            children: <Widget>[
              DeviceAvatar(
                  kind: device.kind, size: 36, name: device.alias),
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
                        fontSize: 12,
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
