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
///
/// 一列只有两种标题：身份名（16/600，卡 1 独占）与卡标题（14/600）。
/// 之前这四张卡分别用 16/14/12/12 四套标题，同列四套规格——「看着不协调」
/// 的第一来源不是层次不够，而是同一列里没有统一的排版节奏。
class ContactInspector extends StatelessWidget {
  const ContactInspector({
    super.key,
    required this.peerKey,
    this.onSendFiles,
    this.showHeader = false,
  });

  final String peerKey;

  /// 浮层/抽屉里给一个「发文件」出口；常驻栏里由聊天头部承担，传 null。
  final VoidCallback? onSendFiles;

  /// 常驻栏要一根 56 高的栏头，和中栏聊天头压在同一条基准线上；
  /// 抽屉/浮层自带标题，传 false。
  final bool showHeader;

  static const double _gutter = 12;
  static const double _cardPadding = 16;
  static const double _rowHeight = 40;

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

    final Widget body = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(_gutter, _gutter, _gutter, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _card(
            context,
            child: Row(
              children: <Widget>[
                DeviceAvatar(
                    kind: contact?.kind ?? device?.kind ?? DeviceKind.unknown,
                    size: 60,
                    name: contact?.alias ?? device?.alias),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(alias,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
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
                          Flexible(
                            child: Text(
                              online ? '在线 · 可直达' : '离线 · 记录仍在这里',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: _gutter),
          _infoCard(context, fingerprint, hasIdentity, device, conversation,
              contact),
          const SizedBox(height: _gutter),
          if (contact != null && contact.isTemporary) ...<Widget>[
            OutlinedButton.icon(
              onPressed: () => state.keepContact(contact.id),
              icon: const Icon(WispIcons.userPlus, size: 16),
              label: const Text('保留为联系人', style: TextStyle(fontSize: 12)),
              style: OutlinedButton.styleFrom(
                foregroundColor: WispColors.accent(context),
                side: BorderSide(color: WispColors.line(context)),
                minimumSize: const Size(0, 36),
              ),
            ),
            const SizedBox(height: _gutter),
          ],
          _trustCard(context, state, fingerprint, hasIdentity, trusted),
          const SizedBox(height: _gutter),
          _shared(context, conversation),
          if (onSendFiles != null) ...<Widget>[
            const SizedBox(height: _gutter),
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
            // 间隔 8：4 会让「给某人发文件」和「删除这段对话」两个满宽动作
            // 的命中区几乎接上，破坏性动作不该挨得这么近（WA-28）。
            const SizedBox(height: 8),
            // 破坏性动作跟卡同宽、无底色，只靠红字 + 图标；之前是 fit-content
            // 的浅底块，在等宽卡中间像一块贴纸。满宽之后它是「一列卡的收尾行」。
            SizedBox(
              width: double.infinity,
              height: _rowHeight,
              child: TextButton.icon(
                onPressed: () => _confirmDelete(context, state, alias),
                style: TextButton.styleFrom(
                  foregroundColor: WispColors.dangerOf(context),
                  backgroundColor: Colors.transparent,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: _cardPadding),
                  overlayColor: WispColors.dangerOf(context).withValues(alpha: 0.06),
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

    if (!showHeader) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _header(context),
        Expanded(child: body),
      ],
    );
  }

  /// 56 高的栏头，与中栏聊天头同一条基准线。标题左缘对齐卡内文字（12 + 16）。
  Widget _header(BuildContext context) => Container(
        height: 56,
        padding: const EdgeInsets.only(left: _gutter + _cardPadding, right: 16),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: WispColors.line(context))),
        ),
        child: Text(
          '设备详情',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.2,
            color: WispColors.secondaryText(context),
          ),
        ),
      );

  /// 设备信息：标识抬到最前、独占一行，四条短值在下右对齐。
  ///
  /// 标识原本混在键值列里，右对齐后被截成 `AAAAAAA…`，和 `1 个`、`今天`
  /// 排成一列锯齿；它又是这张卡最该读清的一项，所以单独成块。
  Widget _infoCard(
    BuildContext context,
    String fingerprint,
    bool hasIdentity,
    WispDevice? device,
    Conversation? conversation,
    Contact? contact,
  ) =>
      _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _cardTitle(context, '设备信息'),
            const SizedBox(height: 10),
            Text('稳定标识',
                style: TextStyle(
                    fontSize: 12, color: WispColors.secondaryText(context))),
            const SizedBox(height: 4),
            Text(
              hasIdentity ? _ident(fingerprint) : '无身份',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 20 / 12,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.3,
                color: WispColors.text(context),
              ),
            ),
            const SizedBox(height: 8),
            _kv(context, '当前地址',
                device?.ip ?? conversation?.peerIp ?? '—'),
            _kv(context, '曾用网络', '${contact?.knownIps.length ?? 0} 个'),
            _kv(context, '首次交互',
                contact == null ? '—' : Format.dayLabel(contact.firstSeen)),
            _kv(context, '会话状态', contact?.stateLabel ?? '未保留'),
            const SizedBox(height: _gutter),
            Text(
              '换 Wi-Fi、换网段都还是同一台设备；对方重装或重置证书后标识会变，不会自动合并。',
              style: TextStyle(
                fontSize: 12,
                height: 1.6,
                color: WispColors.secondaryText(context)
                    .withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      );

  Widget _trustCard(
    BuildContext context,
    AppState state,
    String fingerprint,
    bool hasIdentity,
    bool trusted,
  ) =>
      _card(
        context,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _cardTitle(context, '免确认接收'),
                  const SizedBox(height: 6),
                  Text(
                    hasIdentity
                        ? (trusted ? '按稳定标识自动接收' : '发来的文件仍需你同意')
                        : '匿名设备不能加入白名单',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: WispColors.secondaryText(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 读屏软件念到这颗开关时只有「开关、关闭」，听不出它管的是什么；
            // 左侧的标题只是排版上的邻居，不会被算进开关的名字里（WA-24）。
            Semantics(
              label: '免确认接收',
              child: Switch(
                value: trusted,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: hasIdentity
                    ? (bool _) => state.toggleTrusted(fingerprint)
                    : null,
              ),
            ),
          ],
        ),
      );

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
              backgroundColor: WispColors.dangerFillOf(context),
              foregroundColor: WispColors.onDangerOf(context),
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
          _cardTitle(context, '共享内容'),
          const SizedBox(height: 10),
          // 口径必须能相加：条数是消息数，后面三项是这批消息的构成。
          // 之前写「全部 3 · 图片 1 · 文件 2 · 文字 2」，3 是条数、5 是条目数，
          // 两个维度并排摆，读的人第一眼就在算 3 为什么不等于 5。
          Text(
            '${messages.length} 条消息 · 图片 $images · 文件 $files · 纯文字 $texts',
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

  Widget _cardTitle(BuildContext context, String text) => Text(
        text,
        style: TextStyle(
          fontSize: 14,
          height: 22 / 14,
          fontWeight: FontWeight.w600,
          color: WispColors.text(context),
        ),
      );

  // 卡只靠白色面 + 描边 + 一层柔影浮在导航灰上：描边给轮廓（抽屉里换成白底时
  // 仍然成立），投影给厚度（常驻栏里压在 #F7F7F7 上）。
  Widget _card(BuildContext context, {required Widget child}) => Container(
        padding: const EdgeInsets.all(_cardPadding),
        decoration: BoxDecoration(
          color: WispColors.surface(context),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WispColors.line(context)),
          boxShadow: WispColors.cardShadow(context),
        ),
        child: child,
      );

  // 四条短值行：固定 40 高、行间 1px 中性线。值右对齐但要短——长的标识
  // 已经挪出这一列，长度相近之后右缘的锯齿才会消失。
  Widget _kv(BuildContext context, String label, String value) => Container(
        height: _rowHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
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
            const SizedBox(width: 12),
            Expanded(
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

  /// 前 16 后 4，中间省略：比只留 8 位更能认出同一台设备。
  String _ident(String id) {
    if (id.length <= 24) return id.toUpperCase();
    return '${id.substring(0, 16).toUpperCase()}…'
        '${id.substring(id.length - 4).toUpperCase()}';
  }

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
