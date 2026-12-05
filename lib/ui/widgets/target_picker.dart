import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/design/wisp_tokens.dart';
import '../../models/device.dart';
import '../../state/app_state.dart';
import 'device_sheets.dart';
import 'target_row.dart';

/// 全应用唯一的「选一台设备」入口。
///
/// 发送页和会话页的「新消息」都走这里，避免两套列表各自长歪（A-10）：
/// 行高 52、头像 36、在线状态点、底部固定「手动输入 IP 连接」。
Future<WispDevice?> showTargetPicker(
  BuildContext context,
  AppState state, {
  String title = '选择设备',
  String confirmLabel = '选择',
  bool dismissOnPick = true,
}) {
  return showModalBottomSheet<WispDevice>(
    context: context,
    backgroundColor: WispColors.surface(context),
    constraints: const BoxConstraints(maxWidth: 560),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(WispMetrics.radiusSheet),
    ),
    builder: (BuildContext sheetContext) => _TargetPickerSheet(
      state: state,
      title: title,
      confirmLabel: confirmLabel,
      dismissOnPick: dismissOnPick,
    ),
  );
}

class _TargetPickerSheet extends StatelessWidget {
  const _TargetPickerSheet({
    required this.state,
    required this.title,
    required this.confirmLabel,
    required this.dismissOnPick,
  });

  final AppState state;
  final String title;
  final String confirmLabel;
  final bool dismissOnPick;

  @override
  Widget build(BuildContext context) {
    final List<WispDevice> devices = state.devices;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                      color: WispColors.text(context),
                    ),
                  ),
                ),
                Text(
                  devices.isEmpty ? '附近没有设备' : '${devices.length} 台在线',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (devices.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Column(
                  children: <Widget>[
                    Text(
                      '附近暂时没有设备。\n确认双方在同一网络、都开着 Wisp，\n或者直接输入对方 IP 连接。',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.6),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  itemCount: devices.length,
                  separatorBuilder: (BuildContext c, int i) =>
                      const SizedBox(height: 2),
                  itemBuilder: (BuildContext context, int index) {
                    final WispDevice device = devices[index];
                    return TargetRow(
                      device: device,
                      onTap: () {
                        if (dismissOnPick) Navigator.of(context).pop(device);
                      },
                      onLongPress: () => showDeviceSheet(context, state, device),
                      trailing: Text(
                        confirmLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: WispColors.accent(context),
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: OutlinedButton.icon(
                onPressed: () => showManualConnect(context, state),
                icon: const Icon(WispIcons.link, size: 16),
                label: const Text('手动输入 IP 连接'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: WispColors.text(context),
                  side: BorderSide(color: WispColors.line(context)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(WispMetrics.radiusControl),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
