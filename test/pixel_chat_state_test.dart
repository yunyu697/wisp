import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_colors.dart';
import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';

/// 聊天页两处状态的像素门：气泡里的命中标记底、离底时的「N 条新消息」浮条。
///
/// 为什么还要这一层：这两处都是"叠在别的东西上面"的色——
/// 标记底是 14% 半透明压在气泡上，浮条的底是面和画布只差 5 阶的白，
/// 全靠 1px 线与阴影边界分开。属性层断言（读 `backgroundColor` / `Border.all`）
/// 只能证明"参数给了"，证明不了"屏幕上看得见"，2.5.20 已经栽过一次。
///
/// 取样按 3× 渲染，理由与 `pixel_state_gate_test.dart` 相同：1:1 下 1px 的线
/// 只有一格、抗锯齿一糊就判不准。
void main() {
  const Key gateKey = ValueKey<String>('chat-gate');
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

  for (final Brightness brightness in <Brightness>[
    Brightness.light,
    Brightness.dark,
  ]) {
    final String tone = brightness == Brightness.dark ? '深色' : '浅色';
    final ThemeData theme =
        brightness == Brightness.dark ? WispTheme.dark() : WispTheme.light();

    testWidgets('$tone：命中词的标记底真的画在气泡上，不是只写在 span 上',
        (WidgetTester tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(700, 500);
      addTearDown(tester.view.reset);

      final AppState state = AppState();
      state.seedConversationForTest(_conversation(<String>['这条不命中', '补丁']));

      await tester.pumpWidget(RepaintBoundary(
        key: gateKey,
        child: ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: theme,
            home: const ChatPage(peerKey: _peerKey, initialQuery: '补丁'),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      // 命中的那条只有一个词，整行都被标出来——这样不用去猜词落在哪个 x。
      final Finder marked = find.byWidgetPredicate((Widget w) =>
          w is Text && (w.textSpan?.toPlainText() ?? w.data ?? '') == '补丁');
      expect(marked, findsOneWidget);
      final Rect rect = tester.getRect(marked);

      final CanvasShot shot = await capture(tester);
      final BuildContext context = tester.element(marked.first);
      final Color bubble = WispColors.bubbleIn(context);
      final Color want = over(WispColors.marker(context), bubble);

      // 标记底必须真的出现在屏上，且量到的就是合成后的那个灰，
      // 不是 14% 的半透明原值（那说明它压根没被画出来）。
      int hit = 0;
      final int area = rect.width.round() * rect.height.round();
      for (int y = rect.top.round(); y < rect.bottom.round(); y++) {
        for (int x = rect.left.round(); x < rect.right.round(); x++) {
          if (nearColor(Color(shot.atLogical(x, y)), want, 3)) hit++;
        }
      }
      expect(hit, greaterThan(area * 0.25),
          reason: '$tone：文字框里只有 $hit / $area 个像素是标记底 $want，'
              '标记没有真的画上去');

      // 同时确认它压的是气泡、不是画布：气泡内距里应当是气泡色。
      final Color pad = Color(shot.atLogical(
          rect.left - 6, rect.center.dy));
      expect(nearColor(pad, bubble, 3), isTrue,
          reason: '$tone：文字左边的内距是 $pad，应当是气泡 $bubble');

      // 标记和气泡必须真的分得开，否则这块底等于白加。
      expect(channelGap(want, bubble), greaterThanOrEqualTo(12),
          reason: '$tone：标记底和气泡只差 ${channelGap(want, bubble)} 阶，'
              '看起来就是没有标记');
    });

    testWidgets('$tone：离底来新消息时，浮条在屏上且有一圈线把它托出来',
        (WidgetTester tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(700, 500);
      addTearDown(tester.view.reset);

      final AppState state = AppState();
      state.seedConversationForTest(_manyMessages(30));

      await tester.pumpWidget(RepaintBoundary(
        key: gateKey,
        child: ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: theme,
            home: const ChatPage(peerKey: _peerKey),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('unseen-pill')), findsNothing,
          reason: '在底部时不该有浮条');

      // reverse 列表：往下拖 = 看更早的消息。
      await tester.drag(find.byType(ListView), const Offset(0, 260));
      await tester.pumpAndSettle();
      state.seedConversationForTest(_manyMessages(31));
      await tester.pumpAndSettle();

      final Finder pill = find.byKey(const ValueKey<String>('unseen-pill'));
      expect(pill, findsOneWidget);
      final Rect rect = tester.getRect(pill);
      final CanvasShot shot = await capture(tester);
      final BuildContext context = tester.element(pill);
      final Color fill = WispColors.surface(context);

      // 整块在视口里，且大致居中——压到边或半截露在外面都算布局坏了。
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(500));
      expect((rect.center.dx - 350).abs(), lessThan(24),
          reason: '$tone：浮条中心在 ${rect.center.dx}，应当在 350 附近');

      // 底是面，和画布只差几阶；能把它和背后的东西分开的只有那一圈线。
      // 判据不能写死"够不够黑"（深色主题的底本来就黑，怎么写都过），
      // 只能比相对量：贴着左沿的那一格必须偏离面色，往里两格必须回到面色。
      final int y = rect.center.dy.round();
      int edgeGap = 0;
      for (int i = 0; i < 4; i++) {
        final Color c = Color(shot.atLogical(rect.left + i / 3, y));
        final int g = channelGap(c, fill);
        if (g > edgeGap) edgeGap = g;
      }
      expect(edgeGap, greaterThanOrEqualTo(4),
          reason: '$tone：浮条左沿与面色最多只差 $edgeGap 阶，边线没画出来，'
              '面压在近似的背景上会糊成一片');
      expect(nearColor(Color(shot.atLogical(rect.left + 2.5, y)), fill, 2), isTrue,
          reason: '$tone：往里两格还不是面色，边线糊得太宽');

      // 里面得有字：文字用 accent，底色是面，两者差得远。
      final Color accent = WispColors.accent(context);
      int ink = 0;
      for (int yy = rect.top.round(); yy < rect.bottom.round(); yy++) {
        for (int x = rect.left.round(); x < rect.right.round(); x++) {
          if (nearColor(Color(shot.atLogical(x, yy)), accent, 10)) ink++;
        }
      }
      expect(ink, greaterThan(10),
          reason: '$tone：浮条里找不到 accent 色的字（只数到 $ink 个像素）');
      expect(nearColor(fill, accent, 10), isFalse,
          reason: '$tone：浮条底色和文字同色，字看不见');
    });
  }
}

const String _peerKey = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

Conversation _conversation(List<String> texts) => Conversation(
      peerKey: _peerKey,
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        for (int i = 0; i < texts.length; i++)
          ChatMessage(
            id: 'm$i',
            direction: MessageDirection.incoming,
            text: texts[i],
            time: DateTime(2026, 3, 4, 9, i),
          ),
      ],
    );

Conversation _manyMessages(int count) => Conversation(
      peerKey: _peerKey,
      peerAlias: 'Tyler 的 iPhone',
      peerIp: '192.168.1.31',
      messages: <ChatMessage>[
        for (int i = 0; i < count; i++)
          ChatMessage(
            id: 'n$i',
            direction: i.isEven
                ? MessageDirection.incoming
                : MessageDirection.outgoing,
            text: '第 $i 条消息',
            time: DateTime(2026, 3, 4, 9).add(Duration(minutes: i)),
          ),
      ],
    );

/// 把半透明前景合成到实底上——像素是合成后的结果，令牌是原料。
Color over(Color foreground, Color background) {
  final double a = foreground.a;
  double mix(double f, double b) => f * a + b * (1 - a);
  return Color.from(
    alpha: 1,
    red: mix(foreground.r, background.r),
    green: mix(foreground.g, background.g),
    blue: mix(foreground.b, background.b),
  );
}

int _channel(Color c, int index) {
  final double v = switch (index) {
    0 => c.r,
    1 => c.g,
    _ => c.b,
  };
  return (v * 255).round();
}

int channelGap(Color a, Color b) {
  int gap = 0;
  for (int i = 0; i < 3; i++) {
    final int d = (_channel(a, i) - _channel(b, i)).abs();
    if (d > gap) gap = d;
  }
  return gap;
}

bool nearColor(Color a, Color b, int tolerance) =>
    channelGap(a, b) <= tolerance;

/// 一帧画布的像素读取器（逻辑坐标 × scale = 像素坐标）。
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

  int at(int x, int y) {
    final int cx = x.clamp(0, width - 1);
    final int cy = y.clamp(0, height - 1);
    final int i = (cy * width + cx) * 4;
    return (bytes[i + 3] << 24) |
        (bytes[i] << 16) |
        (bytes[i + 1] << 8) |
        bytes[i + 2];
  }

  int atLogical(num x, num y) =>
      at((x.toDouble() * scale).round(), (y.toDouble() * scale).round());
}