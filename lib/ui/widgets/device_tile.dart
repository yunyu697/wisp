import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_motion.dart';
import '../../core/design/wisp_icons.dart';
import '../../models/device.dart';

/// 头像：方角 10 的中性块 + 首字母，不上任何品牌色。
///
/// 形状取方角（用户选定的 A 形态），底色是叠黑 4.5% 而不是固定灰——
/// 固定灰 #F1F1F3 在会话列被选中时（底带 #EEEEEE）只差 3 个灰阶，整块会融进去；
/// 叠色在白底上 ≈#F3F3F3、在选中带上 ≈#E2E2E2，永远比底色暗一档。
/// 设备类型**不画在头像里**（12–14px 的设备图标在 1x 下认不出），
/// 改由名字后面的文字后缀「· 手机」承担，见 [DeviceKind.label]。
class DeviceAvatar extends StatelessWidget {
  const DeviceAvatar({
    super.key,
    required this.kind,
    this.size = 40,
    this.name,
  });

  final DeviceKind kind;
  final double size;

  /// 用来取首字母的名字（设备别名 / 联系人 alias）。没有就退回类型首字。
  final String? name;

  String get _initial {
    final String source =
        (name ?? '').trim().isEmpty ? kind.label : name!.trim();
    final int rune = source.runes.first;
    final String ch = String.fromCharCode(rune);
    return ch.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bool small = size < 32;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: WispColors.avatarSurface(context),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: Text(
        _initial,
        style: TextStyle(
          fontSize: (size * (small ? 0.46 : 0.42)).roundToDouble(),
          height: 1,
          fontWeight: FontWeight.w600,
          color: WispColors.avatarInk(context),
        ),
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
                child: DeviceAvatar(kind: device.kind, name: device.alias),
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
