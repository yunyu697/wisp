import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/wisp_icons.dart';
import '../../core/utils/format.dart';
import '../../core/utils/pickers.dart';
import '../../models/device.dart';
import '../../models/transfer.dart';
import '../../state/app_state.dart';
import '../flows/send_flow.dart';
import '../widgets/device_sheets.dart';
import '../widgets/target_row.dart';
import '../widgets/transfer_banner.dart';
import '../widgets/wisp_card.dart';
import '../widgets/workspace.dart';

/// 发送弹层：内容与目标在同一张 560 宽的卡里选完。
///
/// 不再是全屏路由页，也不再维护第二套设备选择器：目标行与「新消息」共用
/// 52 高的 [TargetRow]。外部由 [HomeShell] 用透明 barrier 打开。
class SendPage extends StatefulWidget {
  const SendPage({super.key});

  @override
  State<SendPage> createState() => _SendPageState();
}

class _SendPageState extends State<SendPage> {
  String? _targetKey;
  bool _picking = false;

  /// 历史里"再次发送"会把对端 IP 放进 state：对方还在线就顺手选中，
  /// 不在线就什么都不做，让用户自己挑。消费一次即清空，避免影响后续操作。
  void _applyPreferredPeer(AppState state) {
    final String? ip = state.preferredPeerIp;
    if (ip == null) return;
    state.preferredPeerIp = null;
    final WispDevice? match = state.devices
        .cast<WispDevice?>()
        .firstWhere((WispDevice? d) => d?.ip == ip, orElse: () => null);
    if (match == null || match.key == _targetKey) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _targetKey = match.key);
    });
  }

  Future<void> _pick(Future<List<TransferFile>> Function() task, AppState state) async {
    setState(() => _picking = true);
    try {
      final List<TransferFile> files = await task();
      if (files.isNotEmpty) state.addFiles(files);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pickText(AppState state) async {
    final String? text = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => _TextSheet(),
    );
    if (text == null || text.trim().isEmpty) return;
    final TransferFile? file = await Pickers.textToFile(text);
    if (file != null) state.addFiles(<TransferFile>[file]);
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final List<WispDevice> devices = state.devices;
    final bool compact = MediaQuery.sizeOf(context).height < 560;
    _applyPreferredPeer(state);
    final WispDevice? target = devices.cast<WispDevice?>().firstWhere(
          (WispDevice? d) => d?.key == _targetKey,
          orElse: () => devices.isEmpty ? null : devices.first,
        );

    return SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(compact ? 8 : 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: MediaQuery.sizeOf(context).height - (compact ? 16 : 32),
            ),
            child: CallbackShortcuts(
              bindings: <ShortcutActivator, VoidCallback>{
                const SingleActivator(LogicalKeyboardKey.escape): () =>
                    Navigator.of(context).maybePop(),
              },
              child: Focus(
                autofocus: true,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 40,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  child: Material(
                    key: const ValueKey<String>('send-sheet'),
                    color: WispColors.surface(context),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(color: WispColors.line(context)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _header(context, compact),
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                            child: _body(context, state, devices, target, compact),
                          ),
                        ),
                        _footer(context, state, target, compact),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, bool compact) {
    return Padding(
      padding: compact
          ? const EdgeInsets.fromLTRB(24, 8, 10, 0)
          : const EdgeInsets.fromLTRB(24, 18, 12, 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              '发送',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
                color: WispColors.text(context),
              ),
            ),
          ),
          _SheetClose(onTap: () => Navigator.of(context).maybePop()),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    AppState state,
    List<WispDevice> devices,
    WispDevice? target,
    bool compact,
  ) {
    final EdgeInsets labelPadding = compact
        ? const EdgeInsets.fromLTRB(0, 4, 0, 6)
        : const EdgeInsets.fromLTRB(0, 8, 0, 8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        WispSectionLabel(
          title: '内容',
          padding: labelPadding,
        ),
        if (state.draft.isEmpty)
          compact
              ? Row(
                  children: <Widget>[
                    Expanded(
                      child: _PickAction(
                        icon: WispIcons.file,
                        label: '文件',
                        onTap: _picking ? null : () => _pick(Pickers.pickFiles, state),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PickAction(
                        icon: WispIcons.folder,
                        label: '文件夹',
                        onTap: _picking ? null : () => _pick(Pickers.pickFolder, state),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PickAction(
                        icon: WispIcons.notebook,
                        label: '文字',
                        onTap: _picking ? null : () => _pickText(state),
                      ),
                    ),
                  ],
                )
              : _AddContent(
                  busy: _picking,
                  onFiles: () => _pick(Pickers.pickFiles, state),
                  onFolder: () => _pick(Pickers.pickFolder, state),
                  onText: () => _pickText(state),
                )
        else
          _DraftList(
            state: state,
            onAdd: () => _pick(Pickers.pickFiles, state),
          ),
        WispSectionLabel(
          title: '发给谁',
          trailing: devices.isEmpty ? null : '${devices.length} 台在线',
          padding: EdgeInsets.fromLTRB(0, compact ? 10 : 18, 0, 6),
        ),
        if (devices.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              '附近暂时没有设备。确认双方在同一网络、都开着 Wisp，或者直接输入对方 IP。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.6),
            ),
          )
        else
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: compact ? 104 : 208),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 2),
              itemCount: devices.length,
              separatorBuilder: (_, __) => const SizedBox(height: 2),
              itemBuilder: (BuildContext context, int index) {
                final WispDevice device = devices[index];
                final bool selected = device.key == target?.key;
                return TargetRow(
                  device: device,
                  selected: selected,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _targetKey = device.key);
                  },
                  // Ant Radio：未选中是 16 的空心圈（1px #d9d9d9），
                  // 选中才是主色实心勾；不用图标字体画圆圈，避免描边粗细随字号漂。
                  trailing: selected
                      ? Icon(
                          WispIcons.checkCircle,
                          size: 16,
                          color: WispColors.accent(context),
                        )
                      : Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: WispColors.border(context),
                            ),
                          ),
                        ),
                );
              },
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => showManualConnect(context, state),
            style: TextButton.styleFrom(
              foregroundColor: WispColors.secondaryText(context),
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('手动输入 IP',
                style: TextStyle(fontSize: 12)),
          ),
        ),
      ],
    );
  }

  Widget _footer(
    BuildContext context,
    AppState state,
    WispDevice? target,
    bool compact,
  ) {
    final TransferSession? live = state.liveSessionFor(target?.key);
    if (live != null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(24, compact ? 4 : 8, 24, compact ? 10 : 18),
        child: TransferBanner(
          session: live,
          onCancel: live.direction == TransferDirection.outgoing
              ? () => unawaited(state.cancelSession(live))
              : null,
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(24, compact ? 4 : 10, 24, compact ? 10 : 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: const Text('取消'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: target == null || state.draft.isEmpty
                ? null
                : () => startSendFlow(context, state, target, pickIfEmpty: false),
            icon: const Icon(WispIcons.paperPlaneTilt, size: 15),
            label: const Text('发送'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(96, 38),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddContent extends StatelessWidget {
  const _AddContent({
    required this.busy,
    required this.onFiles,
    required this.onFolder,
    required this.onText,
  });

  final bool busy;
  final VoidCallback onFiles;
  final VoidCallback onFolder;
  final VoidCallback onText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Material(
          color: WispColors.surfaceAlt(context),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: busy ? null : onFiles,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WispColors.line(context)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: WispColors.accentSoft(context),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(WispIcons.plus,
                        size: 20, color: WispColors.accent(context)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('拖文件到这里，或点击添加',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: WispColors.text(context),
                            )),
                        const SizedBox(height: 2),
                        Text('文件、文件夹、一段文字都走同一条路', style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: _PickAction(
                icon: WispIcons.file,
                label: '文件',
                onTap: busy ? null : onFiles,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PickAction(
                icon: WispIcons.folder,
                label: '文件夹',
                onTap: busy ? null : onFolder,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PickAction(
                icon: WispIcons.notebook,
                label: '文字',
                onTap: busy ? null : onText,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PickAction extends StatelessWidget {
  const _PickAction({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: WispColors.surface(context),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        hoverColor: WispColors.surfaceAlt(context),
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: WispColors.line(context)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: 17, color: WispColors.accent(context)),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: WispColors.secondaryText(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 弹层右上角的关闭按钮：34×34、10 圆角，hover 才出现软底，不再用 Material 的
/// 默认 48 触摸靶把标题栏撑高。
class _SheetClose extends StatelessWidget {
  const _SheetClose({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          hoverColor: WispColors.surfaceAlt(context),
          child: Tooltip(
            message: '关闭发送',
            child: Icon(WispIcons.close,
                size: 18, color: WispColors.secondaryText(context)),
          ),
        ),
      ),
    );
  }
}

class _DraftList extends StatelessWidget {
  const _DraftList({required this.state, required this.onAdd});

  final AppState state;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final List<TransferFile> files = state.draft;
    return WispCard(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        children: <Widget>[
          for (int i = 0; i < files.length; i++)
            StaggeredItem(
              index: i,
              child: _DraftRow(
                file: files[i],
                onRemove: () => state.removeFile(files[i]),
              ),
            ),
          Divider(height: 1, color: WispColors.line(context)),
          InkWell(
            onTap: onAdd,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(WispIcons.plus, size: 18, color: WispColors.accent(context)),
                  const SizedBox(width: 6),
                  Text(
                    '继续添加',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: WispColors.accent(context),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: state.clearDraft,
                    style: TextButton.styleFrom(
                      foregroundColor: WispColors.secondaryText(context),
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('清空', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DraftRow extends StatelessWidget {
  const _DraftRow({required this.file, required this.onRemove});

  final TransferFile file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final Color tint = FileKind.colorFor(file.name);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(FileKind.iconFor(file.name), size: 19, color: tint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 2),
                Text(Format.bytes(file.size), style: Theme.of(context).textTheme.labelMedium),
              ],
            ),
          ),
          IconButton(
            onPressed: onRemove,
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            color: WispColors.secondaryText(context),
            icon: const Icon(WispIcons.close),
          ),
        ],
      ),
    );
  }
}

class _TextSheet extends StatefulWidget {
  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: WispColors.surface(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: const Text('发送文字'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 5,
        minLines: 3,
        decoration: InputDecoration(
          hintText: '粘贴链接或一段话…',
          filled: true,
          fillColor: WispColors.surfaceAlt(context),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('添加'),
        ),
      ],
    );
  }
}
