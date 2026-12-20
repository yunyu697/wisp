import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/transfer.dart';
import 'package:wisp/services/inbound_identity.dart';
import 'package:wisp/services/receiver_service.dart';
import 'package:wisp/services/trust_store.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/shell/home_shell.dart';

/// 伪造一个接收请求。
IncomingRequest _fakeRequest() {
  return IncomingRequest(
    sender: WispDevice(
      alias: 'Peer',
      ip: '127.0.0.1',
      fingerprint: 'fake',
      port: 53317,
      https: false,
    ),
    files: <TransferFile>[
      TransferFile(id: 'f1', name: 'probe.bin', size: 1024),
    ],
  );
}

/// 伪造一条"文字消息"的接收请求（陌生人对端的第一条消息）。
IncomingRequest _fakeMessageRequest(String text) {
  return IncomingRequest(
    sender: WispDevice(
      alias: 'Peer',
      ip: '127.0.0.1',
      fingerprint: 'fake',
      port: 53317,
      https: false,
    ),
    files: <TransferFile>[
      TransferFile(
        id: 'm1',
        name: 'm1.txt',
        size: text.length,
        mime: 'text/plain',
        preview: text,
      ),
    ],
    text: text,
  );
}

/// 只为了在测试里手动触发一次状态通知。
///
/// `notifyListeners` 是 `@protected`，子类里调用是正当用法；用它来模拟
/// "同一帧里连着来好几趟 notifyListeners" 这种真实情况。
class _PingableState extends AppState {
  void ping() => notifyListeners();
}

Future<void> _pumpSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('连续两次收到请求，弹层都要弹出来', (WidgetTester tester) async {
    final AppState state = AppState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    await tester.pump();

    // 第一次请求：应用内弹层必须出来。
    state.handleIncomingRequest(_fakeRequest());
    await _pumpSheet(tester);
    expect(find.text('接收'), findsOneWidget, reason: '第一次请求：弹层没有出现');

    // 用户拒绝，弹层收起。
    state.rejectIncoming();
    await _pumpSheet(tester);
    expect(find.text('接收'), findsNothing, reason: '拒绝后弹层没有收起');

    // 第二次请求：弹层必须重新弹出来。
    // 这一条正是用户反馈的"要第二次才会出现"——处理完一次之后再来请求，
    // 弹层（以及桌面通知）就再也不出现了。
    state.handleIncomingRequest(_fakeRequest());
    await _pumpSheet(tester);
    expect(find.text('接收'), findsOneWidget, reason: '第二次请求：弹层没有再出现');
  });

  testWidgets('弹层收起后首页必须还在', (WidgetTester tester) async {
    final AppState state = AppState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    await tester.pump();

    state.handleIncomingRequest(_fakeRequest());
    await _pumpSheet(tester);
    expect(find.text('接收'), findsOneWidget);

    state.rejectIncoming();
    await _pumpSheet(tester);
    expect(state.incoming, isNull);
    // 首页路由被误弹出的话，整个应用会变成一片空白——
    // 用户看到的"主窗口变黑"很可能就是它。
    expect(find.byType(HomeShell), findsOneWidget,
        reason: '首页路由被误弹出，应用变成空白页');
  });

  testWidgets('文字消息的弹层要展示正文，不是文件清单', (WidgetTester tester) async {
    final AppState state = AppState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    await tester.pump();

    state.handleIncomingRequest(_fakeMessageRequest('今晚八点老地方'));
    await _pumpSheet(tester);

    expect(find.text('Peer'), findsOneWidget);
    expect(find.text('一条文字消息'), findsOneWidget);
    expect(find.text('今晚八点老地方'), findsOneWidget, reason: '要先看清内容再决定收不收');
    expect(find.text('m1.txt'), findsNothing, reason: '消息不该显示成文件');
    expect(find.text('接收'), findsOneWidget);

    state.acceptIncoming();
    await _pumpSheet(tester);
    expect(state.incoming, isNull);
    expect(find.byType(HomeShell), findsOneWidget);
  });

  // 用户报的"通过桌面通知/悬浮球接收文件后，再打开主窗口 100% 黑屏"。
  //
  // 根因不在原生层：一次接收流程里 `notifyListeners` 会连着来好几趟
  // （清 incoming、开传输、第一帧进度…）。旧代码每来一趟都调度一次
  // `Navigator.pop()`——第一趟关掉弹层，第二趟把 home 路由也弹掉。
  // Navigator 空了之后框架什么都不画，窗口客户区整块纯黑，而且再也回不来
  // （实测：框架自己抓图 368 字节全透明、帧心跳停摆、resize/重绘/隐藏再显示
  //  全都不管用）。
  testWidgets('弹层收起的同一帧里再来通知，首页路由也不能被弹掉',
      (WidgetTester tester) async {
    final _PingableState state = _PingableState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    await tester.pump();

    state.handleIncomingRequest(_fakeRequest());
    await _pumpSheet(tester);
    expect(find.text('接收'), findsOneWidget);

    // 请求在别处（气泡/通知卡）被处理掉，同一帧里还跟着两趟别的通知。
    state.rejectIncoming();
    state.ping();
    state.ping();
    await _pumpSheet(tester);
    await tester.pump(const Duration(milliseconds: 600));

    expect(state.incoming, isNull);
    expect(find.byType(HomeShell), findsOneWidget,
        reason: '首页路由被误弹出：Navigator 变空，整个窗口会变成纯黑');
    // 弹层本身要收干净，不能为了保住 home 就把弹层留在那儿。
    expect(find.text('接收'), findsNothing);
  });

  testWidgets('接收弹层是 460 单卡，接收/拒绝按钮 32',
      (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    await tester.pump();

    state.handleIncomingRequest(_fakeRequest());
    await _pumpSheet(tester);

    final Rect sheet =
        tester.getRect(find.byKey(const ValueKey<String>('incoming-sheet')));
    expect(sheet.width, closeTo(460, 1), reason: '接收弹层宽度');
    expect(find.textContaining('1 个文件'), findsOneWidget);
    expect(
        tester.getRect(find.widgetWithText(FilledButton, '接收')).height,
        closeTo(32, 1),
        reason: '接收按钮高度');
    expect(
        tester
            .getRect(find.widgetWithText(OutlinedButton, '拒绝'))
            .height,
        closeTo(32, 1),
        reason: '拒绝按钮高度');
  });

  testWidgets('420 窄窗：接收弹层贴满宽度，多文件列表可滚且不溢出',
      (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(420, 690);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    await tester.pump();

    state.handleIncomingRequest(IncomingRequest(
      sender: WispDevice(
        alias: 'Peer',
        ip: '127.0.0.1',
        fingerprint: 'fake',
        port: 53317,
        https: false,
      ),
      files: <TransferFile>[
        for (int i = 0; i < 6; i++)
          TransferFile(id: 'n$i', name: '文件-$i.pdf', size: 1024 * (i + 1)),
      ],
    ));
    await _pumpSheet(tester);

    final Finder sheet = find.byKey(const ValueKey<String>('incoming-sheet'));
    final Rect sheetRect = tester.getRect(sheet);
    expect(sheetRect.width, closeTo(420, 1), reason: '窄窗弹层应贴满 420');
    expect(sheetRect.height, lessThanOrEqualTo(690), reason: '弹层不能超出窗口');
    expect(
        find.descendant(of: sheet, matching: find.byType(Scrollable)),
        findsWidgets,
        reason: '多文件时列表必须可滚');
    expect(
        tester.getRect(find.widgetWithText(FilledButton, '接收')).height,
        closeTo(32, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('接收目录装不下时：弹层先说清还差多少，接收按钮不动', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final _PingableState state = _PingableState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    await tester.pump();

    state.handleIncomingRequest(_fakeRequest());
    await _pumpSheet(tester);
    expect(find.text('接收'), findsOneWidget);

    // 真实链路里这是 _measureIncomingSpace 回填的两个读数；这里直接摆上去验界面后果。
    state.incomingFreeBytes = 1 << 30;
    state.incomingShortfall = 3 << 30;
    state.ping();
    await _pumpSheet(tester);

    expect(find.textContaining('装不下这次的内容'), findsOneWidget,
        reason: '空间不够必须在列表下方直说，不能让用户点了才发现');
    expect(find.textContaining('还差 3.0 GB'), findsOneWidget);
    final FilledButton btn =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, '空间不足'));
    expect(btn.onPressed, isNull, reason: '装不下时接收按钮必须按不动');
    expect(find.text('接收'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('身份一行（2.10.0）', () {
    Future<void> pumpWith(
      WidgetTester tester,
      IncomingRequest request,
    ) async {
      final AppState state = AppState();
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: const MaterialApp(home: HomeShell()),
        ),
      );
      await tester.pump();
      state.handleIncomingRequest(request);
      await _pumpSheet(tester);
    }

    testWidgets('核对通过：写「证书已核对」，不再提心吊胆', (WidgetTester tester) async {
      await pumpWith(
        tester,
        IncomingRequest(
          sender: WispDevice(
            alias: '笔电',
            ip: '127.0.0.1',
            fingerprint: 'a1b2c3d4' * 8,
            https: true,
          ),
          files: <TransferFile>[
            TransferFile(id: 'f1', name: 'a.bin', size: 10),
          ],
          identity: InboundIdentity(
            verdict: IdentityVerdict.verified,
            basis: IdentityBasis.matched,
            declared: 'a1b2c3d4' * 8,
            actual: 'a1b2c3d4' * 8,
          ),
        ),
      );
      expect(find.textContaining('证书已核对'), findsOneWidget);
      expect(find.textContaining('A1B2C3D4'), findsOneWidget,
          reason: '要给出能对的数字，不然用户没法跟设置页那几条对上');
      expect(find.text('接收'), findsOneWidget);
    });

    testWidgets('没能核对：如实说未核对，接收按钮照常可用', (WidgetTester tester) async {
      await pumpWith(
        tester,
        IncomingRequest(
          sender: WispDevice(
            alias: '手机',
            ip: '127.0.0.1',
            fingerprint: 'a' * 64,
            https: true,
          ),
          files: <TransferFile>[
            TransferFile(id: 'f1', name: 'a.bin', size: 10),
          ],
          identity: InboundIdentity(
            verdict: IdentityVerdict.unreachable,
            basis: IdentityBasis.noAnswer,
            declared: 'a' * 64,
          ),
        ),
      );
      expect(find.textContaining('没能核对证书'), findsOneWidget);
      final FilledButton btn =
          tester.widget<FilledButton>(find.widgetWithText(FilledButton, '接收'));
      expect(btn.onPressed, isNotNull, reason: '没核对成不等于不能收');
    });

    testWidgets('换了证书：警示色说明两次指纹，不再显示普通那一行', (WidgetTester tester) async {
      await pumpWith(
        tester,
        IncomingRequest(
          sender: WispDevice(
            alias: '笔电',
            ip: '127.0.0.1',
            fingerprint: 'b' * 64,
            https: true,
          ),
          files: <TransferFile>[
            TransferFile(id: 'f1', name: 'a.bin', size: 10),
          ],
          identity: InboundIdentity(
            verdict: IdentityVerdict.verified,
            basis: IdentityBasis.matched,
            declared: 'b' * 64,
            actual: 'b' * 64,
          ),
          trust: TrustCheck(
            TrustVerdict.changed,
            pinned: PinnedPeer(
              alias: '笔电',
              ip: '127.0.0.1',
              fingerprint: 'c' * 64,
              pinnedAtMs: 0,
            ),
          ),
        ),
      );
      expect(find.textContaining('这台设备换了证书'), findsOneWidget);
      expect(find.textContaining('CCCCCCCC'), findsOneWidget);
      expect(find.textContaining('BBBBBBBB'), findsOneWidget);
      expect(find.textContaining('证书已核对'), findsNothing,
          reason: '换了证书时不许同时说"已核对"，那会互相抵消');
    });
  });
}