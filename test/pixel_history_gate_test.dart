import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/messages_page.dart';

/// 「最近搜索」词行右侧那个 × 的像素门。
///
/// 为什么这也要门：× 是 12px 的字形，压在一个 22×22 的框里。参数对了不等于
/// 看得见——2.5.20 的输入框底色、2.5.21 的内框都是属性设了、屏幕没变。这里
/// 直接从画布取像素，量三件事：
///
///  1. 没悬停的时候，右侧那 22 宽必须是纯底（× 不许常驻）；
///  2. 悬停后同一块必须真的有字形像素，而且方向对——浅色下要比底暗、
///     深色下要比底亮（这条拦的是"写了白色图标在浅色底上"这种看不见的实现）；
///  3. 指针移开要真的回到纯底（不是透明图标一直画着）。
///
/// 取样按 **3×** 渲染：1:1 下 12px 叉号的笔画只有 1 格，抗锯齿一糊就量不到
/// 方向，缺字形也能过。这和 DT-588（1.5 的环在 1:1 下量不出）是同一个教训。
void main() {
  const Key gateKey = ValueKey<String>('history-gate');
  const double pixelRatio = 3;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Future<CanvasShot> capture(WidgetTester tester) async {
    final RenderRepaintBoundary boundary =
        tester.renderObject(find.byKey(gateKey)) as RenderRepaintBoundary;
    final CanvasShot? shot = await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
      final ByteData data =
          (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      return CanvasShot(
        width: image.width,
        height: image.height,
        scale: pixelRatio,
        bytes: data.buffer.asUint8List(),
      );
    });
    return shot!;
  }

  Future<void> pumpPage(WidgetTester tester, Brightness brightness) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 420);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    state.acceptDeviceForTest(WispDevice(
      alias: 'Tyler 的 iPhone',
      ip: '192.168.1.31',
      fingerprint: 'a' * 32,
      kind: DeviceKind.mobile,
    ));
    state.seedConversationForTest(Conversation(
      peerKey: 'a' * 32,
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          direction: MessageDirection.incoming,
          text: '文件已经发过去了',
          time: DateTime(2026, 3, 4, 9, 5),
        ),
      ],
    ));
    state.rememberSearch('报表');
    state.rememberSearch('照片');
    state.rememberSearch('明天');

    await tester.pumpWidget(RepaintBoundary(
      key: gateKey,
      child: ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: brightness == Brightness.dark
              ? WispTheme.dark()
              : WispTheme.light(),
          home: const Scaffold(body: MessagesPage()),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField).first);
    // 光标闪烁是无限定时器，pumpAndSettle 会一直转；这里只推两帧。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// 词行右侧 22 宽、居中 22 高那一块——× 的落点。
  Rect buttonZone(WidgetTester tester) {
    final Rect row = tester.getRect(find.byKey(const ValueKey<String>('history-word-照片')));
    return Rect.fromLTRB(
      row.right - 22,
      row.center.dy - 11,
      row.right,
      row.center.dy + 11,
    );
  }

  /// 这一块里"明显不是底"的像素数，按亮度带符号：浅色下字形应更暗（负）。
  int inkCount(CanvasShot shot, Rect zone, {required bool expectDarker}) {
    final int bg = shot.avgAtLogical(zone.right - 2, zone.top + 2);
    int count = 0;
    for (double y = zone.top + 1; y < zone.bottom - 1; y += 0.34) {
      for (double x = zone.left + 1; x < zone.right - 1; x += 0.34) {
        final int diff = shot.avgAtLogical(x, y) - bg;
        if (expectDarker) {
          if (diff <= -30) count++;
        } else {
          if (diff >= 30) count++;
        }
      }
    }
    // 亮度带符号：expectDarker 时返回负值，方便断言里直接写方向。
    return expectDarker ? -count : count;
  }

  /// 这一块里偏离底色的最大幅度（含符号），用来证明"回到纯底"。
  int maxDrift(CanvasShot shot, Rect zone) {
    final int bg = shot.avgAtLogical(zone.right - 2, zone.top + 2);
    int worst = 0;
    for (double y = zone.top + 1; y < zone.bottom - 1; y += 0.34) {
      for (double x = zone.left + 1; x < zone.right - 1; x += 0.34) {
        final int diff = shot.avgAtLogical(x, y) - bg;
        if (diff.abs() > worst.abs()) worst = diff;
      }
    }
    return worst;
  }

  for (final Brightness brightness in Brightness.values) {
    final String label = brightness == Brightness.dark ? '深色' : '浅色';
    final bool expectDarker = brightness == Brightness.light;

    testWidgets('$label：× 只在悬停/聚焦时出现，且真的画得出来', (WidgetTester tester) async {
      await pumpPage(tester, brightness);
      final Rect zone = buttonZone(tester);

      final CanvasShot idle = await capture(tester);
      expect(
        maxDrift(idle, zone).abs(),
        lessThanOrEqualTo(6),
        reason: '没悬停时右侧那一块必须是纯底，× 不许常驻',
      );

      final TestGesture mouse =
          await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(find.text('照片')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final CanvasShot hovered = await capture(tester);
      final int ink = inkCount(hovered, zone, expectDarker: expectDarker);
      final int magnitude = ink.abs();
      expect(
        expectDarker ? ink < 0 : ink > 0,
        isTrue,
        reason: '$label：悬停后字形方向不对（'
            '${expectDarker ? '浅色下要比底暗' : '深色下要比底亮'}），'
            '多半是描了一个和底同色的图标',
      );
      expect(
        magnitude,
        greaterThan(60),
        reason: '$label：悬停后右侧只有 $magnitude 个字形像素，12px 的叉号画得像没有',
      );

      await mouse.moveTo(const Offset(2, 2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final CanvasShot left = await capture(tester);
      expect(
        maxDrift(left, zone).abs(),
        lessThanOrEqualTo(6),
        reason: '$label：指针移开后要靠回纯底，不能留一个淡影子',
      );
    });
  }

  testWidgets('浅色：键盘落到词行也出 ×，且一行只有一个 Tab 落点', (WidgetTester tester) async {
    await pumpPage(tester, Brightness.light);
    final Rect zone = buttonZone(tester);

    final Focus rowFocus = tester.widget<Focus>(find
        .descendant(
          of: find.byKey(const ValueKey<String>('history-word-照片')),
          matching: find.byType(Focus),
        )
        .first);
    final FocusNode rowNode = rowFocus.focusNode!;
    rowNode.requestFocus();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // ignore: avoid_print
    print('DBG focus=${FocusManager.instance.primaryFocus?.debugLabel} '
        'rows=${find.byKey(const ValueKey<String>('history-word-照片')).evaluate().length} '
        'block=${find.text('最近搜索').evaluate().length}');

    final CanvasShot shot = await capture(tester);
    expect(
      inkCount(shot, zone, expectDarker: true).abs(),
      greaterThan(60),
      reason: '键盘落上来也要看得见可删的入口，不能只有鼠标用户有反馈',
    );

    // 一行只该占一个 Tab 落点：按一次 Tab 就必须离开这一行。
    // 行里的 InkWell 如果自己也争焦点，第一下会落到它身上——对象换了、
    // 位置没动，用户看到的是"按了 Tab 什么也没发生"。所以判的是
    // "焦点还在不在这行的子树里"，不是"焦点对象换了没"。
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final Element rowElement =
        tester.element(find.byKey(const ValueKey<String>('history-word-照片')));
    bool stillInside = false;
    FocusManager.instance.primaryFocus?.context?.visitAncestorElements((Element node) {
      if (node == rowElement) {
        stillInside = true;
        return false;
      }
      return true;
    });
    expect(stillInside, isFalse,
        reason: '按一次 Tab 焦点还留在这行里——行内有两个可聚焦控件在抢落点');
  });
}

/// 一帧画布的像素读取器（本文件自带，不跨文件引用）。
class CanvasShot {
  CanvasShot({
    required this.width,
    required this.height,
    required this.scale,
    required this.bytes,
  });

  final int width;
  final int height;
  final double scale;
  final Uint8List bytes;

  /// 该点的三通道均值，用来判"比底深还是比底浅"，比单通道稳。
  int avgAtLogical(num x, num y) {
    final int px = (x.toDouble() * scale).round().clamp(0, width - 1);
    final int py = (y.toDouble() * scale).round().clamp(0, height - 1);
    final int i = (py * width + px) * 4;
    return (bytes[i] + bytes[i + 1] + bytes[i + 2]) ~/ 3;
  }
}