import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';
import '../../core/design/wisp_icons.dart';
import '../../models/device.dart';

/// 设备图标：Ant Avatar 的线性形态——中性底 + 1px 描边 + 类型图标。
///
/// 不再按类型上彩色：一屏五六个彩色软底方块会把注意力撕碎，
/// 类型信息交给标题下方的「手机 / 桌面设备 / 网页端」文案。
class DeviceAvatar extends StatelessWidget {
  const DeviceAvatar({super.key, required this.kind, this.size = 40});

  final DeviceKind kind;
  final double size;

  IconData get _icon {
    switch (kind) {
      case DeviceKind.mobile:
        return WispIcons.deviceMobile;
      case DeviceKind.desktop:
        return WispIcons.laptop;
      case DeviceKind.web:
        return WispIcons.globe;
      case DeviceKind.headless:
        return WispIcons.terminal;
      case DeviceKind.server:
        return WispIcons.hardDrives;
      case DeviceKind.unknown:
        return WispIcons.devices;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: WispColors.accentSoft(context),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        _icon,
        color: WispColors.accent(context),
        size: (size * 0.45).roundToDouble(),
      ),
    );
  }
}

/// 设备行：点击进入详情/发送，长按收藏。
class DeviceTile extends StatelessWidget {
  const DeviceTile({
    super.key,
    required this.device,
    required this.onTap,
    this.onLongPress,
    this.trailing,
  });

  final WispDevice device;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: WispColors.surface(context),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        // 桌面右键等价于长按：鼠标用户不该被迫学长按。
        onSecondaryTap: onLongPress,
        borderRadius: BorderRadius.circular(8),
        splashColor: WispColors.teal.withValues(alpha: 0.06),
        highlightColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: WispColors.line(context)),
          ),
          child: Row(
            children: <Widget>[
              Hero(
                tag: 'device-${device.key}',
                child: DeviceAvatar(kind: device.kind),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      device.alias,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${device.modelLabel} · ${device.ip}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing ??
                  AnimatedOpacity(
                    opacity: 1,
                    duration: WispMotion.fast,
                    child: Icon(
                      WispIcons.caretRight,
                      color: WispColors.secondaryText(context),
                      size: 18,
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
