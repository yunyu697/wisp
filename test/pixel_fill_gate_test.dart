import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_colors.dart';
import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/chat_page.dart';
import 'package:wisp/ui/pages/messages_page.dart';

/// 真实像素取样门：不看控件属性，看屏幕上到底刷成了什么颜色。
///
/// 为什么要多这一层：`focus_fill_direction_test.dart` 读的是
/// `BoxDecoration.color` / `TextField.fillColor`，它证明"参数填对了"，不证明
/// "这一格真的按这个颜色画出来了、也没被谁盖上一层"。填充写对了但外面多描
/// 一圈边、或者父级叠了 opacity、或者被主题里的 `filled` 刷白——属性层全绿，
/// 用户看到的还是错。这一层从画布里取像素，量的是观感本身。
///
/// 取样方式：按行扫过整格填充区取众数，而不是取中心一个点。中心可能正好落
/// 在占位文字或图标上，单点取样会把"文字颜色"当成"底色"，指标看着全对，
/// 其实量错了对象。文字和图标永远只占少数像素，众数才是底色。
///
/// 顺手把量到的颜色打成一张表（`flutter test -r expanded` 可见），
/// 交付里可以直接贴，不用再靠眼睛说"大概深了一点"。
void main() {
  const Key gateKey = ValueKey<String>('pixel-gate');

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  /// 一帧画好的画布。坐标用逻辑像素（DPR 固定 1，两者相同）。
  Future<CanvasShot> capture(WidgetTester tester) async {
    final RenderRepaintBoundary boundary =
        tester.renderObject(find.byKey(gateKey)) as RenderRepaintBoundary;
    final CanvasShot shot = (await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: 1);
      final ByteData data =
          (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      return CanvasShot(
        width: image.width,
        height: image.height,
        bytes: data.buffer.asUint8List(),
      );
    }))!;
    return shot;
  }

  Widget wrap(AppState state, Brightness brightness, Widget home) {
    final ThemeData base =
        brightness == Brightness.dark ? WispTheme.dark() : WispTheme.light();
    return RepaintBoundary(
      key: gateKey,
      child: ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          // 光标本身是一根主色的竖线，聚焦态取样时会和「聚焦描边变主色」撞在
          // 一起，分不清量到的是光标还是描边。这里把光标画成透明——取样只该
          // 反映底色与描边，不该被一闪一闪的光标影响。
          theme: base.copyWith(
            textSelectionTheme: const TextSelectionThemeData(
              cursorColor: Colors.transparent,
            ),
          ),
          home: home,
        ),
      ),
    );
  }

  AppState seededState(String seed) {
    final AppState state = AppState();
    final WispDevice device = WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.42',
      fingerprint: seed * 32,
      kind: DeviceKind.desktop,
    );
    state.acceptDeviceForTest(device);
    state.seedConversationForTest(Conversation(
      peerKey: device.key,
      peerAlias: device.alias,
      peerIp: device.ip,
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          direction: MessageDirection.incoming,
          text: '这句话里有密钥这个词',
          time: DateTime(2026, 3, 4, 9),
        ),
      ],
    ));
    return state;
  }

  Future<void> pumpList(WidgetTester tester, Brightness brightness) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(337, 420);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(
      seededState('c'),
      brightness,
      const Scaffold(body: MessagesPage()),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> pumpChat(WidgetTester tester, Brightness brightness) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);
    final AppState state = seededState('d');
    await tester.pumpWidget(wrap(
      state,
      brightness,
      Scaffold(body: ChatPage(peerKey: state.devices.first.key)),
    ));
    await tester.pumpAndSettle();
    // 进来桌面会把焦点塞进输入框，先放开，才有"未聚焦"这一态可比。
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }

  final List<String> report = <String>[];

  /// 有没有一圈描边：只看"整列几乎同一个非填充色"，也就是竖着的边框线。
  ///
  /// 文字笔画也是竖向的，但一列里只占十几个像素，占比远到不了 90%；
  /// 描边整列都是同一个颜色（上下圆角之外），占比接近 1。这样就不会把
  /// 占位文字误判成描边。
  int? verticalStroke(CanvasShot shot, Rect rect, Color fill) {
    final int top = rect.top.round() + 8;
    final int bottom = rect.bottom.round() - 8;
    final int span = bottom - top;
    if (span < 8) return null;
    for (int x = rect.left.round() + 2; x <= rect.right.round() - 2; x++) {
      final Map<int, int> tally = <int, int>{};
      for (int y = top; y <= bottom; y++) {
        final int c = shot.at(x, y);
        tally[c] = (tally[c] ?? 0) + 1;
      }
      final MapEntry<int, int> top1 =
          tally.entries.reduce((a, b) => a.value >= b.value ? a : b);
      if (top1.value / (span + 1) < 0.75) continue;
      if (_near(Color(top1.key), fill, 4)) continue;
      return x;
    }
    return null;
  }

  /// 矩形里有没有出现某个颜色（用来抓"聚焦时描边变主色"）。
  ///
  /// [fromX] / [toX] 给定时只扫这一段横向范围：会话内搜索框的右端有「取消」
  /// 这类本来就是主色的文字，整格扫会把它当成描边。
  bool spotColor(CanvasShot shot, Rect rect, Color target,
      {int tolerance = 4, int? fromX, int? toX}) {
    final int x0 = fromX ?? rect.left.round() + 2;
    final int x1 = toX ?? rect.right.round() - 2;
    for (int y = rect.top.round() + 2; y <= rect.bottom.round() - 2; y++) {
      for (int x = x0; x <= x1; x++) {
        if (_near(Color(shot.at(x, y)), target, tolerance)) return true;
      }
    }
    return false;
  }

  /// 一格填充的取样：内部众数色 + 左边缘色 + 尺寸。
  FillSample sample(CanvasShot shot, Rect rect) {
    final int top = rect.top.round() + 4;
    final int bottom = rect.bottom.round() - 4;
    final int left = rect.left.round() + 6;
    final int right = rect.right.round() - 6;
    final Map<int, int> tally = <int, int>{};
    for (int y = top; y <= bottom; y += 2) {
      for (int x = left; x <= right; x += 2) {
        final int argb = shot.at(x, y);
        tally[argb] = (tally[argb] ?? 0) + 1;
      }
    }
    final int dominant =
        tally.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    // 左边缘：竖向中段、紧贴边界内 2px。真有描边会在这里露出来。
    final int edgeX = rect.left.round() + 2;
    final int edgeY = ((rect.top + rect.bottom) / 2).round();
    return FillSample(
      fill: Color(dominant),
      edge: Color(shot.at(edgeX, edgeY)),
      rect: rect,
    );
  }

  /// 搜索框的口径是「只压底色、不描边」：两种态下都不许出现边框线，
  /// 聚焦时尤其不许出现主色描边（主题的 focusedBorder 就是主色）。
  void expectNoStroke(CanvasShot shot, Rect rect, Color fill,
      {required String label}) {
    final int? x = verticalStroke(shot, rect, fill);
    expect(x, isNull,
        reason: '$label：第 $x 列整列同一个非填充色，格子里被描了一圈边。'
            '主题的 enabledBorder 会盖掉 widget 侧的 border: none');
    // 强调色 WA-23 后分浅/深两支，两支都不许出现在格子里。
    for (final Color accent in <Color>[
      WispColors.accentGreenLight,
      WispColors.accentGreenDark,
    ]) {
      expect(spotColor(shot, rect, accent,
              fromX: rect.left.round() + 2,
              toX: rect.left.round() + 44),
          isFalse,
          reason: '$label：格子里出现了主色像素——聚焦描边没关掉');
    }
  }

  /// 同一条口径：浅色下聚焦更深、深色下聚焦更亮，三通道同向且至少一档。
  void expectFocusedPixel(Color base, Color focused, Brightness brightness,
      {required String label}) {
    const int step = 10;
    for (final String ch in <String>['r', 'g', 'b']) {
      final int d = _channel(focused, ch) - _channel(base, ch);
      expect(
        d.abs(),
        greaterThanOrEqualTo(step),
        reason: '$label：$ch 通道实测差 $d，屏幕上没到一档，等于没有反馈',
      );
      if (brightness == Brightness.light) {
        expect(d, lessThan(0), reason: '$label：浅色下实测聚焦反而变亮（$d）');
      } else {
        expect(d, greaterThan(0), reason: '$label：深色下实测聚焦反而变暗（$d）');
      }
    }
  }

  for (final Brightness brightness in <Brightness>[
    Brightness.light,
    Brightness.dark,
  ]) {
    final String tone = brightness == Brightness.dark ? '深色' : '浅色';

    testWidgets('$tone：列表搜索框——屏幕上真的换了底色，且没多描边',
        (WidgetTester tester) async {
      await pumpList(tester, brightness);
      final Finder box = find.byKey(const ValueKey<String>('list-search-box'));
      final Rect rect = tester.getRect(box);
      final CanvasShot idleShot = await capture(tester);
      final FillSample idle = sample(idleShot, rect);
      expectNoStroke(idleShot, rect, idle.fill, label: '$tone · 列表搜索框（未聚焦）');

      await tester.tap(find.byType(TextField).first);
      await tester.pumpAndSettle();
      final CanvasShot focusedShot = await capture(tester);
      final FillSample focused = sample(focusedShot, rect);
      expectNoStroke(focusedShot, rect, focused.fill,
          label: '$tone · 列表搜索框（聚焦）');

      expect(focused.rect, rect, reason: '聚焦后格子尺寸变了，说明布局被牵动');
      expect(idle.fill, WispColors.field(tester.element(box)),
          reason: '未聚焦时画出来的不是 field 那一格');
      expect(focused.fill, WispColors.fieldFocused(tester.element(box)),
          reason: '聚焦时画出来的不是 fieldFocused 那一格');
      expectFocusedPixel(idle.fill, focused.fill, brightness, label: '列表搜索框');

      // 不描边：边缘那一条的颜色应当就是填充色本身，而不是比内部更重的一条线。
      expect(_near(focused.edge, focused.fill, 6), isTrue,
          reason: '聚焦后左边缘出现 ${focused.edge}，内部是 ${focused.fill}：'
              '被描了一圈边，和「只压底色」的口径不符');

      report.add('| $tone · 列表搜索框 | #${_hex(idle.fill)} | #${_hex(focused.fill)} '
          '| ${_delta(idle.fill, focused.fill)} | ${_hex(focused.edge)} |');
    });

    testWidgets('$tone：聊天输入框——聚焦前后屏幕色差可见', (WidgetTester tester) async {
      await pumpChat(tester, brightness);
      final Finder composer = find.byKey(const ValueKey<String>('composer'));
      final Finder field = find.descendant(
        of: composer,
        matching: find.byType(TextField),
      );
      final Rect rect = tester.getRect(composer);
      // 取样的矩形用输入区自己的矩形，不用外层容器：外层有内边距和圆角，
      // 边缘那一条落在容器边上，量到的会是容器的底色而不是输入区的底色。
      final Rect fieldRect = tester.getRect(field);
      final FillSample idle = sample(await capture(tester), fieldRect);

      await tester.tap(field);
      await tester.pumpAndSettle();
      final FillSample focused = sample(await capture(tester), fieldRect);

      expect(tester.getRect(composer), rect, reason: '聚焦后输入区尺寸变了，说明布局被牵动');
      expectFocusedPixel(idle.fill, focused.fill, brightness, label: '聊天输入框');
      report.add('| $tone · 聊天输入框 | #${_hex(idle.fill)} | #${_hex(focused.fill)} '
          '| ${_delta(idle.fill, focused.fill)} | ${_hex(focused.edge)} |');
    });

    testWidgets('$tone：会话内搜索框——从无到有，比头栏底更显眼',
        (WidgetTester tester) async {
      await pumpChat(tester, brightness);
      final BuildContext headContext =
          tester.element(find.byKey(const ValueKey<String>('chat-head')));
      final Color header = WispColors.surface(headContext);

      await tester.tap(find.byTooltip('搜索这段对话'));
      await tester.pumpAndSettle();
      final Finder bar = find.byKey(const ValueKey<String>('chat-search-bar'));
      final CanvasShot shot = await capture(tester);
      final FillSample shown = sample(shot, tester.getRect(bar));
      expectNoStroke(shot, tester.getRect(bar), shown.fill,
          label: '$tone · 会话内搜索框');

      expect(_near(shown.fill, header, 6), isFalse,
          reason: '搜索框刷出来和头栏同色，等于看不见');
      expectFocusedPixel(header, shown.fill, brightness, label: '会话内搜索框');
      report.add('| $tone · 会话内搜索框 | #${_hex(header)}（头栏） '
          '| #${_hex(shown.fill)} | ${_delta(header, shown.fill)} | — |');
    });
  }

  tearDownAll(() {
    if (report.isEmpty) return;
    // ignore: avoid_print
    print('\n实测色值（画布取样，DPR=1，众数色）\n'
        '| 位置 | 未聚焦 | 聚焦 | 每通道差 | 左边缘 |\n'
        '| --- | --- | --- | --- | --- |\n'
        '${report.join('\n')}\n');
  });
}

int _channel(Color c, String ch) => switch (ch) {
      'r' => (c.r * 255).round(),
      'g' => (c.g * 255).round(),
      _ => (c.b * 255).round(),
    };

String _hex(Color c) => <int>[
      _channel(c, 'r'),
      _channel(c, 'g'),
      _channel(c, 'b'),
    ].map((int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase()).join();

String _delta(Color a, Color b) => '${_channel(b, 'r') - _channel(a, 'r')}';

bool _near(Color a, Color b, int tolerance) {
  for (final String ch in <String>['r', 'g', 'b']) {
    if ((_channel(a, ch) - _channel(b, ch)).abs() > tolerance) return false;
  }
  return true;
}

/// 一帧画布的像素读取器。
class CanvasShot {
  CanvasShot({
    required this.width,
    required this.height,
    required this.bytes,
  });

  final int width;
  final int height;
  final Uint8List bytes;

  /// 取 (x, y) 的 ARGB。越界钳到边上，免得取样点算到框外直接抛。
  int at(int x, int y) {
    final int cx = x.clamp(0, width - 1);
    final int cy = y.clamp(0, height - 1);
    final int i = (cy * width + cx) * 4;
    final int r = bytes[i];
    final int g = bytes[i + 1];
    final int b = bytes[i + 2];
    final int a = bytes[i + 3];
    return (a << 24) | (r << 16) | (g << 8) | b;
  }
}

/// 一次取样的结果：内部众数色、左边缘色、取样用的矩形。
class FillSample {
  FillSample({required this.fill, required this.edge, required this.rect});

  final Color fill;
  final Color edge;
  final Rect rect;
}