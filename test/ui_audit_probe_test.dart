@Tags(<String>['audit'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_colors.dart';
import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/contact.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/services/sender_service.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/network.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/services/desktop_service.dart';
import 'package:wisp/services/settings_service.dart';
import 'package:wisp/services/trust_store.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/transfer_page.dart';
import 'package:wisp/ui/shell/home_shell.dart';

import 'support/test_fonts.dart';
import 'support/gap_family.dart';

/// 界面自检探针（ui-feature-audit / DPP §7.13）。
///
/// 只采数、不改产品。判据：
///   J1 文本字号（正文 ≥11 / 标签 9.5–10.5 记档 / <9.5 红）
///   J2 命中区（桌面 <24、手机档 <32 红；DPP §7.14 R4 + §7.4 SP5）
///   J3 文本截断（只统计，不判红；给「满或长」态做依据）
///   J4 可点件之间 ≤4 的间距（DPP §7.10 K7）
///   J5 图标在按钮盒里的居中（偏差 >0.75 红；DPP §7.6 判定 B）
///   J6 哑控件（可点、无文字、无 tooltip、无 Semantics 标签）
///   J7 框架异常（RenderFlex 溢出等，来自 takeException）
///   J8 令牌对比度（WCAG AA 4.5，DPP §7.14 R2）
///   J9 硬切（`didExceedMaxLines` 且 `overflow==clip` 红）
///   J10 错误态缺下一步（失败场景里没有重试 / 再次发送入口红）
///   J11 原始异常泄漏（失败文案里出现 Exception / errno 一类原文红）
///   J12 失败只靠颜色（失败态里没有任何文字状态红）
/// 跑法：flutter test test/ui_audit_probe_test.dart -r expanded
/// 产物：design/render-audit/2.5.27/ui-audit-probe.json
void main() {
  late String fontFamily;

  const List<String> pages = <String>[
    'messages',
    'messages-search',
    'messages-empty',
    'chat',
    'chat-search',
    'contacts',
    'history',
    'settings',
    // 状态维度（2.5.32）：联系人 / 文件 / 设置此前只有默认态，DPP 要求每页
    // ≥3 态。三类缺口的失败模式不同，所以分开采而不是挑一个「代表」：
    // 空态看的是「空说明能不能说清下一步」，超长看的是「省略号与折行有没有
    // 分工」，超量看的是「列表滚动、计数与索引条在 60 条下还成不成立」。
    'contacts-empty',
    'contacts-long',
    'contacts-many',
    'history-empty',
    'history-long',
    'history-many',
    'settings-long',
    // 会话与聊天的超量/超长：会话已有默认/搜索/空三态，聊天只有默认与搜索，
    // 这两页缺的正好是「60 条会话」「60 条消息」「超长别名 + 无空格长单词」。
    'messages-many',
    'chat-long',
    'chat-many',
    // 设置页的第三态只能靠滚动拿到：默认首屏看不到「关于 / 协议 / 指纹」，
    // 而那一段正是最容易在窄窗被底边裁掉的地方。
    'settings-scrolled',
    // 2.8.0：续传缓存是**条件行**——只有真的留着半截文件才出现。默认造的
    // 设置页里它不存在，所以「这行长什么样、在窄窗挤不挤」从来没有上过屏。
    'settings-resume',
    // 错误态（2.6.0）：空 / 长 / 多三种态都还是「一切正常」，只有失败态会
    // 把两件事暴露出来——失败说明说没说清、以及用户还能不能接着往下做。
    // 三页各有一种失败长相：会话行是红色预览、聊天是失败气泡 + 重试、
    // 文件页是「中断」芯片 + 记录动作里的「再次发送」。
    'messages-failed',
    'chat-failed',
    'history-failed',
    // 失败原因的长短差别（2.6.1）：超时一句话、权限拒绝 + 磁盘不足两三行。
    // 长原因最容易在窄窗里把气泡撑出屏幕或被硬切，所以长短各造一条。
    'messages-failed-long',
    'chat-failed-long',
  ];

  /// 传输页（2.6.3）：唯一必须靠真链路才采得到的页。
  const List<String> transferPages = <String>[
    'transfer-running',
    'transfer-many',
    'transfer-long',
    'transfer-done',
    'transfer-failed',
  ];
  const List<String> overlays = <String>[
    'send-sheet',
    'incoming',
    'inspector',
  ];

  // 弹层补采：把台账「未覆盖的 16 个界面单元」按触发形态分三类补齐。
  //
  // 分类不是为了排版好看，而是因为三类的失败模式不同：确认类是同一套
  // `AlertDialog` 骨架，危险动作的颜色与按钮顺序最容易走样；选择类是
  // `showMenu` / `showModalBottomSheet`，命中区与「菜单项挨太近」最容易漏；
  // 输入类是带 `TextField` 的对话框，光标、计数器、多行说明最容易挤。
  // 所以按类各采一遍，不抽一个「代表」。
  const List<String> overlaysDeep = <String>[
    // 选择类
    'menu-conv-row',
    'menu-chat-more',
    'menu-msg-actions',
    'menu-composer',
    'menu-contact-row',
    'sheet-history-actions',
    // 2.9.0 新增：同一条菜单的第二种长相——多一行「继续传输」。
    'sheet-history-continue',
    'sheet-device',
    'sheet-device-long',
    'sheet-target-picker',
    'sheet-target-picker-empty',
    'sheet-target-picker-many',
    'sheet-manual-connect',
    'sheet-update',
    'sheet-release-notes',
    'sheet-walkthrough',
    'sheet-nic',
    'sheet-nic-8',
    // 多附件消息的二级入口（2.6.5）：消息菜单里的「附件操作」不是终点，
    // 点开之后还有一层逐条文件的弹层（复制文件名 / 打开 / 定位），那一层
    // 从来没上过屏——因为造数里没有任何一条消息带 2 个以上附件。
    'sheet-attachment-actions',
    // 设置页剩余的选择类（2.6.4）：这张表的每一行都是同一个 `_SettingRow`
    // 骨架，但点开之后落地的表面完全不同——单选列表、危险确认、指纹长串。
    // 「同一骨架」正是最容易只验一行就以为验完的地方，所以逐行各采一遍。
    'sheet-update-cadence',
    'sheet-scan-interval',
    'sheet-text-compose',
    // 确认类
    'dlg-conv-delete',
    'dlg-chat-delete',
    'dlg-history-clear',
    'dlg-cert-setup',
    'dlg-contact-delete',
    // 输入类
    'dlg-edit-alias',
    'dlg-edit-username',
    'dlg-edit-port',
    'dlg-pin',
    'dlg-fingerprint',
    'dlg-trust-pick',
    // 2.7.0 新增：固定指纹表（有记录才出现的条件行，解除是唯一出口）。
    'dlg-pinned',
    // 2.8.0 新增：续传缓存清理确认。同属条件行，且正文里带一段实时容量数字，
    // 最容易在 900 宽里被挤成三行以上。
    'dlg-resume-clear',
    'dlg-attachment-preview',
  ];

  // 手机档只补两处「桌面根本没有这个分支」的：长按消息在触屏走底部弹层
  // （桌面走的是 showMenu），输入区菜单同位置但命中区按 32 判。
  const List<String> overlaysPhone = <String>[
    'sheet-msg-actions',
    'menu-composer',
  ];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fontFamily = await loadTestFonts();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _overlayMiss.clear();
  });

  /// 每个场景用独立 key 重挂整棵树。
  ///
  /// 不这么做的话 `pumpWidget` 会复用同一份 Element/State：上一场景留在
  /// 列表搜索框里的文字会被带进下一场景，点会话就自动进了聊天搜索态，
  /// 采到的就不是该场景的界面。
  Widget host(AppState state, bool dark, {String tag = ''}) =>
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          key: ValueKey<String>('probe-$tag'),
          debugShowCheckedModeBanner: false,
          theme: dark
              ? WispTheme.dark(fontFamily: fontFamily)
              : WispTheme.light(fontFamily: fontFamily),
          home: const HomeShell(),
        ),
      );

  AppState seeded({bool empty = false, String variant = 'default'}) {
    final AppState state = AppState()
      ..settings = const WispSettings(
        alias: 'Tyler 的 MacBook',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.desktop,
      );
    if (empty) return state;
    final List<List<String>> devices = <List<String>>[
      <String>['Travis Barker', '192.168.1.31'],
      <String>['客厅的 Mac mini', '192.168.1.24'],
      <String>['Tyler 的 iPhone', '192.168.1.30'],
    ];
    for (int i = 0; i < devices.length; i++) {
      final WispDevice device = WispDevice(
        alias: devices[i][0],
        ip: devices[i][1],
        fingerprint: String.fromCharCode(97 + i) * 32,
        kind: i == 0 ? DeviceKind.mobile : DeviceKind.desktop,
      );
      state.acceptDeviceForTest(device);
      state.contacts.add(Contact(
        id: device.key,
        alias: device.alias,
        kind: device.kind,
        state: ContactState.kept,
      ));
      state.seedConversationForTest(Conversation(
        peerKey: device.key,
        peerAlias: device.alias,
        peerIp: device.ip,
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm-$i',
            direction: MessageDirection.incoming,
            text: i == 0
                ? 'Hey! Just finished the new backpack design.'
                : '收到，我这边已经跑起来了',
            time: DateTime(2026, 12, 2, 10 + i),
          ),
        ],
      ));
    }
    state.history.addAll(<TransferRecord>[
      TransferRecord(
        id: 'r1',
        peerAlias: 'Travis Barker',
        direction: TransferDirection.outgoing,
        fileNames: <String>['backpack-design-final-v3.png'],
        bytes: 3 * 1024 * 1024,
        time: DateTime(2026, 12, 17, 15, 42),
        success: true,
      ),
      TransferRecord(
        id: 'r2',
        peerAlias: '客厅的 Mac mini',
        direction: TransferDirection.incoming,
        fileNames: <String>['会议记录.pdf', 'invoice-2026-12.xlsx'],
        bytes: 512 * 1024,
        time: DateTime(2026, 12, 16, 9, 5),
        success: true,
      ),
    ]);
    for (final String word in <String>['backpack', 'invoice']) {
      state.rememberSearch(word);
    }
    if (variant == 'long') {
      // 超长态取「真实世界里最坏的那条」：中文长别名 + 全角括号、无空格的长
      // 英文文件名、超长中文消息。中文靠折行、英文无空格只能靠省略号，两种
      // 处理分工不同，所以一种都不能省。
      const String longAlias =
          '王梓涵的工作站（设计部-三楼东侧-固定资产 WX-2026-0431，备用机）';
      const String longFile =
          'IMG_20261219_143012_edited_final_version_backup_with_very_long_unbroken_token.png';
      final WispDevice dev = WispDevice(
        alias: longAlias,
        ip: '192.168.100.201',
        fingerprint: 'f' * 32,
        kind: DeviceKind.desktop,
      );
      state.acceptDeviceForTest(dev);
      state.contacts.add(Contact(
        id: dev.key,
        alias: longAlias,
        kind: dev.kind,
        state: ContactState.kept,
      ));
      state.seedConversationForTest(Conversation(
        peerKey: dev.key,
        peerAlias: longAlias,
        peerIp: dev.ip,
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm-long',
            direction: MessageDirection.incoming,
            text: '$longFile 已经放到共享盘了，路径是 D:\\设计部\\2026\\12 月\\交付\\最终版\\，'
                '另外还有一份同名但带 _v2 后缀的，别拿错。',
            time: DateTime(2026, 12, 19, 9, 30),
          ),
        ],
      ));
      state.history
        ..add(TransferRecord(
          id: 'r-long',
          peerAlias: longAlias,
          direction: TransferDirection.outgoing,
          fileNames: <String>[longFile],
          bytes: 148 * 1024 * 1024,
          time: DateTime(2026, 12, 19, 9, 12),
          success: true,
        ))
        ..add(TransferRecord(
          id: 'r-long-2',
          peerAlias: longAlias,
          direction: TransferDirection.incoming,
          fileNames: <String>[
            '2026 年度设计部第三季度复盘会议录屏（含字幕）.mp4',
            '2026 年度设计部第三季度复盘会议录屏（含字幕）.srt',
          ],
          bytes: 3 * 1024 * 1024 * 1024,
          time: DateTime(2026, 12, 18, 20, 5),
          success: true,
        ));
      state.settings = const WispSettings(
        alias: 'Tyler 的 MacBook Pro（16 英寸，M4 Max，2026 年公司配发，序列号 C02XK1ZXJGH5）',
        fingerprint: '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
        deviceKind: DeviceKind.desktop,
      );
    }
    if (variant == 'many') {
      // 超量态：60 条，超过一屏的几倍，用来验滚动、计数与 A–Z 索引条是否
      // 还成立（索引条 26 个字母 × 触屏 32 已超窄手机高度，属已登记豁免）。
      for (int i = 0; i < 60; i++) {
        final String alias =
            '${String.fromCharCode(65 + i % 26)} 号设备-${(i + 1).toString().padLeft(2, '0')}';
        final WispDevice device = WispDevice(
          alias: alias,
          ip: '192.168.20.${i + 1}',
          fingerprint: 'm$i'.padRight(32, '0'),
          kind: DeviceKind.desktop,
        );
        state.acceptDeviceForTest(device);
        state.contacts.add(Contact(
          id: device.key,
          alias: alias,
          kind: device.kind,
          state: ContactState.kept,
        ));
        state.seedConversationForTest(Conversation(
          peerKey: device.key,
          peerAlias: alias,
          peerIp: device.ip,
          messages: <ChatMessage>[
            // 第一条会话造 60 条消息：聊天页的「超量」是消息条数，不是会话条数。
            if (i == 0)
              for (int k = 0; k < 60; k++)
                ChatMessage(
                  id: 'mm-0-$k',
                  direction: k.isEven
                      ? MessageDirection.incoming
                      : MessageDirection.outgoing,
                  text: '第 ${k + 1} 条消息，用来把聊天区撑到需要滚动',
                  time: DateTime(2026, 12, 19, 8, k % 60),
                )
            else
              ChatMessage(
                id: 'mm-$i',
                direction: MessageDirection.incoming,
                text: '第 ${i + 1} 条消息',
                time: DateTime(2026, 12, 19, 8, i % 60),
              ),
          ],
        ));
        state.history.add(TransferRecord(
          id: 'rm-$i',
          peerAlias: alias,
          direction: i.isEven
              ? TransferDirection.outgoing
              : TransferDirection.incoming,
          fileNames: <String>['archive-${i + 1}.zip'],
          bytes: 1024 * (i + 1),
          time: DateTime(2026, 12, 19, 8, i % 60),
          success: i % 7 != 0,
        ));
      }
    }
    if (variant == 'attachment') {
      // 单图附件：缩略图是唯一入口，`Image.file` 又会真解码，所以这里落一张
      // 真的 1×1 PNG。用同步写而不是 await——widget test 的 fake async 里
      // await 一个真 IO 会一直等下去（DT-1058 同一类坑）。
      String path = '';
      try {
        final Directory dir =
            Directory.systemTemp.createTempSync('wisp-probe-attach');
        final File png =
            File('${dir.path}${Platform.pathSeparator}preview.png')
              ..writeAsBytesSync(_kPng1x1, flush: true);
        path = png.path;
      } on FileSystemException {
        path = '';
      }
      final Conversation conv = state.conversations.firstWhere(
          (Conversation c) => c.peerAlias == 'Travis Barker',
          orElse: () => state.conversations.first);
      conv.messages.add(ChatMessage(
        id: 'm-attach',
        direction: MessageDirection.incoming,
        text: '',
        time: DateTime(2026, 12, 19, 20, 15),
        attachments: <ChatAttachment>[
          ChatAttachment(
            name: 'preview.png',
            size: _kPng1x1.length,
            path: path,
            mime: 'image/png',
          ),
        ],
      ));
    }
    if (variant == 'bundle') {
      // 多附件消息：≥2 个文件才会折叠成卡，也只有这时消息菜单里才长出
      // 「附件操作」这个二级入口。三个附件刻意做成「两个在、一个不在」：
      // 只有路径真存在的行才会长出「打开文件 / 打开所在文件夹」两个钮，
      // 缺路径的那行落成「文件已不在本机」——一层弹层里两种行态都采到。
      final List<ChatAttachment> items = <ChatAttachment>[];
      try {
        final Directory dir =
            Directory.systemTemp.createTempSync('wisp-probe-bundle');
        for (final String name in <String>['cover.png', 'detail.png']) {
          final File f = File('${dir.path}${Platform.pathSeparator}$name')
            ..writeAsBytesSync(_kPng1x1, flush: true);
          items.add(ChatAttachment(
            name: name,
            size: _kPng1x1.length,
            path: f.path,
            mime: 'image/png',
          ));
        }
      } on FileSystemException {
        // 落盘失败也要保住「3 个附件」这个形状：数量变了会退化成单张卡，
        // 采到的就不是这一层弹层了。
        items.add(const ChatAttachment(
            name: 'detail.png', size: 0, path: '', mime: 'image/png'));
      }
      items.add(const ChatAttachment(
        name: '季度复盘-2026Q4.pdf',
        size: 4 * 1024 * 1024,
        path: 'C:/Users/Tyler/Desktop/季度复盘-2026Q4.pdf',
        mime: 'application/pdf',
      ));
      final Conversation conv = state.conversations.firstWhere(
          (Conversation c) => c.peerAlias == 'Travis Barker',
          orElse: () => state.conversations.first);
      conv.messages.add(ChatMessage(
        id: 'm-bundle',
        direction: MessageDirection.incoming,
        // 正文留空是这一屏的重点：纯附件消息没有气泡，动作入口只能挂在
        // 附件卡上——2.6.5 之前触屏上这里根本没有入口。
        text: '',
        time: DateTime(2026, 12, 19, 20, 40),
        attachments: items,
      ));
    }
    if (variant == 'error') {
      // 失败态造的是「真失败之后界面上还剩什么」，不是随手给个红字：
      // 一条出站消息投递失败（带中文原因），三条中断的传输记录（一条源文件
      // 还在、可重发；两条源文件已不在，只能看不能重发）。
      final Conversation conv = state.conversations.firstWhere(
          (Conversation c) => c.peerAlias == 'Travis Barker',
          orElse: () => state.conversations.first);
      conv.messages.add(ChatMessage(
        id: 'm-failed',
        direction: MessageDirection.outgoing,
        text: '这版图层我按你说的拆开了，你收一下',
        time: DateTime(2026, 12, 19, 10, 32),
        status: MessageStatus.failed,
        error: '连接超时：对方可能不在同一网段，或者被防火墙挡住了',
      ));
      // 「再次发送」的可用性走 File.existsSync，所以要落一个真文件，
      // 否则采到的是「按钮存在但不可点」，等于没验到重发这条路。
      //
      // 两条坑：路径分隔符必须走 Platform.pathSeparator（写死 `\` 在 Linux
      // CI 上会拼成 `/tmp\wisp-...` 这种文件名），且只读临时目录里造不出来
      // 时退回「不可重发」，不能把整轮普查拖红。
      String? keepPath;
      try {
        final File keep = File(
            '${Directory.systemTemp.path}${Platform.pathSeparator}wisp-probe-resend-2532.pdf');
        if (!keep.existsSync()) keep.writeAsStringSync('probe');
        keepPath = keep.path;
      } on FileSystemException {
        keepPath = null;
      }
      state.history.insertAll(0, <TransferRecord>[
        TransferRecord(
          id: 'rf-1',
          peerAlias: 'Travis Barker',
          direction: TransferDirection.outgoing,
          fileNames: <String>['季度报告-终稿.pdf'],
          bytes: 8 * 1024 * 1024,
          time: DateTime(2026, 12, 19, 10, 28),
          success: false,
          paths: keepPath == null ? const <String>[] : <String>[keepPath],
        ),
        TransferRecord(
          id: 'rf-2',
          peerAlias: '客厅的 Mac mini',
          direction: TransferDirection.incoming,
          fileNames: <String>['会议录屏.mp4'],
          bytes: 96 * 1024 * 1024,
          time: DateTime(2026, 12, 19, 9, 40),
          success: false,
        ),
        TransferRecord(
          id: 'rf-3',
          peerAlias: 'Tyler 的 iPhone',
          direction: TransferDirection.outgoing,
          fileNames: <String>[
            'IMG_20261219_143012.png',
            'IMG_20261219_143155.png',
          ],
          bytes: 12 * 1024 * 1024,
          time: DateTime(2026, 12, 18, 22, 6),
          success: false,
        ),
      ]);
    }
    if (variant == 'errorLong') {
      // 失败原因的长短差别很大：连接超时是一句，权限拒绝 + 磁盘不足就得
      // 两三行。窄窗下这段说明会不会把气泡撑出屏幕、会不会被硬切，只有
      // 造一条真长原因才看得见；顺带把超长别名放进同一页，两处折行一起采。
      const String longAlias =
          '王梓涵的工作站（设计部-三楼东侧-固定资产 WX-2026-0431，备用机）';
      final WispDevice dev = WispDevice(
        alias: longAlias,
        ip: '192.168.100.201',
        fingerprint: 'f' * 32,
        kind: DeviceKind.desktop,
      );
      state.acceptDeviceForTest(dev);
      state.contacts.add(Contact(
        id: dev.key,
        alias: longAlias,
        kind: dev.kind,
        state: ContactState.kept,
      ));
      state.seedConversationForTest(Conversation(
        peerKey: dev.key,
        peerAlias: longAlias,
        peerIp: dev.ip,
        messages: <ChatMessage>[
          ChatMessage(
            id: 'm-ok',
            direction: MessageDirection.incoming,
            text: '收到，你发吧',
            time: DateTime(2026, 12, 19, 10, 2),
          ),
          ChatMessage(
            id: 'm-failed-long',
            direction: MessageDirection.outgoing,
            text: '这是第三季度的全套交付物，包含 4 个 PSD、12 张导出的 PNG 和一份说明文档，麻烦你收到后回我一句',
            time: DateTime(2026, 12, 19, 10, 30),
            status: MessageStatus.failed,
            error: '对方拒绝接收：目标设备的接收目录已关闭写入权限（只读挂载），'
                '并且磁盘剩余空间不足 200 MB，让对方在设置里重新选择接收目录后重试',
          ),
        ],
      ));
    }
    if (variant == 'continue') {
      // 2.9.0：「继续传输」是记录动作里的条件行——只有"发出去过、没传完、
      // 源文件还在、对端此刻在线"四条同时成立才出现。默认造数里那条成功记录
      // 一条都不满足，所以这行在普查里从来没上过屏。
      String? keepPath;
      try {
        final File keep = File(
            '${Directory.systemTemp.path}${Platform.pathSeparator}wisp-probe-continue-290.psd');
        if (!keep.existsSync()) keep.writeAsStringSync('probe');
        keepPath = keep.path;
      } on FileSystemException {
        keepPath = null;
      }
      final String alias = state.devices.isEmpty
          ? 'Travis Barker'
          : state.devices.first.alias;
      final String ip = state.devices.isEmpty ? '' : state.devices.first.ip;
      state.history.insert(
        0,
        TransferRecord(
          id: 'r-continue',
          peerAlias: alias,
          direction: TransferDirection.outgoing,
          fileNames: <String>['季度素材-续传.psd'],
          bytes: 640 * 1024 * 1024,
          time: DateTime(2026, 12, 19, 11, 20),
          success: false,
          paths: keepPath == null ? const <String>[] : <String>[keepPath],
          peerIp: ip.isEmpty ? null : ip,
        ),
      );
    }
    return state;
  }

  /// 场景名后缀决定造数：`-empty` 空态、`-long` 超长、`-many` 超量。
  /// 用后缀而不是逐个 if，是为了新增状态场景时不必再动这里。
  AppState stateFor(String scene) {
    if (scene.endsWith('-empty')) return seeded(empty: true);
    // 顺序要紧：`-failed-long` 也以 `-long` 结尾，先判复合后缀。
    if (scene.endsWith('-failed-long')) return seeded(variant: 'errorLong');
    if (scene.endsWith('-long')) return seeded(variant: 'long');
    if (scene.endsWith('-many')) return seeded(variant: 'many');
    if (scene.endsWith('-failed')) return seeded(variant: 'error');
    if (scene == 'dlg-attachment-preview') return seeded(variant: 'attachment');
    if (scene == 'sheet-attachment-actions') return seeded(variant: 'bundle');
    // 2.9.0：条件行「继续传输」要单独造一条"断在半路 + 对端在线"的记录。
    if (scene == 'sheet-history-continue') return seeded(variant: 'continue');
    // 2.8.0：「续传缓存」行只在真有残片时才渲染，默认造数里没有，所以这
    // 两处场景得把容量直接摆进状态（700 MB，够长到要占满窄窗那列）。
    if (scene == 'settings-resume' || scene == 'dlg-resume-clear') {
      return seeded()..resumeCacheBytes = 734003200;
    }
    return seeded();
  }

  Future<void> shot(
    WidgetTester tester,
    String scene,
    String width,
    String theme,
    AppState state,
    Future<void> Function(AppState) act,
  ) async {
    await tester.pumpWidget(host(state, theme == 'dark',
        tag: '$scene-$width-$theme'));
    await tester.pumpAndSettle();
    try {
      await act(state);
      await tester.pumpAndSettle();
    } catch (e) {
      _issue('scene-failed', scene, e.toString().split('\n').first);
    }
    final Object? ex = tester.takeException();
    if (ex != null) {
      _issue('J7-framework', scene,
          ex.toString().split('\n').take(3).join(' / ').replaceAll('  ', ' '));
    }
    census(tester, scene, width, theme);
  }

  /// 弹层普查收尾：该开出一层的场景一个都不能落空（见 [_overlayMiss]）。
  void expectOverlayOpened() {
    expect(_overlayMiss, isEmpty,
        reason: '弹层场景未开出层：${_overlayMiss.join('、')}');
  }

  /// 触发场景；找不到目标时把树里现有 tooltip 打出来，避免「静默没进去」。
  /// 手机档底栏没有 tooltip，按可见标签文字兜底。
  Future<void> tapTip(WidgetTester tester, String tip, String scene) async {
    final Finder f = find.byTooltip(tip);
    if (f.evaluate().isEmpty) {
      final Finder byText = find.text(tip);
      if (byText.evaluate().isNotEmpty) {
        await tester.tap(byText.first);
        await tester.pumpAndSettle();
        return;
      }
      final List<String> all = <String>[];
      for (final Element e in find.byType(Tooltip).evaluate()) {
        final String m = (e.widget as Tooltip).message ?? '';
        if (m.isNotEmpty && !all.contains(m)) all.add(m);
      }
      _issue('probe-miss', scene,
          'tooltip "$tip" 缺失；树里有：${all.join("/")}；'
          'chatPage=${find.byWidgetPredicate((Widget w) => w.runtimeType.toString() == 'ChatPage').evaluate().length} '
          'fields=${find.byType(TextField).evaluate().length} '
          'back=${find.byTooltip('返回会话列表').evaluate().length}');
      return;
    }
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text, String scene) async {
    final Finder f = find.text(text);
    if (f.evaluate().isEmpty) {
      _issue('probe-miss', scene, 'text "$text" 缺失');
      return;
    }
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  /// 按前缀找文本并点：长别名在列表行里被省略号截断，`find.text` 只认完整
  /// 字符串，硬按全名找会静默落空（此前踩过「菜单没开」的同型坑）。
  Future<void> tapTextLike(
      WidgetTester tester, String part, String scene) async {
    final Finder f = find.textContaining(part);
    if (f.evaluate().isEmpty) {
      _issue('probe-miss', scene, 'textContaining "$part" 缺失');
      return;
    }
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  /// 传输页的真实链路（2.6.3）。
  ///
  /// 这一页此前一直是「未覆盖」：进度条、速率、剩余时间都只能由真实传输
  /// 产生。这里的做法是读**磁盘上的真文件**，按 64KB 一块真读出来，把读到的
  /// 字节数记进 `TransferFile.sent`，再让产品自己的 `sample()` 去算速率——
  /// 界面上那个百分比、那串速率、那行剩余时间全是产品代码算的，不是写死的。
  ///
  /// 为什么不用真 socket：`flutter_test` 会把 `HttpClient` 全局换成只回 400 的
  /// 假客户端（`HttpOverrides.global = _MockHttpOverrides()`），`runAsync` 里也
  /// 摘不掉，`SenderService` 连不出去。所以真链路单独放在
  /// `test/transfer_link_test.dart` 里用纯 `test` + 真 `HttpServer` 覆盖，
  /// 这里只管界面：喂给它的字节是真从文件读出来的。
  Future<void> actTransfer(
      WidgetTester tester, String scene, AppState state) async {
    final List<TransferFile> files =
        await tester.runAsync(() => probeTransferFiles(scene)) ??
            <TransferFile>[];
    if (files.isEmpty) {
      _issue('probe-miss', scene, '真实文件没造出来');
      return;
    }
    final String alias = scene == 'transfer-long'
        ? '王梓涵的工作站（设计部-三楼东侧-固定资产 WX-2026-0431，备用机）'
        : '客厅的 Mac mini';
    final TransferSession session = TransferSession(
      id: 'probe-$scene',
      peerAlias: alias,
      peerIp: '192.168.1.24',
      direction: TransferDirection.outgoing,
      files: files,
      peerKind: DeviceKind.desktop,
      peerFingerprint: 'b' * 32,
      status: TransferStatus.active,
    );
    state.sessions.insert(0, session);
    state.activeSession = session;

    await tester.runAsync(() async {
      final List<RandomAccessFile> handles = <RandomAccessFile>[];
      for (final TransferFile file in files) {
        handles.add(await File(file.path!).open());
      }
      try {
        if (scene == 'transfer-done') {
          // 真读完：把所有字节都过一遍，进度自然到 100%。
          for (int i = 0; i < files.length; i++) {
            final TransferFile file = files[i];
            int rest = file.size;
            while (rest > 0) {
              final List<int> chunk = await handles[i].read(math.min(65536, rest));
              if (chunk.isEmpty) break;
              file.sent += chunk.length;
              rest -= chunk.length;
              session.sample();
              await Future<void>.delayed(const Duration(milliseconds: 2));
            }
          }
          session.status = TransferStatus.completed;
        } else if (scene == 'transfer-failed') {
          // 半途中止：真读了一部分，再走产品的错误文案。
          for (int i = 0; i < files.length; i++) {
            final List<int> chunk = await handles[i].read(files[i].size ~/ 3);
            files[i].sent += chunk.length;
          }
          session.sample();
          session.status = TransferStatus.failed;
          session.error = SenderService.describeFailure(
              const SocketException('Connection reset by peer'));
        } else {
          // 停在中间态：读到 20% 左右收手。文件特意放大到十几兆，是因为
          // `sample()` 的滑动窗口是 400ms——总量太小的话，跑完都不到一个
          // 采样窗口，速率恒为 0，环形里的速度和剩余时间就是空的，等于这
          // 一块根本没被采到。
          final Stopwatch guard = Stopwatch()..start();
          while ((session.progress < 0.2 || session.bytesPerSecond <= 0) &&
              guard.elapsed < const Duration(seconds: 6)) {
            for (int i = 0; i < files.length; i++) {
              final TransferFile file = files[i];
              if (file.sent >= file.size) continue;
              final List<int> chunk = await handles[i].read(
                  math.min(65536, file.size - file.sent));
              if (chunk.isEmpty) continue;
              file.sent += chunk.length;
            }
            session.sample();
            await Future<void>.delayed(const Duration(milliseconds: 24));
          }
        }
      } finally {
        for (final RandomAccessFile handle in handles) {
          await handle.close();
        }
      }
    });
    debugPrint('LINK|$scene|${session.status.name}|'
        '${(session.progress * 100).round()}%|'
        '${session.doneBytes}/${session.totalBytes}|'
        'bps=${session.bytesPerSecond.round()}');
    final NavigatorState nav =
        tester.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(nav.push(MaterialPageRoute<void>(
      builder: (BuildContext _) => TransferPage(session: session),
    )));
    // 路由动画 300ms，分两次推进即可；不用 pumpAndSettle——传输中进度一直在
    // 变，它永远 settle 不下来。
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
  }

  Future<void> actPage(WidgetTester tester, String scene, AppState state) async {
    switch (scene) {
      case 'messages':
        break;
      case 'messages-search':
        await tester.enterText(find.byType(TextField).first, 'backpack');
        break;
      case 'messages-empty':
        break;
      case 'chat':
        await tapText(tester, 'Travis Barker', scene);
        break;
      case 'chat-search':
        await tapText(tester, 'Travis Barker', scene);
        await tapTip(tester, '搜索这段对话', scene);
        await tester.enterText(find.byType(TextField).first, 'backpack');
        break;
      case 'contacts':
        await tapTip(tester, '联系人', scene);
        break;
      case 'history':
        await tapTip(tester, '文件', scene);
        break;
      case 'settings':
        await tapTip(tester, '设置', scene);
        break;
      // 状态维度三族：进页方式与默认态一致，差别全在 seeded 的造数上。
      case 'contacts-empty':
      case 'contacts-long':
      case 'contacts-many':
        await tapTip(tester, '联系人', scene);
        break;
      case 'history-empty':
      case 'history-long':
      case 'history-many':
        await tapTip(tester, '文件', scene);
        break;
      case 'settings-long':
        await tapTip(tester, '设置', scene);
        break;
      case 'messages-many':
        break;
      case 'chat-many':
        await tapText(tester, 'A 号设备-01', scene);
        break;
      case 'chat-long':
        // 长别名会被列表行省略号截断，按完整文本找会落空，所以按前缀找。
        await tapTextLike(tester, '王梓涵', scene);
        break;
      case 'settings-scrolled':
        await tapTip(tester, '设置', scene);
        await tester.drag(
            find.byType(CustomScrollView).first, const Offset(0, -2400));
        await tester.pumpAndSettle();
        break;
      case 'settings-resume':
        await tapTip(tester, '设置', scene);
        break;
      // 错误态：三页的「失败长相」各自不同，进入方式也不同。
      case 'messages-failed':
        // 会话列表的失败提示是行内红色预览，不用点进去。
        break;
      case 'messages-failed-long':
        // 超长别名 + 超长失败正文，验前缀与省略号谁先让步。
        break;
      case 'chat-failed-long':
        await tapTextLike(tester, '王梓涵', scene);
        break;
      case 'chat-failed':
        await tapText(tester, 'Travis Barker', scene);
        break;
      case 'history-failed':
        await tapTip(tester, '文件', scene);
        // 「再次发送」在记录动作里，不进这一层就只能看到「中断」两个字——
        // 那正是 J10 要判的「有失败没下一步」。
        await tester.longPress(find.text('季度报告-终稿.pdf').first);
        await tester.pumpAndSettle();
        break;
    }
  }

  Future<void> actOverlay(
      WidgetTester tester, String scene, AppState state) async {
    switch (scene) {
      case 'send-sheet':
        state.addFiles(<TransferFile>[
          TransferFile(
              id: 'f1', name: 'backpack.png', size: 2048, path: 'C:/a.png'),
        ]);
        state.composeTick++;
        state.notifyListeners();
        break;
      case 'incoming':
        state.handleIncomingRequest(IncomingRequest(
          sender: WispDevice(
            alias: '客厅的 Mac mini',
            ip: '192.168.1.24',
            fingerprint: 'b' * 32,
            kind: DeviceKind.desktop,
          ),
          files: <TransferFile>[
            TransferFile(
                id: 'i1', name: 'backpack.png', size: 2048, path: null),
          ],
        ));
        break;
      case 'inspector':
        await tapText(tester, 'Travis Barker', scene);
        await tapTip(tester, '联系人资料', scene);
        break;
    }
  }

  /// 设置页的行：先滚进视口再点。900×600 下「键盘走查」「监听端口」都在
  /// 屏幕外，直接 tap 会点到别的控件上，采出来的就不是这一行开的弹层。
  Future<void> tapRow(WidgetTester tester, String label, String scene) async {
    final Finder f = find.text(label);
    if (f.evaluate().isEmpty) {
      _issue('probe-miss', scene, 'row "$label" 缺失');
      return;
    }
    try {
      await tester.ensureVisible(f.first);
      await tester.pumpAndSettle();
    } catch (_) {
      // 不在可滚动容器里（菜单、对话框里的行）就按原位置点。
    }
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  /// 设置分组导航：右栏只渲染当前分组，点行前必须先切到所在分组，否则
  /// 行不在树上（probe-miss），弹层根本没开出（WA-54）。分组序号同
  /// `SettingsPage.categories`：0 本机 / 1 网络 / 2 接收 / 3 外观 / 4 系统 / 5 关于。
  Future<void> tapSettingGroup(
      WidgetTester tester, int index, String scene) async {
    final Finder f = find.byKey(ValueKey<String>('settings-cat-$index'));
    if (f.evaluate().isEmpty) {
      _issue('probe-miss', scene, 'settings group $index 缺失');
      return;
    }
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  Future<void> actOverlayDeep(
      WidgetTester tester, String scene, AppState state) async {
    switch (scene) {
      // ---- 选择类 ----
      case 'menu-conv-row':
        await tester.longPress(find.text('Travis Barker').first);
        await tester.pumpAndSettle();
      case 'menu-chat-more':
        await tapText(tester, 'Travis Barker', scene);
        await tapTip(tester, '更多', scene);
      case 'menu-msg-actions':
      case 'sheet-msg-actions':
        await tapText(tester, 'Travis Barker', scene);
        await tester.longPress(find.textContaining('Hey!').first);
        await tester.pumpAndSettle();
      case 'menu-composer':
        await tapText(tester, 'Travis Barker', scene);
        await tapTip(tester, '发送文件或剪贴板', scene);
      case 'menu-contact-row':
        await tapTip(tester, '联系人', scene);
        await tester.longPress(find.text('Travis Barker').first);
        await tester.pumpAndSettle();
      case 'sheet-history-actions':
        await tapTip(tester, '文件', scene);
        await tapText(tester, 'backpack-design-final-v3.png', scene);
      case 'sheet-history-continue':
        await tapTip(tester, '文件', scene);
        await tapText(tester, '季度素材-续传.psd', scene);
      case 'sheet-device':
        await tapText(tester, 'Travis Barker', scene);
        await tapTip(tester, '更多', scene);
        await tapText(tester, '设备详情', scene);
      case 'sheet-target-picker':
      // 弹层状态（2.6.1）：选择器在没有设备 / 有 60 台设备时是两张脸，
      // 空态要能说清下一步，多态要能滚到最后一行。
      case 'sheet-target-picker-empty':
      case 'sheet-target-picker-many':
        await tapTip(tester, '新消息', scene);
      case 'sheet-device-long':
        // 超长别名：设备详情里的标题 / 指纹 / IP 三行会不会把卡片撑破。
        await tapTextLike(tester, '王梓涵', scene);
        await tapTip(tester, '更多', scene);
        await tapText(tester, '设备详情', scene);
      case 'sheet-nic-8':
        await tapTip(tester, '设置', scene);
        // 真机多网卡（有线 + Wi-Fi + 三个虚拟网卡 + 两个 VPN）时的滚动。
        state.interfaces = <NetworkInterfaceInfo>[
          const NetworkInterfaceInfo(
              name: '以太网', address: '192.168.1.20', isVirtual: false,
              isDefault: true),
          const NetworkInterfaceInfo(
              name: 'Wi-Fi', address: '192.168.1.88', isVirtual: false),
          const NetworkInterfaceInfo(
              name: 'vEthernet (WSL)', address: '172.20.0.1', isVirtual: true),
          const NetworkInterfaceInfo(
              name: 'vEthernet (Default Switch)', address: '172.24.112.1',
              isVirtual: true),
          const NetworkInterfaceInfo(
              name: 'VMware Network Adapter VMnet8', address: '192.168.153.1',
              isVirtual: true),
          const NetworkInterfaceInfo(
              name: 'Tailscale', address: '100.101.102.103', isVirtual: true),
          const NetworkInterfaceInfo(
              name: 'ZeroTier One [8056c2e21c000001]', address: '10.147.20.31',
              isVirtual: true),
          const NetworkInterfaceInfo(
              name: '蓝牙网络连接', address: '169.254.31.7', isVirtual: true),
        ];
        state.notifyListeners();
        await tester.pumpAndSettle();
        await tapSettingGroup(tester, 1, scene);
        await tapRow(tester, '网络接口', scene);
      case 'sheet-manual-connect':
        await tapTip(tester, '新消息', scene);
        await tapText(tester, '手动输入 IP 连接', scene);
      case 'sheet-update':
        await tapTip(tester, '设置', scene);
        await tapSettingGroup(tester, 5, scene);
        await tapRow(tester, '检查更新', scene);
      case 'sheet-release-notes':
        await tapTip(tester, '设置', scene);
        await tapSettingGroup(tester, 5, scene);
        await tapRow(tester, '更新日志', scene);
      case 'sheet-walkthrough':
        await tapTip(tester, '设置', scene);
        await tapSettingGroup(tester, 5, scene);
        await tapRow(tester, '键盘走查', scene);
      case 'sheet-update-cadence':
        await tapTip(tester, '设置', scene);
        await tapSettingGroup(tester, 5, scene);
        await tapRow(tester, '自动检查更新', scene);
      case 'sheet-scan-interval':
        await tapTip(tester, '设置', scene);
        await tapSettingGroup(tester, 1, scene);
        await tapRow(tester, '周期扫描', scene);
      case 'sheet-text-compose':
        // 发送弹层里的「文字」：走的是同一个 `_TextSheet`，但它是唯一一个
        // 多行输入 + 字数上限 + 落成 .txt 的表面，不能拿单行对话框替它。
        state.composeTick++;
        state.notifyListeners();
        await tester.pumpAndSettle();
        await tapText(tester, '文字', scene);
      case 'sheet-nic':
        await tapTip(tester, '设置', scene);
        // 真机上有网卡才会弹这一层；测试环境里 `NetworkInterface.list()`
        // 没跑过，不造两块就会走「没有找到可用的局域网网卡」的 toast，
        // 采到的是一份什么都没开的读数。
        state.interfaces = <NetworkInterfaceInfo>[
          const NetworkInterfaceInfo(
              name: '以太网', address: '192.168.1.20', isVirtual: false,
              isDefault: true),
          const NetworkInterfaceInfo(
              name: 'vEthernet (WSL)', address: '172.20.0.1', isVirtual: true),
        ];
        state.notifyListeners();
        await tester.pumpAndSettle();
        await tapSettingGroup(tester, 1, scene);
        await tapRow(tester, '网络接口', scene);
      // ---- 确认类 ----
      case 'dlg-conv-delete':
        await tester.longPress(find.text('Travis Barker').first);
        await tester.pumpAndSettle();
        await tapText(tester, '删除会话', scene);
      case 'dlg-chat-delete':
        await tapText(tester, 'Travis Barker', scene);
        await tapTip(tester, '更多', scene);
        await tapText(tester, '删除这段对话', scene);
      case 'dlg-history-clear':
        await tapTip(tester, '文件', scene);
        await tapText(tester, '清空', scene);
      case 'dlg-cert-setup':
        // 证书没就位时这一行点开是「生成证书」的确认框；就位后同一行点开
        // 的是指纹详情。两条路共用一个 onTap，各采一次才知道分叉没走错。
        await tapTip(tester, '设置', scene);
        await tapRow(tester, '加密传输', scene);
      case 'dlg-contact-delete':
        await tapText(tester, 'Travis Barker', scene);
        await tapTip(tester, '联系人资料', scene);
        // 900×600 下资料浮层要滚动才够得着这个按钮，不先滚到可见就会点
        // 到屏幕外的坐标，界面毫无反应，普查却「通过」。
        final Finder deleteConv = find.text('删除这段对话');
        await tester.ensureVisible(deleteConv.first);
        await tester.pumpAndSettle();
        await tester.tap(deleteConv.first);
        await tester.pumpAndSettle();
      // ---- 输入类 ----
      case 'dlg-edit-alias':
        await tapTip(tester, '设置', scene);
        await tapRow(tester, '设备名称', scene);
      case 'dlg-edit-username':
        await tapTip(tester, '设置', scene);
        await tapRow(tester, '识别用户名', scene);
      case 'dlg-edit-port':
        await tapTip(tester, '设置', scene);
        await tapSettingGroup(tester, 1, scene);
        await tapRow(tester, '监听端口', scene);
      case 'dlg-pin':
        // 这一行没有 onTap，开关自己带动作；「已设过 PIN」与「第一次设」
        // 走的是两条路，这里采的是第一次（要输入）那条。
        await tapTip(tester, '设置', scene);
        final Finder pinRow = find.ancestor(
            of: find.text('PIN 保护'), matching: find.byType(Row));
        final Finder pinSwitch = pinRow.evaluate().isEmpty
            ? find.byType(Switch)
            : find.descendant(of: pinRow.first, matching: find.byType(Switch));
        await tester.ensureVisible(pinSwitch.first);
        await tester.pumpAndSettle();
        await tester.tap(pinSwitch.first);
        await tester.pumpAndSettle();
      case 'dlg-fingerprint':
        // 证书就位后同一行点开的是指纹详情：一屏长串，最容易被窄窗硬切。
        state.certFingerprint =
            '42:df:24:cb:e1:a0:7d:3f:9b:6c:8e:5a:2d:4f:1b:73:'
            '0a:11:22:33:44:55:66:77:88:99:aa:bb:cc:dd:ee:ff';
        state.notifyListeners();
        await tester.pumpAndSettle();
        await tapTip(tester, '设置', scene);
        await tapRow(tester, '加密传输', scene);
      case 'dlg-pinned':
        // 条件行：只在真的固定过设备之后才出现，所以先用状态造两条记录。
        state.pinnedPeers[PeerTrust.keyOf('Mac mini', '192.168.1.24')] = PinnedPeer(
            alias: 'Mac mini', ip: '192.168.1.24', fingerprint: 'a' * 64, pinnedAtMs: 1);
        state.pinnedPeers[PeerTrust.keyOf('Tyler 的 iPhone', '192.168.1.30')] = PinnedPeer(
            alias: 'Tyler 的 iPhone', ip: '192.168.1.30', fingerprint: 'b' * 64, pinnedAtMs: 2);
        state.notifyListeners();
        await tester.pumpAndSettle();
        await tapTip(tester, '设置', scene);
        await tapRow(tester, '固定指纹', scene);      case 'dlg-trust-pick':
        // 白名单添加：候选只认「有稳定标识且还没在名单里」，一条都没有时
        // 会退化成提示。seeded 的三台设备正好都是候选，采的是列表那张脸。
        await tapTip(tester, '设置', scene);
        await tapSettingGroup(tester, 2, scene);
        final Finder addTrusted = find.text('＋ 添加设备');
        await tester.ensureVisible(addTrusted.first);
        await tester.pumpAndSettle();
        await tester.tap(addTrusted.first);
        await tester.pumpAndSettle();
      case 'dlg-resume-clear':
        // 条件行 + 危险确认，两步都得走真界面：容量数字是 `Format.bytes`
        // 现算的，正文长短随它变，窄窗最容易在这里露出第三行。
        await tapTip(tester, '设置', scene);
        await tapSettingGroup(tester, 2, scene);
        await tapRow(tester, '续传缓存', scene);
      case 'sheet-attachment-actions':
        // 多附件消息的二级入口：消息菜单里的「附件操作」点开才是这一层。
        // 走触屏长按（position 为空 → 底部弹层），也正是 2.6.5 补的那条路：
        // 纯附件消息没有气泡，补之前长按在附件卡上完全没反应，这一层因此
        // 既上不了屏、也没有任何入口能从界面到达。
        await tapText(tester, 'Travis Barker', scene);
        final Finder bundleCount = find.textContaining('共 ');
        if (bundleCount.evaluate().isEmpty) {
          _issue('probe-miss', scene, '会话里没有折叠的附件卡');
          return;
        }
        await tester.ensureVisible(bundleCount.last);
        await tester.pumpAndSettle();
        await tester.longPress(bundleCount.last);
        await tester.pumpAndSettle();
        await tapText(tester, '附件操作', scene);
      case 'dlg-attachment-preview':
        // 附件预览读的是 `Image.file`，造坏文件只会采到「图片坏了」的占位，
        // 所以数据里落了一张真的 1×1 PNG（见 seeded 的 attachment 档）。
        // 单图附件只有缩略图本身可点——文件名那行在外面，点它没反应。
        await tapText(tester, 'Travis Barker', scene);
        final Finder thumb = find.descendant(
          of: find.byWidgetPredicate(
              (Widget w) => w.runtimeType.toString() == 'AttachmentBundle'),
          matching: find.byType(Image),
        );
        if (thumb.evaluate().isEmpty) {
          _issue('probe-miss', scene, '会话里没有可点的图片附件');
          return;
        }
        await tester.ensureVisible(thumb.first);
        await tester.pumpAndSettle();
        // 缩略图必须是「真文件图」：路径没造出来时这里会退化成占位图，
        // 照样有 Image 可点，看着像采到了预览，其实点开是「图片不在了」。
        final ImageProvider<Object> provider =
            tester.widget<Image>(thumb.first).image;
        final ImageProvider<Object> raw = provider is ResizeImage
            ? provider.imageProvider
            : provider;
        if (raw is! FileImage) {
          _issue('probe-miss', scene,
              '缩略图不是真文件图（${provider.runtimeType}）');
          return;
        }
        await tester.tap(thumb.first);
        await tester.pumpAndSettle();
    }
  }

  for (final String theme in <String>['light', 'dark']) {
    for (final List<Object> w in <List<Object>>[
      <Object>['1440', const Size(1440, 900)],
      <Object>['1024', const Size(1024, 768)],
      // 窄桌面取 900×600，而不是随手写个 420：三个桌面平台的窗口都锁了
      // 最小 900×600（windows/runner/flutter_window.cpp 的 kMinWindowWidth、
      // macos MainFlutterWindow 的 contentMinSize、linux my_application.cc 的
      // geometry.min_width），900 以下在真机上根本拖不出来。早先这里写 420，
      // 采到的是「三栏被压成 29px 的聊天区」这种造不出来的状态，白记两条 P1。
      <Object>['900', const Size(900, 600)],
    ]) {
      final String widthName = w[0] as String;
      final Size size = w[1] as Size;

      testWidgets('$widthName/$theme 页面普查', (WidgetTester tester) async {
        DesktopService.debugSetDesktopPlatform(DesktopPlatform.windows);
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = size;
        try {
          for (final String scene in pages) {
            await shot(tester, scene, widthName, theme,
                stateFor(scene),
                (AppState state) => actPage(tester, scene, state));
          }
        } finally {
          DesktopService.debugSetDesktopPlatform(null);
          tester.view.reset();
        }
      }, timeout: const Timeout(Duration(minutes: 8)));
    }
  }

  for (final String theme in <String>['light', 'dark']) {
    for (final List<Object> w in <List<Object>>[
      <Object>['1440', const Size(1440, 900)],
      <Object>['900', const Size(900, 600)],
    ]) {
      final String widthName = w[0] as String;
      final Size size = w[1] as Size;

      testWidgets('$widthName/$theme 弹层普查', (WidgetTester tester) async {
        DesktopService.debugSetDesktopPlatform(DesktopPlatform.windows);
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = size;
        try {
          for (final String scene in overlays) {
            await shot(tester, scene, widthName, theme, seeded(),
                (AppState state) => actOverlay(tester, scene, state));
          }
          expectOverlayOpened();
        } finally {
          DesktopService.debugSetDesktopPlatform(null);
          tester.view.reset();
        }
      }, timeout: const Timeout(Duration(minutes: 8)));
    }
  }

  // 弹层补采（2.5.31）：19 个界面单元按类补齐，桌面两档各跑一遍。
  for (final String theme in <String>['light', 'dark']) {
    for (final List<Object> w in <List<Object>>[
      <Object>['1440', const Size(1440, 900)],
      <Object>['900', const Size(900, 600)],
    ]) {
      final String widthName = w[0] as String;
      final Size size = w[1] as Size;

      testWidgets('$widthName/$theme 弹层补采（确认/选择/输入）',
          (WidgetTester tester) async {
        DesktopService.debugSetDesktopPlatform(DesktopPlatform.windows);
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = size;
        try {
          for (final String scene in overlaysDeep) {
            // 弹层也按场景后缀造数：`-empty` / `-many` / `-long` 各给一份数据。
            await shot(tester, scene, widthName, theme, stateFor(scene),
                (AppState state) => actOverlayDeep(tester, scene, state));
          }
          expectOverlayOpened();
        } finally {
          DesktopService.debugSetDesktopPlatform(null);
          tester.view.reset();
        }
      }, timeout: const Timeout(Duration(minutes: 12)));
    }
  }

  for (final String theme in <String>['light', 'dark']) {
    testWidgets('420p/$theme 弹层补采（手机分支）', (WidgetTester tester) async {
      DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(420, 900);
      try {
        for (final String scene in overlaysPhone) {
          await shot(tester, scene, '420p', theme, seeded(),
              (AppState state) => actOverlayDeep(tester, scene, state));
        }
        expectOverlayOpened();
      } finally {
        DesktopService.debugSetDesktopPlatform(null);
        tester.view.reset();
      }
    }, timeout: const Timeout(Duration(minutes: 6)));
  }

  // 真手机形态：420 宽 + android 平台，壳层会换成底栏；上一轮只跑了
  // windows override 的「窄桌面」，手机档其实没覆盖。
  for (final String theme in <String>['light', 'dark']) {
    testWidgets('420p/$theme 手机普查', (WidgetTester tester) async {
      DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(420, 900);
      try {
        for (final String scene in pages) {
          await shot(tester, scene, '420p', theme,
              stateFor(scene),
              (AppState state) => actPage(tester, scene, state));
        }
      } finally {
        DesktopService.debugSetDesktopPlatform(null);
        tester.view.reset();
      }
    }, timeout: const Timeout(Duration(minutes: 8)));
  }

  // 传输页（2.6.3）：唯一必须靠真链路才采得到的页——真 socket、真字节、
  // 真进度。四个档位各跑一遍，是因为这一页的宽度行为最极端：环形固定 210，
  // 统计行两列、文件行三列，900×600 下纵向还要塞下环形 + 统计 + 列表。
  for (final String theme in <String>['light', 'dark']) {
    for (final List<Object> w in <List<Object>>[
      <Object>['1440', const Size(1440, 900)],
      <Object>['1024', const Size(1024, 768)],
      <Object>['900', const Size(900, 600)],
    ]) {
      final String widthName = w[0] as String;
      final Size size = w[1] as Size;

      testWidgets('$widthName/$theme 传输页真实链路普查', (WidgetTester tester) async {
        DesktopService.debugSetDesktopPlatform(DesktopPlatform.windows);
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = size;
        try {
          for (final String scene in transferPages) {
            await shot(tester, scene, widthName, theme, stateFor(scene),
                (AppState state) => actTransfer(tester, scene, state));
          }
        } finally {
          DesktopService.debugSetDesktopPlatform(null);
          tester.view.reset();
        }
      }, timeout: const Timeout(Duration(minutes: 10)));
    }
  }

  for (final String theme in <String>['light', 'dark']) {
    testWidgets('420p/$theme 传输页真实链路普查', (WidgetTester tester) async {
      DesktopService.debugSetDesktopPlatform(DesktopPlatform.mobile);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(420, 900);
      try {
        for (final String scene in transferPages) {
          await shot(tester, scene, '420p', theme, stateFor(scene),
              (AppState state) => actTransfer(tester, scene, state));
        }
      } finally {
        DesktopService.debugSetDesktopPlatform(null);
        tester.view.reset();
      }
    }, timeout: const Timeout(Duration(minutes: 10)));
  }

  testWidgets('令牌对比度（WCAG AA）', (WidgetTester tester) async {
    final List<Map<String, Object?>> rows = <Map<String, Object?>>[];
    void pair(String name, Color fg, Color bg, String theme) {
      final double ratio = contrastRatio(fg, bg);
      rows.add(<String, Object?>{
        'theme': theme,
        'pair': name,
        'ratio': double.parse(ratio.toStringAsFixed(2)),
        'pass': ratio >= 4.5,
      });
      if (ratio < 4.5) {
        debugPrint('CONTRAST|$theme|$name|${ratio.toStringAsFixed(2)}|FAIL');
      }
    }

    // 三级文字、强调色、链接蓝都按主题取两支：探针读的就是令牌里的那两支，
    // 不另写一份副本，否则改了令牌这里还在测旧值。
    const Color tertiaryLight =
        Color.fromRGBO(0, 0, 0, WispColors.lightTertiaryOpacity);
    const Color tertiaryDark =
        Color.fromRGBO(255, 255, 255, WispColors.darkTertiaryOpacity);
    pair('text/surface', WispColors.lightText, WispColors.lightSurface, 'light');
    pair('text/bubble', WispColors.lightText, WispColors.lightBubble, 'light');
    pair('secondary/surface', WispColors.lightTextSecondary,
        WispColors.lightSurface, 'light');
    pair('secondary/bubble', WispColors.lightTextSecondary,
        WispColors.lightBubble, 'light');
    pair('tertiary/surface', tertiaryLight, WispColors.lightSurface, 'light');
    pair('tertiary/bubble', tertiaryLight, WispColors.lightBubble, 'light');
    pair('tertiary/field', tertiaryLight, WispColors.lightField, 'light');
    pair('accent/surface', WispColors.accentGreenLight, WispColors.lightSurface,
        'light');
    pair('accent/field', WispColors.accentGreenLight, WispColors.lightField,
        'light');
    pair('accent/chrome', WispColors.accentGreenLight, WispColors.lightChrome,
        'light');
    pair('onAccent/accent', WispColors.onAccentLight, WispColors.accentGreenLight,
        'light');
    pair('link/surface', WispColors.linkBlueLight, WispColors.lightSurface,
        'light');
    pair('link/field', WispColors.linkBlueLight, WispColors.lightField, 'light');
    // 语义色文字支（WA-30）：状态字、告警图标压三种面，外加填充支上的墨色。
    pair('danger/surface', WispColors.lightDangerText, WispColors.lightSurface,
        'light');
    pair('danger/bubble', WispColors.lightDangerText, WispColors.lightBubble,
        'light');
    pair('danger/field', WispColors.lightDangerText, WispColors.lightField,
        'light');
    pair('success/surface', WispColors.lightSuccessText, WispColors.lightSurface,
        'light');
    pair('success/bubble', WispColors.lightSuccessText, WispColors.lightBubble,
        'light');
    pair('success/field', WispColors.lightSuccessText, WispColors.lightField,
        'light');
    pair('warning/surface', WispColors.lightWarnText, WispColors.lightSurface,
        'light');
    pair('warning/bubble', WispColors.lightWarnText, WispColors.lightBubble,
        'light');
    pair('warning/field', WispColors.lightWarnText, WispColors.lightField,
        'light');
    pair('onDanger/dangerFill', WispColors.onDangerLight,
        WispColors.lightDangerFill, 'light');

    pair('text/surface', WispColors.darkText, WispColors.darkSurface, 'dark');
    pair('text/bubble', WispColors.darkText, WispColors.darkBubble, 'dark');
    pair('secondary/surface', WispColors.darkTextSecondary,
        WispColors.darkSurface, 'dark');
    pair('secondary/bubble', WispColors.darkTextSecondary,
        WispColors.darkBubble, 'dark');
    pair('tertiary/surface', tertiaryDark, WispColors.darkSurface, 'dark');
    pair('tertiary/bubble', tertiaryDark, WispColors.darkBubble, 'dark');
    pair('tertiary/field', tertiaryDark, WispColors.darkField, 'dark');
    pair('accent/surface', WispColors.accentGreenDark, WispColors.darkSurface,
        'dark');
    pair('accent/chrome', WispColors.accentGreenDark, WispColors.darkChrome,
        'dark');
    pair('onAccent/accent', WispColors.onAccentDark, WispColors.accentGreenDark,
        'dark');
    pair('link/surface', WispColors.linkBlueDark, WispColors.darkSurface, 'dark');
    pair('danger/surface', WispColors.darkDangerText, WispColors.darkSurface,
        'dark');
    pair('danger/bubble', WispColors.darkDangerText, WispColors.darkBubble, 'dark');
    pair('danger/field', WispColors.darkDangerText, WispColors.darkField, 'dark');
    pair('success/surface', WispColors.darkSuccessText, WispColors.darkSurface,
        'dark');
    pair('success/bubble', WispColors.darkSuccessText, WispColors.darkBubble,
        'dark');
    pair('success/field', WispColors.darkSuccessText, WispColors.darkField, 'dark');
    pair('warning/surface', WispColors.darkWarnText, WispColors.darkSurface,
        'dark');
    pair('warning/bubble', WispColors.darkWarnText, WispColors.darkBubble, 'dark');
    pair('warning/field', WispColors.darkWarnText, WispColors.darkField, 'dark');
    pair('onDanger/dangerFill', WispColors.onDangerDark,
        WispColors.darkDangerFill, 'dark');

    _report['contrast'] = rows;
    flush();
  });
}

// ---------------------------------------------------------------- census

final Map<String, dynamic> _report = <String, dynamic>{
  'version': '2.6.5',
  'commit': 'HEAD-2.6.5',
  'standard': 'DPP-1.0 1.38.1',
  'runs': <Map<String, Object?>>[],
};

/// 弹层普查里「该开出一层却没开出」的场景（scene@width/theme）。
///
/// 早先这类缺口只 `debugPrint` 留证、不判红：触发点落空后普查照常输出一份
/// 主界面读数，数字全绿而弹层根本没上屏（WA-54）。现在收进收集器，在弹层
/// 测试末尾硬判空；夹具内联造数的条件场景（固定指纹 / 信任候选 / 附件）也按
/// 确定性对待——夹具没造出所需数据属于夹具回归，同样要红。
final List<String> _overlayMiss = <String>[];

List<Map<String, Object?>> get _runs =>
    _report['runs'] as List<Map<String, Object?>>;

const Set<String> _interactive = <String>{
  'InkWell',
  'GestureDetector',
  'IconButton',
  'TextButton',
  'FilledButton',
  'OutlinedButton',
  'ElevatedButton',
  'MenuItemButton',
  'Checkbox',
  'Switch',
  'PopupMenuButton<String>',
  'ListTile',
};

void census(
    WidgetTester tester, String scene, String width, String theme) {
  // 根取 MaterialApp：弹层与抽屉挂在 Navigator 的 Overlay 上，不在 HomeShell 子树里。
  final Finder rootFinder = find.byType(MaterialApp);
  if (rootFinder.evaluate().isEmpty) {
    _issue('scene-empty', scene, 'no MaterialApp');
    return;
  }
  final Element root = rootFinder.evaluate().first;
  final Size view = tester.view.physicalSize;
  final Rect screen = Rect.fromLTWH(0, 0, view.width, view.height);

  int elements = 0;
  int texts = 0;
  int interactive = 0;
  int covered = 0;
  int trunc = 0;
  // 2.6.1 口径：背景盒不算元素，但要把剔除掉的个数记下来（不然「元素
  // 从 5322 掉到 3000」看着像是少采了一半）；独立图标/图片单独记一桶。
  int decor = 0;
  int icons = 0;
  final List<String> orphans = <String>[];
  final List<String> iconList = <String>[];
  final Set<String> orphanSeen = <String>{};
  final List<String> smallTap = <String>[];
  final List<String> smallFont = <String>[];
  final List<String> labelFont = <String>[];
  final List<String> unlabeled = <String>[];
  final List<String> exemptUnlabeled = <String>[];
  final List<String> exemptTap = <String>[];
  final List<String> exemptIcon = <String>[];
  final List<String> exemptGraphic = <String>[];
  final List<String> centerOff = <String>[];
  // J5 命中的纯图标按钮数（与居中偏差分开记）：只报 centerOff=0 看不出判据
  // 到底扫到了几个图标钮，正例样本为 0 会被误读成「居中全合格」。
  int j5Subjects = 0;
  final List<String> gapZero = <String>[];
  // J4 豁免过哪些「岛」：按「族名|首尾标签|岛内兄弟数」去重，报告里的豁免数量
  // 必须能和分族判据一一对上，否则「豁免」就成了藏红的地方。
  final Set<String> exemptGap = <String>{};
  // J9：溢出但没有省略号。`didExceedMaxLines` 只说明「被裁了」，裁得体不体面
  // 要看 overflow：clip 是硬切（字被切一半、用户看不出还有内容），ellipsis 才
  // 是可读的省略。超长态如果没有这条判据，「截断只统计不判红」会把这一整类
  // 缺陷报成一条无害的数字。
  final List<String> clipHard = <String>[];
  // J10/J11 用：这一场景里所有可见文字，判「有没有下一步」和「有没有把
  // 原始异常甩给用户」都只能对着实际渲染出来的字说话。
  final List<String> allText = <String>[];

  void walk(Element e, bool inHit) {
    final Widget w = e.widget;
    if (w is Offstage && w.offstage) return;
    if (w is Visibility && !w.visible) return;
    final bool hitHere = _interactive.contains(w.runtimeType.toString());

    final RenderObject? ro = e.renderObject;
    if (ro is RenderBox && ro.hasSize && ro.attached && !ro.size.isEmpty) {
      final Rect rect = ro.localToGlobal(Offset.zero) & ro.size;
      if (rect.overlaps(screen) && rect.width > 1 && rect.height > 1) {
        final String type = w.runtimeType.toString();
        final bool isGlyph = ro is RenderParagraph &&
            (ro.text.style?.fontFamily == 'WispIcons' ||
                ro.text.style?.fontFamily == 'MaterialIcons');
        final bool isText = ro is RenderParagraph && !isGlyph;
        final bool isHit = hitHere && !inHit;
        // 元素分母的口径（2.6.1）：覆盖率回答的是「这段界面里，有没有哪个
        // 视觉单元是读屏和肉眼都抓不到的」。能当单元的只有三类——文字、
        // 可点件、独立图形（图片 / 自绘插画）。两样东西被剔出去：
        //  · 背景盒（`DecoratedBox`）：每张卡片、每条分隔面都是一个盒子，
        //    旧口径把 5150 个盒子算成元素，覆盖率被稀释到六成多，而真正要
        //    问的那件事被淹掉了；
        //  · 图标字形（`Icon` 渲染出的字形）：图标不是独立单元，它是所在
        //    按钮/行的图形标签，由 J5 居中、J6 标签、J13 图形标签分别管；
        //    把它算进分母，等于让每个图标都被问一遍「你自己有没有标签」。
        if (w is DecoratedBox) decor++;
        // 输入框边框、滚动条也是 CustomPaint，但它们是控件的壳体不是内容。
        final bool chromePaint = w is CustomPaint &&
            (pathOf(e).contains('_Decorator') ||
                pathOf(e).contains('_BorderContainer') ||
                pathOf(e).contains('Scrollbar'));
        if (chromePaint) decor++;
        if (isGlyph) {
          icons++;
          // 不判红，但要分得清「有意无标签」和「漏了标签」：
          //  · 在带文字的容器里（按钮、行、卡片头、空态）——图标只是那句话
          //    的图形注脚，补标签反而会让读屏念两遍；
          //  · 空态插画、输入框里的装饰——旁边就有标题或 placeholder。
          // 这两种登记豁免族，剩下的才进 ICON 清单。
          if (!inHit) {
            final String sem = _semanticLabel(e);
            if (sem.isEmpty) {
              final String why = _decoReason(e, pathOf(e));
              final String key = '${rect.width.toStringAsFixed(0)}×'
                  '${rect.height.toStringAsFixed(0)}';
              if (why.isNotEmpty) {
                if (orphanSeen.add('$scene|deco|$key')) {
                  exemptIcon.add('$key $why');
                }
              } else if (orphanSeen.add('$scene|icon|$key')) {
                iconList.add('$key ← ${pathOf(e)}');
              }
            }
          }
        }
        final bool isGraphic = w is Image ||
            (w is CustomPaint && !chromePaint && rect.width >= 24 &&
                rect.height >= 24);
        // 图形和字形一样分两种：旁边有字的只是「注脚图形」（环形里的品牌
        // 标记挨着百分比、空态插画挨着标题），读屏念旁边那句就够了；只有
        // 四周无字、独立表意的才是「内容图形」，必须自带标签。
        //
        // 2.6.3 才补上这条：传输页环形中间那个 WispT1Icon 是 Image 不是字形，
        // 早先直接被算成孤立图形，于是 J13 报「无标签图形」、J14 报分子分母
        // 差一 —— 两条红其实是同一件事，而且都是口径没跟上。
        final String graphicWhy = isGraphic && !inHit && !_hasTextOrHit(e)
            ? _decoReason(e, pathOf(e))
            : '';
        final bool orphan =
            isGraphic && !inHit && !_hasTextOrHit(e) && graphicWhy.isEmpty;
        // 分母与分子必须同一口径（2.6.1 修订）：选区手柄这类框架自绘的可点件
        // 两边都不算，否则分母比分子多 4 个，覆盖率永远差一点点却查不出是谁。
        final bool chromeHit = isHit && inSelectionChrome(e);
        if (isText || (isHit && !chromeHit) || orphan) elements++;
        if (graphicWhy.isNotEmpty &&
            orphanSeen.add('$scene|gdeco|$type ${rect.width.toStringAsFixed(0)}')) {
          exemptGraphic.add(
              '${rect.width.toStringAsFixed(0)}×${rect.height.toStringAsFixed(0)} '
              '$graphicWhy');
        }

        if (isText) {
          texts++;
          covered++;
          final RenderParagraph p = ro;
          final String t = p.text.toPlainText().trim();
          if (t.isNotEmpty) allText.add(t);
          final double? fs = p.text.style?.fontSize;
          // DPP §7.4 的正文下限是 11，但标签自成一档（9.5–10.5，入表即可，
          // 不必等于缺陷）。早先把两者并成「<11 就红」，底栏「会话/文件」
          // 这类标签和索引字母全被当成小字正文误报；这里分开记。
          if (fs != null && fs > 0 && t.isNotEmpty) {
            if (fs < 9.5) {
              smallFont.add('${_clip(t)}@${fs.toStringAsFixed(1)}');
            } else if (fs < 11) {
              labelFont.add('${_clip(t)}@${fs.toStringAsFixed(1)}');
            }
          }
          if (p.didExceedMaxLines) {
            trunc++;
            // 截断只统计不判红（J3），但「哪一条被截、用什么方式截」必须留证：
            // 超长态下省略号和硬切看起来都是「少几个字」，不留证就只能靠猜。
            debugPrint('TRUNC|$scene|$width|$theme|${p.overflow.name}|'
                '${p.size.width.toStringAsFixed(0)}x'
                '${p.size.height.toStringAsFixed(0)}|${_clip(t)}');
          }
          if (p.didExceedMaxLines && p.overflow == TextOverflow.clip) {
            clipHard.add('${_clip(t)}@${p.size.width.toStringAsFixed(0)}×'
                '${p.size.height.toStringAsFixed(0)} ${pathOf(e)}');
          }
        }

        // 独立图形（图片 / 自绘插画）：既不在可点件里，也没有文字伴随。
        // 它能不能被读屏读出来，取决于有没有语义标签——有标签算已覆盖，
        // 没标签进清单，并且因为它是「内容图形」，J13 直接判红。
        if (orphan) {
          final String sem = _semanticLabel(e);
          if (sem.isNotEmpty) covered++;
          final String key = '$type ${rect.width.toStringAsFixed(0)}×'
              '${rect.height.toStringAsFixed(0)}';
          // 同一张页面里十个头像位长得一模一样，清单里只留一条，否则
          // 一条真缺陷会被几十条同形项埋掉。
          if (orphanSeen.add('$scene|$key')) {
            orphans.add('$key${sem.isEmpty ? '' : ' sem=$sem'} ← ${pathOf(e)}');
          }
          if (sem.isEmpty) {
            _issue('J13-unlabeledGraphic', scene, '$key ${pathOf(e)}');
          }
        }

        if (isHit && !inSelectionChrome(e)) {          interactive++;
          covered++;
          final double shortSide =
              rect.width < rect.height ? rect.width : rect.height;
          final bool touch = width.endsWith('p');
          final String size =
              '${rect.width.toStringAsFixed(1)}×${rect.height.toStringAsFixed(1)}';
          // A–Z 索引条是「一条连续的字母带」：26 个字母 × 触屏 32 会比窄手机
          // 的可用高度还高，按列表语义接合处理（DPP §4.5 豁免）。它在产品里
          // 挂了 Key('index-bar')，这里据此跳过，并记一条豁免而不是装作没看见。
          if (inIndexBar(e)) {
            exemptTap.add('$type $size ${_clip(labelOf(e))}');
          } else if (touch ? shortSide < 32 : shortSide < 24) {
            smallTap.add('$type $size ${_clip(labelOf(e))}');
          }
          final String label = labelOf(e);
          if (label.isEmpty) {
            if (inTitleBarDrag(e)) {
              exemptUnlabeled.add('$type $size ${_clip(labelOf(e))}');
            } else {
              unlabeled.add('$type $size ← ${pathOf(e)}');
            }
          }
          // J5 只对「盒子里只有一个字形」的图标按钮成立：文字 + 尾部小箭头
          // （排序「最新 ▾」）本来就不是居中的图标，按字形中心判会永远偏 17.75。
          if (rect.width >= 18 &&
              rect.width <= 48 &&
              rect.height >= 18 &&
              rect.height <= 48 &&
              !hasPlainText(e)) {
            RenderParagraph? glyph;
            void findGlyph(Element c) {
              final RenderObject? cro = c.renderObject;
              if (cro is RenderParagraph) {
                final String fam = cro.text.style?.fontFamily ?? '';
                if (fam == 'WispIcons' || fam == 'MaterialIcons') {
                  glyph ??= cro;
                }
              }
              c.visitChildElements(findGlyph);
            }

            e.visitChildElements(findGlyph);
            final RenderParagraph? g = glyph;
            if (g != null && g.hasSize) {
              j5Subjects++;
              final Rect gr = g.localToGlobal(Offset.zero) & g.size;
              final double dx = gr.center.dx - rect.center.dx;
              final double dy = gr.center.dy - rect.center.dy;
              if (dx.abs() > 0.75 || dy.abs() > 0.75) {
                centerOff.add(
                    '$type $size dx=${dx.toStringAsFixed(2)} dy=${dy.toStringAsFixed(2)} ${_clip(label)}');
              }
            }
          }
        }

        if (w is Flex) {
          final List<Element> kidEls = <Element>[];
          e.visitChildElements(kidEls.add);
          final bool horizontal = w.direction == Axis.horizontal;
          final double parentSpan =
              horizontal ? ro.size.width : ro.size.height;
          final double parentCross =
              horizontal ? ro.size.height : ro.size.width;
          final List<Element> hitEls = <Element>[];
          final List<Rect> hitRects = <Rect>[];
          for (final Element kid in kidEls) {
            final Rect? hit = hitRectOf(kid);
            if (hit == null) continue;
            hitEls.add(kid);
            hitRects.add(hit);
          }
          final List<double> spans = <double>[];
          final List<double> gaps = <double>[];
          for (int i = 0; i < hitRects.length; i++) {
            final Rect hit = hitRects[i];
            spans.add(horizontal ? hit.width : hit.height);
            gaps.add(i == 0
                ? 0
                : (horizontal
                    ? hit.left - hitRects[i - 1].right
                    : hit.top - hitRects[i - 1].bottom));
          }
          // 只在「彼此贴着的一岛」内部判零间距：整行可点件当一组喂给等宽判据
          // 会被远端兄弟污染（头部 48 返回键 ↔ 右侧三枚 32 动作簇）。
          for (final List<int> island in gapIslands(
            spans: spans,
            gaps: gaps,
            parentSpan: parentSpan,
          )) {
            final List<double> islandSpans = <double>[];
            final List<double> islandCrosses = <double>[];
            final List<bool> islandTappable = <bool>[];
            final List<bool> islandHasText = <bool>[];
            final List<String> islandLabels = <String>[];
            for (final int idx in island) {
              final Rect hit = hitRects[idx];
              islandSpans.add(horizontal ? hit.width : hit.height);
              islandCrosses.add(horizontal ? hit.height : hit.width);
              islandTappable.add(hasInteractive(hitEls[idx]));
              islandHasText.add(hasPlainText(hitEls[idx]));
              islandLabels.add(labelOf(hitEls[idx]));
            }
            final String pair =
                '${_clip(islandLabels.first)}|${_clip(islandLabels.last)}';
            for (int k = 1; k < island.length; k++) {
              final double gap = gaps[island[k]];
              if (gap > 4 || gap <= -1) continue;
              final String? family = gapFamily(GapFacts(
                direction: w.direction.name,
                gap: gap,
                spans: islandSpans,
                crosses: islandCrosses,
                tappable: islandTappable,
                hasText: islandHasText,
                labels: islandLabels,
                parentSpan: parentSpan,
                parentCross: parentCross,
              ));
              final String detail =
                  '${w.direction.name} gap=${gap.toStringAsFixed(1)} $pair'
                  '${island.length > 2 ? ' x${island.length}' : ''}';
              if (family != null) {
                if (exemptGap.add('$family|$pair|${island.length}')) {
                  debugPrint('EXEMPT|J4-gapZero|$scene@$width|$family|$detail');
                }
              } else {
                gapZero.add(detail);
              }
            }
          }
        }
      }
    }
    e.visitChildElements((Element c) => walk(c, inHit || hitHere));
  }

  walk(root, false);

  final String at = '$scene@$width';
  // J14：分母比分子多，说明有元素被算进分母却没有「可判读」的归属。
  // 覆盖率从此不可信——先查口径，再查界面。
  if (elements > covered) {
    _issue('J14-coverMiss', at, 'elements=$elements covered=$covered');
  }
  for (final String s in smallTap) {
    _issue('J2-tapSmall', at, s);
  }
  for (final String s in exemptTap) {
    debugPrint('EXEMPT|J2-tapSmall|$at|$s');
  }
  for (final String s in exemptIcon) {
    debugPrint('EXEMPT|J13-decoIcon|$at|$s');
  }
  for (final String s in exemptGraphic) {
    debugPrint('EXEMPT|J13-decoGraphic|$at|$s');
  }
  for (final String s in labelFont) {
    debugPrint('LABEL|$at|$s');
  }
  for (final String s in smallFont) {
    _issue('J1-fontSmall', at, s);
  }
  for (final String s in unlabeled) {
    _issue('J6-unlabeled', at, s);
  }
  for (final String s in exemptUnlabeled) {
    debugPrint('EXEMPT|J6-titleBarDrag|$at|$s');
  }
  for (final String s in centerOff) {
    _issue('J5-centerOff', at, s);
  }
  for (final String s in gapZero) {
    _issue('J4-gapZero', at, s);
  }
  for (final String s in clipHard) {
    _issue('J9-clipHard', at, s);
  }
  // J10/J11 错误态：失败之后必须有下一步，且不许把原始异常甩给用户。
  //
  // J10 只在「原位就能给出下一步」的两页上判：聊天页的失败气泡本身带
  // 「发送失败，点这里重试」，文件页的「再次发送」在记录动作里（场景已经
  // 点开这一层）。会话列表的失败态只给红色预览与说明，下一步是点进会话，
  // 不按「缺下一步」记——口径写进台账，免得下次把这一页也判红。
  if (scene.endsWith('-failed') || scene.contains('-failed-')) {
    const List<String> nextWords = <String>['重试', '重新发送', '再次发送', '重新扫描'];
    const List<String> rawWords = <String>[
      'Exception',
      'SocketException',
      'TimeoutException',
      'HandshakeException',
      'errno',
      'OS Error',
    ];
    final List<String> nextHits = <String>[
      for (final String t in allText)
        if (nextWords.any(t.contains)) t,
    ];
    final List<String> rawHits = <String>[
      for (final String t in allText)
        if (rawWords.any(t.contains)) t,
    ];
    final String tips = _tooltips();
    final bool inPlace =
        scene.startsWith('chat-failed') || scene.startsWith('history-failed');
    if (inPlace &&
        nextHits.isEmpty &&
        !nextWords.any((String w) => tips.contains(w))) {
      _issue(
          'J10-noNextStep',
          at,
          '失败态没有任何下一步入口；可见文字=${_clip(allText.join(" / "))}');
    }
    for (final String r in rawHits) {
      _issue('J11-rawError', at, _clip(r));
    }
    // J12：失败必须写成字，不能只靠颜色。色觉障碍用户看红字与黑字只差明度，
    // 一页失败态里若没有任何「失败 / 未送达 / 中断」字样，状态就等于没标。
    const List<String> stateWords = <String>[
      '失败',
      '未送达',
      '中断',
      '异常',
      '超时',
    ];
    final List<String> stateHits = <String>[
      for (final String t in allText)
        if (stateWords.any(t.contains)) t,
    ];
    if (stateHits.isEmpty) {
      _issue('J12-colorOnlyState', at,
          '失败态只靠颜色，没有文字状态；可见文字=${_clip(allText.join(" / "))}');
    }
    debugPrint('ERRSTATE|$scene|$width|$theme|next=${nextHits.length}'
        '|raw=${rawHits.length}|state=${stateHits.length}'
        '|hits=${_clip(nextHits.join(","))}|tips=${_clip(tips)}');
  }
  final int chatPages = find
      .byWidgetPredicate((Widget w) => w.runtimeType.toString() == 'ChatPage')
      .evaluate()
      .length;
  final List<String> hints = <String>[];
  for (final Element e in find.byType(TextField).evaluate()) {
    final String h = (e.widget as TextField).decoration?.hintText ?? '-';
    if (!hints.contains(h)) hints.add(h);
  }
  debugPrint('TIPS|$scene|$width|$theme|chatPage=$chatPages'
      '|fields=${hints.join(",")}'
      '|${_tooltips()}');
  debugPrint('CENSUS|$scene|$width|$theme|elements=$elements|texts=$texts'
      '|interactive=$interactive|covered=$covered|tapSmall=${smallTap.length}'
      '|fontSmall=${smallFont.length}|trunc=$trunc|clipHard=${clipHard.length}'
      '|unlabeled=${unlabeled.length}'
      '|centerOff=${centerOff.length}|j5=$j5Subjects|gapZero=${gapZero.length}'
      '|gapExempt=${exemptGap.length}'
      '|decor=$decor|icons=$icons|orphan=${orphans.length}');
  for (final String o in orphans) {
    debugPrint('ORPHAN|$at|$o');
  }
  for (final String o in iconList) {
    debugPrint('ICON|$at|$o');
  }
  // 这一场景到底有没有弹层：对话框 / 菜单 / 弹层的条数。没有这一行，一个
  // 「触发点了但弹层没开」的场景会照常输出一份主界面的读数，看着全绿。
  // 泛型控件的 runtimeType 带尖括号（`PopupMenuItem<String>`），只比基名会
  // 永远匹配不上，所以用前缀。
  int byPrefix(String name) => find
      .byWidgetPredicate(
          (Widget w) => w.runtimeType.toString().startsWith(name))
      .evaluate()
      .length;
  // `Dialog` 与 `AlertDialog` 是两条独立类型：大图预览用的是前者，只数
  // AlertDialog 会把「预览已经开了」误判成「没开」。
  final int dialogs = find.byType(AlertDialog).evaluate().length +
      byPrefix('Dialog');
  debugPrint('LAYER|$scene|$width|$theme|dialog=$dialogs'
      '|menu=${byPrefix('PopupMenuItem')}'
      '|bar=${byPrefix('ModalBarrier')}'
      '|sheet=${byPrefix('BottomSheet')}');
  // 弹层场景必须真的开出一层。触发点错了目标时（点了名字而不是缩略图、
  // 按钮滚在屏幕外点了空坐标），普查会照常输出一份主界面的读数，数字全绿
  // 而弹层根本没开——2.6.4 第一次跑就在附件预览上这样漏过去了，所以这条
  // 从读数升级成判据。页面场景不受约束（它们本来就没有层）。
  final int layers = find.byType(AlertDialog).evaluate().length +
      byPrefix('Dialog') +
      byPrefix('PopupMenuItem') +
      byPrefix('BottomSheet');
  final bool expectsLayer = scene.startsWith('dlg-') ||
      scene.startsWith('sheet-') ||
      scene.startsWith('menu-');
  if (expectsLayer && layers == 0) {
    _issue('scene-empty', scene, '弹层场景没有开出任何一层');
    _overlayMiss.add('$scene@$width/$theme');
  }
  _runs.add(<String, Object?>{
    'scene': scene,
    'width': width,
    'theme': theme,
    'elements': elements,
    'texts': texts,
    'interactive': interactive,
    'covered': covered,
    'tapSmall': smallTap.length,
    'fontSmall': smallFont.length,
    'trunc': trunc,
    'clipHard': clipHard.length,
    'unlabeled': unlabeled.length,
    'centerOff': centerOff.length,
    'j5Subjects': j5Subjects,
    'gapZero': gapZero.length,
    'decor': decor,
    'icons': icons,
    'orphan': orphans.length,
  });
  flush();
}

/// 子树里有没有文字或可点件：有的话，这颗图标/图片只是它们的装饰或图标位，
/// 不该另算一个独立视觉元素。
bool _hasTextOrHit(Element e) {
  bool found = false;
  void scan(Element x) {
    if (found) return;
    final Widget w = x.widget;
    if (w.runtimeType.toString() == 'RenderParagraph') return;
    if (w is RichText) {
      final InlineSpan s = w.text;
      final String fam = s.style?.fontFamily ?? '';
      if (fam != 'WispIcons' && fam != 'MaterialIcons') found = true;
      return;
    }
    if (isInteractiveType(w.runtimeType.toString())) {
      found = true;
      return;
    }
    x.visitChildElements(scan);
  }

  e.visitChildElements(scan);
  return found;
}

/// 真文件：写到系统临时目录，`SenderService` 读的是磁盘上的字节。
/// 尺寸刻意不取整数兆——取整容易掩盖「按块发送 + 除不尽」这一类错位。
// 1×1 全透明 PNG 的完整字节。附件预览走 `Image.file` 真解码，用随机字节
// 只会落到「图片打不开」的占位，采不到正常运行态。
const List<int> _kPng1x1 = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, //
  0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, //
  0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, //
  0x0D, 0x0A, 0x2D, 0xB4, //
  0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, //
  0xAE, 0x42, 0x60, 0x82,
];

Directory? _probeTransferDir;

Future<List<TransferFile>> probeTransferFiles(String scene) async {
  final Directory dir = _probeTransferDir ??=
      await Directory.systemTemp.createTemp('wisp-probe-transfer');
  Future<TransferFile> make(String name, int size, String mime) async {
    final File file = File('${dir.path}${Platform.pathSeparator}$name');
    if (!file.existsSync()) {
      await file.writeAsBytes(List<int>.filled(size, 7), flush: false);
    }
    return TransferFile(
      id: file.path,
      name: name,
      size: size,
      path: file.path,
      mime: mime,
    );
  }

  if (scene == 'transfer-long') {
    return <TransferFile>[
      await make(
          'IMG_20261219_143012_edited_final_version_backup_with_very_long_unbroken_token.png',
          8388608 + 77,
          'image/png'),
    ];
  }
  if (scene == 'transfer-many') {
    final List<TransferFile> many = <TransferFile>[];
    for (int i = 1; i <= 6; i++) {
      many.add(await make(
          '第$i季度交付物.zip', 1572864 + i * 1024, 'application/zip'));
    }
    return many;
  }
  return <TransferFile>[
    await make('backpack-design-final-v3.png', 6291456, 'image/png'),
    await make('会议记录.pdf', 8388608 + 333, 'application/pdf'),
  ];
}

/// 这颗图标为什么「可以不给自己贴标签」。返回空串表示它确实该有标签。
///
/// 判定只看结构，不猜语义：图标与文字同处一个容器，读屏念那句话就够了；
/// 空态插画、输入框里的装饰图标同理。真正孤立、旁边没有字的图标才进清单。
String _decoReason(Element e, String path) {
  if (path.contains('EmptyState')) return '空态插画（旁边是标题与说明）';
  if (path.contains('InputDecorator')) return '输入框装饰（有 placeholder）';
  // 往上 16 层认「它挂在谁身上」——按钮、空态、输入框各有各的负责人。
  // 16 层不是拍的：`IconButton` 的内建结构从字形往上数正好在第 11 层，
  // 只找 10 层会集体认不出来。
  final List<Element> ancestors = <Element>[];
  e.visitAncestorElements((Element a) {
    ancestors.add(a);
    return ancestors.length < 16;
  });
  for (final Element a in ancestors) {
    final String t = a.widget.runtimeType.toString();
    if (t == 'EmptyState') return '空态插画（旁边是标题与说明）';
    if (t == 'InputDecorator') return '输入框装饰（有 placeholder）';
    if (t == 'IconButton' || t == 'TextButton' || t == 'FilledButton' ||
        t == 'OutlinedButton' || t == 'MenuItemButton') {
      return '按钮图标（按钮本身走 J6）';
    }
  }
  // 退一步：这个图标旁边那一格是不是文字。判「同一层级」而不是「同一个小
  // 盒子」——用盒子尺寸界定是拍脑袋（底部导航的图标与文字同列，但整列有
  // 一整屏高），用层数界定也是拍脑袋（隔 10 层就够不到了）。
  return _textBeside(e, 0);
}

/// 从这个元素逐层往上爬，看「同一格里的其它兄弟」有没有文字。图标和文字
/// 同行或同列时，读屏念那句文字就够了，图标不必再自报一遍名字。
String _textBeside(Element e, int depth) {
  if (depth > 10) return '';
  Element? parent;
  e.visitAncestorElements((Element a) {
    parent = a;
    return false;
  });
  final Element? p = parent;
  if (p == null) return '';
  bool found = false;
  void scan(Element x) {
    if (found) return;
    final Widget w = x.widget;
    if (w is RichText) {
      final String fam = w.text.style?.fontFamily ?? '';
      if (fam != 'WispIcons' && fam != 'MaterialIcons') found = true;
      return;
    }
    x.visitChildElements(scan);
  }

  p.visitChildElements((Element c) {
    if (identical(c, e)) return;
    scan(c);
  });
  if (found) return '行内注脚（同一格里有文字）';
  return _textBeside(p, depth + 1);
}

/// 这颗独立图形的语义标签：自己或祖先上挂的 `Semantics.label`，或 tooltip。
/// 读屏念得出来才算「已覆盖」，否则进 ORPHAN 清单。
String _semanticLabel(Element e) {
  String out = '';
  void scan(Element x) {
    if (out.isNotEmpty) return;
    final Widget w = x.widget;
    if (w is Semantics) {
      final String? l = w.properties.label;
      if (l != null && l.trim().isNotEmpty) {
        out = l.trim();
        return;
      }
    }
    if (w is Tooltip &&
        w.message != null &&
        w.message!.trim().isNotEmpty) {
      out = w.message!.trim();
      return;
    }
    x.visitChildElements(scan);
  }

  scan(e);
  if (out.isNotEmpty) return out;
  e.visitAncestorElements((Element a) {
    final Widget w = a.widget;
    if (w is Semantics) {
      final String? l = w.properties.label;
      if (l != null && l.trim().isNotEmpty) {
        out = l.trim();
        return false;
      }
    }
    if (w is Tooltip &&
        w.message != null &&
        w.message!.trim().isNotEmpty) {
      out = w.message!.trim();
      return false;
    }
    return true;
  });
  return out;
}

bool isInteractiveType(String type) =>
    _interactive.contains(type) ||
    type.startsWith('PopupMenuButton') ||
    type.startsWith('PopupMenuItem');

String _clip(String s) {
  final String one = s.replaceAll('\n', ' ').trim();
  return one.length > 16 ? one.substring(0, 16) : one;
}

String _tooltips() {
  final List<String> all = <String>[];
  for (final Element e in find.byType(Tooltip).evaluate()) {
    final String m = (e.widget as Tooltip).message ?? '';
    if (m.isNotEmpty && !all.contains(m)) all.add(m);
  }
  return all.join('/');
}

void _issue(String kind, String scene, String detail) {
  debugPrint('ISSUE|$kind|$scene|$detail');
}

/// 往上数几层，把祖先链拼出来——「无标签」这类判定光报类型和尺寸
/// 根本定位不到是哪颗控件（同一屏能有好几个 22×22 的 GestureDetector）。
String pathOf(Element e) {
  final List<String> out = <String>[];
  e.visitAncestorElements((Element a) {
    out.add(a.widget.runtimeType.toString());
    return out.length < 10;
  });
  return out.join('←');
}

/// 是否处在 A–Z 索引条里（产品侧挂了 `Key('index-bar')`）。
bool inIndexBar(Element e) {
  bool found = false;
  bool up(Element a) {
    if (found) return false;
    final Key? k = a.widget.key;
    if (k is ValueKey<String> && k.value.startsWith('index-bar')) {
      found = true;
      return false;
    }
    return true;
  }

  e.visitAncestorElements(up);
  return found;
}

/// 是不是自绘标题栏里的窗口拖曳区：它吃 pan/doubleTap 拖窗、最大化，
/// 不是动作按钮，无文字属正常，不计 J6 哑控件（WA-57）。
bool inTitleBarDrag(Element e) {
  bool found = false;
  bool up(Element a) {
    if (found) return false;
    final Key? k = a.widget.key;
    if (k is ValueKey<String> && k.value == 'title-bar') {
      found = true;
      return false;
    }
    return true;
  }

  e.visitAncestorElements(up);
  return found;
}

/// 是不是框架自己画的文本选择件（22×22 的句柄、放大镜等）。
///
/// 这些不是产品控件：用户碰不到第二个 22×22 的「按钮」，它们只在选中文字时
/// 浮出来，拿来判命中区、判有没有标签都是误判（2.5.27 第二轮实测）。
bool inSelectionChrome(Element e) {
  bool found = false;
  bool up(Element a) {
    final String t = a.widget.runtimeType.toString();
    if (t.contains('SelectionHandle') ||
        t.contains('SelectionOverlay') ||
        t.contains('Magnifier')) {
      found = true;
      return false;
    }
    return true;
  }

  e.visitAncestorElements(up);
  return found;
}

/// 子树里有没有「真文字」（排除图标字形）。
bool hasPlainText(Element e) {
  bool found = false;
  void walk(Element c) {
    if (found) return;
    final RenderObject? ro = c.renderObject;
    if (ro is RenderParagraph) {
      final String fam = ro.text.style?.fontFamily ?? '';
      if (fam != 'WispIcons' && fam != 'MaterialIcons') {
        if (ro.text.toPlainText().trim().isNotEmpty) {
          found = true;
          return;
        }
      }
    }
    c.visitChildElements(walk);
  }

  e.visitChildElements(walk);
  return found;
}

String labelOf(Element e) {
  final StringBuffer buf = StringBuffer();
  void add(String s) {
    final String t = s.trim();
    if (t.isEmpty || buf.toString().contains(t)) return;
    buf.write(t);
  }

  // 自己的语义标签取最近的祖先：`Switch` 外面包一层 `Semantics(label:)` 时，
  // 标签挂在父级，只往下找死活找不到，会把有标签的开关误报成「无标签」。
  int up = 0;
  e.visitAncestorElements((Element a) {
    final Widget w = a.widget;
    if (w is Semantics && (w.properties.label ?? '').isNotEmpty) {
      add(w.properties.label ?? '');
      return false;
    }
    up++;
    return up < 4;
  });

  void walk(Element c, bool inText) {
    final Widget w = c.widget;
    if (w is Text && !inText) add(w.data ?? '');
    if (w is RichText && !inText) add(w.text.toPlainText());
    if (w is Tooltip) add(w.message ?? '');
    if (w is Semantics && (w.properties.label ?? '').isNotEmpty) {
      add(w.properties.label ?? '');
    }
    final bool textish = inText || w is Text || w is RichText;
    c.visitChildElements((Element d) => walk(d, textish));
  }

  e.visitChildElements((Element c) => walk(c, false));
  return buf.toString().trim();
}

bool hasInteractive(Element e) {
  bool found = false;
  void walk(Element c) {
    if (found) return;
    if (_interactive.contains(c.widget.runtimeType.toString())) {
      found = true;
      return;
    }
    c.visitChildElements(walk);
  }

  walk(e);
  return found;
}

/// 这个子块「整块就是一个可点件」时返回它的热区矩形；否则返回 null。
///
/// 用来把「整宽列表行」与「岛状按钮」分开：前者的 0 间距属列表语义接合，
/// 后者的 0 间距才是 K7 要报的未论证间距。
Rect? hitRectOf(Element child) {
  final RenderObject? cro = child.renderObject;
  if (cro is! RenderBox || !cro.hasSize || cro.size.isEmpty) return null;
  final Rect outer = cro.localToGlobal(Offset.zero) & cro.size;
  if (_interactive.contains(child.widget.runtimeType.toString())) return outer;
  Rect? hit;
  void walk(Element d) {
    if (hit != null) return;
    if (_interactive.contains(d.widget.runtimeType.toString())) {
      final RenderObject? dro = d.renderObject;
      if (dro is RenderBox && dro.hasSize) {
        final Rect r = dro.localToGlobal(Offset.zero) & dro.size;
        if ((r.width - outer.width).abs() <= 1.5 &&
            (r.height - outer.height).abs() <= 1.5) {
          hit = r;
        }
      }
    }
    d.visitChildElements(walk);
  }

  child.visitChildElements(walk);
  return hit;
}

void flush() {
  try {
    final Directory dir = Directory('design/render-audit/2.5.27');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    File('${dir.path}/ui-audit-probe.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(_report),
    );
  } catch (e) {
    debugPrint('FLUSH-FAILED|$e');
  }
}

double contrastRatio(Color a, Color b) {
  final double la = _relLum(_over(a, b));
  final double lb = _relLum(b);
  final double hi = la > lb ? la : lb;
  final double lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Color _over(Color fg, Color bg) {
  final double a = fg.a;
  return Color.from(
    alpha: 1,
    red: fg.r * a + bg.r * (1 - a),
    green: fg.g * a + bg.g * (1 - a),
    blue: fg.b * a + bg.b * (1 - a),
  );
}

double _relLum(Color c) {
  double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}
