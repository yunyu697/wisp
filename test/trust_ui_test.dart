// 2.7.0 的两道门必须在界面上真的挡住：
// 1. 对方证书变了 → 弹确认，选"先不发"时一条会话都不许建（默默发出去等于 TOFU 白做）；
// 2. 设置里的「固定指纹」要能看见、能解除，否则被误固定之后用户没有任何出口。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/trust_store.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/shell/home_shell.dart';

WispDevice _peer(String fingerprint) => WispDevice(
      alias: 'Mac mini',
      ip: '192.168.1.24',
      fingerprint: fingerprint,
      port: 1,
      https: false,
    );

final TransferFile _file = TransferFile(id: 'f1', name: 'a.bin', size: 16);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('证书变了且用户选「先不发」：返回阻断文案，不建会话', () async {
    final AppState state = AppState();
    state.pinnedPeers[PeerTrust.keyOf('Mac mini', '192.168.1.24')] = PinnedPeer(
      alias: 'Mac mini',
      ip: '192.168.1.24',
      fingerprint: 'a' * 64,
      pinnedAtMs: 1,
    );
    int asked = 0;
    state.onTrustConflict = (WispDevice device, PinnedPeer pinned) async {
      asked++;
      return false;
    };

    final String? error = await state.sendTo(
      _peer('b' * 64),
      files: <TransferFile>[_file],
    );
    expect(asked, 1, reason: '证书变了必须先问');
    expect(error, contains('证书和上次不一致'));
    expect(state.conversations, isEmpty, reason: '没发出去就不该留一条会话');
  });

  test('用户确认继续：放行并换上新的固定记录', () async {
    final AppState state = AppState();
    state.pinnedPeers[PeerTrust.keyOf('Mac mini', '192.168.1.24')] = PinnedPeer(
      alias: 'Mac mini',
      ip: '192.168.1.24',
      fingerprint: 'a' * 64,
      pinnedAtMs: 1,
    );
    state.onTrustConflict = (WispDevice device, PinnedPeer pinned) async => true;

    // 端口 1 必然连不上，这里只关心闸门有没有放行（错误从网络层来）。
    final String? error = await state.sendTo(
      _peer('b' * 64),
      files: <TransferFile>[_file],
    );
    expect(error, isNot(contains('证书和上次不一致')));
    expect(
      state.pinnedPeers[PeerTrust.keyOf('Mac mini', '192.168.1.24')]!.fingerprint,
      'b' * 64,
      reason: '用户确认后要把新证书固定下来，不能每次都问',
    );
  });

  test('解除固定后重新算首次信任，不再弹确认', () async {
    final AppState state = AppState();
    final PinnedPeer peer = PinnedPeer(
      alias: 'Mac mini',
      ip: '192.168.1.24',
      fingerprint: 'a' * 64,
      pinnedAtMs: 1,
    );
    state.pinnedPeers[PeerTrust.keyOf(peer.alias, peer.ip)] = peer;
    bool asked = false;
    state.onTrustConflict = (WispDevice device, PinnedPeer pinned) async {
      asked = true;
      return false;
    };

    await state.forgetPinnedPeer(peer);
    expect(state.pinnedPeers, isEmpty);

    final String? error = await state.sendTo(
      _peer('c' * 64),
      files: <TransferFile>[_file],
    );
    expect(asked, isFalse, reason: '解除之后这就是一台"没见过的设备"');
    expect(error, isNot(contains('证书和上次不一致')));
  });

  testWidgets('设置 → 固定指纹：列出设备并能在弹层里解除', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final AppState state = AppState()
      ..pinnedPeers[PeerTrust.keyOf('Mac mini', '192.168.1.24')] = PinnedPeer(
        alias: 'Mac mini',
        ip: '192.168.1.24',
        fingerprint: 'a' * 64,
        pinnedAtMs: 1,
      )
      ..pinnedPeers[PeerTrust.keyOf('iPad', '192.168.1.30')] = PinnedPeer(
        alias: 'iPad',
        ip: '192.168.1.30',
        fingerprint: 'b' * 64,
        pinnedAtMs: 2,
      );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('设置').first);
    await tester.pumpAndSettle();

    final Finder row = find.text('固定指纹');
    expect(row, findsOneWidget, reason: '固定过就必须有入口');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(find.text('2 台'), findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.text('Mac mini'), findsWidgets);
    expect(find.text('iPad'), findsWidgets);
    expect(find.textContaining('AAAAAAAA…'), findsOneWidget,
        reason: '弹层里给短指纹，不铺 64 位');

    // 列表按别名升序：Mac mini 在前、iPad 在后，解除的是第二行。
    await tester.tap(find.widgetWithText(TextButton, '解除').last);
    await tester.pumpAndSettle();

    expect(state.pinnedPeers.length, 1);
    expect(find.text('iPad'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
