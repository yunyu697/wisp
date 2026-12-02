import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/models/contact.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/state/app_state.dart';

/// 联系人口径的回归用例。
///
/// 核心不变量：**发现不等于认识**。只被搜索到的设备留在「附近设备」；
/// 收发过消息、传完过一次文件，或用户手动保留，才进联系人簿。
const String _fp = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _fp2 = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const String _fp3 = 'cccccccccccccccccccccccccccccccc';

WispDevice _device(
  String fingerprint, {
  String alias = '客厅的 Mac mini',
  String ip = '192.168.1.42',
}) =>
    WispDevice(
      alias: alias,
      ip: ip,
      fingerprint: fingerprint,
      kind: DeviceKind.desktop,
    );

ChatMessage _message(String id) => ChatMessage(
      id: id,
      direction: MessageDirection.incoming,
      text: '有事找你',
      time: DateTime(2026, 12, 1, 10),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // AppState 会顺手落盘联系人/消息；测试里不需要真实偏好存储。
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('发现设备只进「附近」，不写联系人簿', () {
    final AppState state = AppState();
    state.acceptDeviceForTest(_device(_fp));

    expect(state.devices.length, 1, reason: '设备发现本身要照常工作');
    expect(state.contacts, isEmpty,
        reason: '一发现就入簿会让联系人页塞满从没说过话的设备');
  });

  test('收到第一条消息才入簿，状态是未保留', () {
    final AppState state = AppState();
    state.acceptDeviceForTest(_device(_fp));
    expect(state.contacts, isEmpty);

    state.receiveMessageForTest(IncomingMessage(
      id: 'm1',
      text: '在吗',
      time: DateTime(2026, 12, 2, 10, 30),
      sender: _device(_fp),
    ));

    expect(state.contacts.map((Contact c) => c.id), <String>[_fp]);
    expect(state.contacts.single.isTemporary, isTrue);
    expect(state.contactOf(_fp), isNotNull, reason: '会话分组要能读到状态');
  });

  test('传完一次文件也入簿', () {
    final AppState state = AppState();
    final TransferSession session = TransferSession(
      id: 's1',
      peerAlias: '客厅的 Mac mini',
      peerIp: '192.168.1.42',
      direction: TransferDirection.incoming,
      peerFingerprint: _fp,
      files: <TransferFile>[
        TransferFile(id: 'f1', name: '随手拍.jpg', size: 1024)..sent = 1024,
      ],
    )..status = TransferStatus.completed;

    state.finishSessionForTest(session);

    expect(state.contacts.single.id, _fp);
    expect(state.contacts.single.isTemporary, isTrue);
    expect(state.conversations.single.peerKey, _fp);
  });

  test('启动迁移：补上老会话的联系人，清掉从没往来的旧条目', () {
    final AppState state = AppState();
    state.contacts.addAll(<Contact>[
      // 旧版「发现即入簿」留下的：没有会话、没保留。按新口径从来不是联系人。
      Contact(id: _fp3, alias: '隔壁的电视', kind: DeviceKind.unknown),
      // 用户手动保留过：没有会话也必须留下。
      Contact(
        id: _fp2,
        alias: '书房 Windows',
        kind: DeviceKind.desktop,
        state: ContactState.kept,
      ),
    ]);
    // 老会话有消息，但联系人被删过：迁移要补回来。
    state.seedConversationForTest(Conversation(
      peerKey: _fp,
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[_message('m1')],
    ));

    state.reconcileContactsForTest();

    expect(state.contacts.any((Contact c) => c.id == _fp), isTrue,
        reason: '有消息的会话必须有联系人，否则分组又要回到「无身份」分支');
    expect(state.contacts.any((Contact c) => c.id == _fp3), isFalse,
        reason: '从没往来的临时条目要在升级时清掉');
    expect(state.contacts.any((Contact c) => c.id == _fp2), isTrue,
        reason: '保留的联系人一条都不能丢');
  });

  test('只有 IP 的老会话不写进联系人簿（不按地址认人）', () {
    final AppState state = AppState();
    state.seedConversationForTest(Conversation(
      peerKey: '192.168.1.90',
      peerAlias: '老版本设备',
      peerIp: '192.168.1.90',
      messages: <ChatMessage>[_message('m-ip')],
    ));

    state.reconcileContactsForTest();

    expect(state.contacts, isEmpty,
        reason: 'IP 会被下一台设备复用，写进联系人簿就等于把两条记录并错');
  });

  test('归档设备只是重新出现，不会自己跳回主列表', () {
    final AppState state = AppState();
    state.contacts.add(Contact(
      id: _fp,
      alias: '客厅的 Mac mini',
      kind: DeviceKind.desktop,
      state: ContactState.archived,
    ));

    state.acceptDeviceForTest(_device(_fp));

    expect(state.contacts.single.isArchived, isTrue,
        reason: '只有重新往来才该取消归档，单纯出现在附近不算');
  });
}
