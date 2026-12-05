import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/utils/format.dart';
import '../../models/contact.dart';
import '../../models/device.dart';
import '../../models/message.dart';
import '../../state/app_state.dart';
import 'device_tile.dart';

/// 三栏主场的右栏：这台设备「是谁」，以及和它有关的状态与开关。
///
/// 身份只认 fingerprint；ip / 别名 / 在线状态都只是可变属性。对方重装或
/// 重置证书后 fingerprint 会变，这里**不自动合并**，避免把 A 的文件挂到 B 名下。
class ContactInspector extends StatelessWidget {
  const ContactInspector({super.key, required this.peerKey, this.onSendFiles});

  final String peerKey;

  /// 浮层/抽屉里给一个「发文件」出口；常驻栏里由聊天头部承担，传 null。
  final VoidCallback? onSendFiles;

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final Conversation? conversation = state.conversationOf(peerKey);
    final Contact? contact = state.contactOf(peerKey);
    final WispDevice? device = _device(state, conversation);

    final String alias = contact?.alias ?? conversation?.peerAlias ?? '未知设备';
    final String fingerprint = contact?.id ?? device?.fingerprint ?? '';
    final bool hasIdentity = fingerprint.trim().isNotEmpty;
    final bool trusted = hasIdentity &&
        state.settings.trustedFingerprints.contains(fingerprint);
    final bool online = device != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _card(
            context,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    DeviceAvatar(kind: contact?.kind ?? device?.kind ?? DeviceKind.unknown, size: 60),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(alias,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -0.2,
                                  )),
                          const SizedBox(height: 5),
                          Row(
                            children: <Widget>[
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: online
                                      ? WispColors.successOf(context)
                                      : WispColors.secondaryText(context)
                                          .withValues(alpha: 0.45),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                online ? '在线 · 可直达' : '离线 · 记录仍在这里',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      fontSize: 12,
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _card(
            context,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '设备信息',
                  style: TextStyle(
                    fontSize: 14,
                    height: 22 / 14,
                    fontWeight: FontWeight.w600,
                    color: WispColors.text(context),
                  ),
                ),
                const SizedBox(height: 8),
                _kv(context, '稳定标识', hasIdentity ? _short(fingerprint) : '无身份'),
                _kv(context, '当前地址', device?.ip ?? conversation?.peerIp ?? '—'),
                _kv(context, '曾用网络', '${contact?.knownIps.length ?? 0} 个'),
                _kv(context, '首次交互',
                    contact == null ? '—' : Format.dayLabel(contact.firstSeen)),
                _kv(context, '会话状态', contact?.stateLabel ?? '未保留',
                    last: true),
                const SizedBox(height: 12),
                // 说明文字收进卡内：悬在画布上的灰色小字像调试备注，不像界面。
                Text(
                  '换 Wi-Fi、换网段都还是同一台设备；对方重装或重置证书后标识会变，不会自动合并。',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: WispColors.secondaryText(context)
                        .withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (contact != null && contact.isTemporary) ...<Widget>[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => state.keepContact(contact.id),
              icon: const Icon(WispIcons.userPlus, size: 16),
              label: const Text('保留为联系人', style: TextStyle(fontSize: 12)),
              style: OutlinedButton.styleFrom(
                foregroundColor: WispColors.accent(context),
                side: BorderSide(color: WispColors.line(context)),
              ),
            ),
          ],
          const SizedBox(height: 12),
          _card(
            context,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text('免确认接收',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 3),
                      Text(
                        hasIdentity
                            ? (trusted ? '已加入白名单 · 按稳定标识' : '这台设备发来的文件仍需你同意')
                            : '老版本或匿名设备不能被加入白名单',
                        style: TextStyle(
                          fontSize: 12,
                          color: WispColors.secondaryText(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: trusted,
                  onChanged: hasIdentity
                      ? (bool _) => state.toggleTrusted(fingerprint)
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _shared(context, conversation),
          if (onSendFiles != null) ...<Widget>[
            const SizedBox(height: 16),
            SizedBox(
              height: 36,
              child: FilledButton(
                onPressed: onSendFiles,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  '给 ${conversation?.peerAlias ?? '对方'} 发文件',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
          if (conversation != null) ...<Widget>[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              // 破坏性动作不再是一行裸红字（那是上一代的「文本链接」写法），
              // 改成软底的次级按钮：面积够点、语气仍低。
              child: TextButton.icon(
                onPressed: () => _confirmDelete(context, state, alias),
                style: TextButton.styleFrom(
                  foregroundColor: WispColors.dangerOf(context),
                  backgroundColor: WispColors.surfaceAlt(context),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 9),
                  minimumSize: const Size(0, 32),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(WispIcons.trash, size: 16),
                label: const Text(
                  '删除这段对话',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AppState state,
    String alias,
  ) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('删除这段对话？'),
        content: Text('会删掉和 $alias 的全部聊天记录，不影响任何文件。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: WispColors.dangerOf(context),
              foregroundColor: Colors.white,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    state.deleteConversation(peerKey);
    if (context.mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Widget _shared(BuildContext context, Conversation? conversation) {
    final List<ChatMessage> messages = conversation?.messages ?? <ChatMessage>[];
    int texts = 0;
    int images = 0;
    int files = 0;
    final List<ChatAttachment> previews = <ChatAttachment>[];
    for (final ChatMessage message in messages) {
      if (message.hasAttachments) {
        for (final ChatAttachment attachment in message.attachments) {
          if (attachment.isImage) {
            images += 1;
            if (attachment.hasPath && previews.length < 4) previews.add(attachment);
          } else {
            files += 1;
          }
        }
      } else if (message.text.trim().isNotEmpty) {
        texts += 1;
      }
    }
    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text('共享内容',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
          const SizedBox(height: 8),
          Text(
            '全部 ${messages.length} · 图片 $images · 文件 $files · 文字 $texts',
            style: TextStyle(
                fontSize: 12, color: WispColors.secondaryText(context)),
          ),
          if (previews.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                for (final ChatAttachment attachment in previews)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      width: 42,
                      height: 42,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: WispColors.surfaceAlt(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: File(attachment.path).existsSync()
                          ? Image.file(File(attachment.path),
                              cacheWidth: 128,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Icon(
                                    WispIcons.image,
                                    size: 18,
                                    color: WispColors.secondaryText(context),
                                  ))
                          : Icon(WispIcons.image,
                              size: 18,
                              color: WispColors.secondaryText(context)),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // 卡只靠白色面 + 一层柔影浮在浅灰画布上，不再叠 1px 描边；
  // 同时把圆角从 14 收到 16，视觉上更「一体」。
  Widget _card(BuildContext context, {required Widget child}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: WispColors.surface(context),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WispColors.line(context)),
          boxShadow: WispColors.cardShadow(context),
        ),
        child: child,
      );

  // 逐行发丝线回来了，但只画在信息卡内部、且用 1px 中性线：
  // 四行键值没有横向基准时，标签和数值各飘各的，卡面读起来是一块白。
  Widget _kv(
    BuildContext context,
    String label,
    String value, {
    bool last = false,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          border: last
              ? null
              : Border(
                  bottom: BorderSide(
                    color: WispColors.line(context).withValues(alpha: 0.8),
                  ),
                ),
        ),
        child: Row(
          children: <Widget>[
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: WispColors.secondaryText(context))),
            const Spacer(),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color: WispColors.text(context),
                ),
              ),
            ),
          ],
        ),
      );

  String _short(String id) =>
      id.length <= 8 ? id.toUpperCase() : '${id.substring(0, 8).toUpperCase()}…';

  WispDevice? _device(AppState state, Conversation? conversation) {
    for (final WispDevice device in state.devices) {
      if (device.key == peerKey) return device;
    }
    if (conversation == null) return null;
    for (final WispDevice device in state.devices) {
      if (device.ip == conversation.peerIp) return device;
    }
    return null;
  }
}
