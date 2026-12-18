import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_colors.dart';
import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/models/message.dart';
import 'package:wisp/ui/pages/messages_page.dart';
import 'package:wisp/ui/widgets/device_tile.dart';

/// 行状态的像素门：选中带、键盘焦点反馈、在线点、未读胶囊。
///
/// 这四处此前只有属性层断言（读 `ColoredBox.color` / `decoration.color`），
/// 而 2.5.20、2.5.21 已经两次证明属性会骗人：参数设了色，屏幕上被别的图层
/// 盖住或被半透明合成吃掉。所以这里改成从画布取像素，量的是"用户看到的"。
///
/// 取样对象是 [ConversationRow] 本体，不经过整页：这四处状态都在一行里，
/// 单独摆一行就能精确控住 selected / online / 未读数，不用靠点击和键盘把
/// 页面调到某个状态，也不会因为别的页面元素改版而假红。
///
/// 取样按 **3×** 渲染（`toImage(pixelRatio: 3)`），逻辑坐标一律照旧写：
/// 1:1 下 1.5 的环只有一两格、抗锯齿一糊就判不准，3× 下环是 4~5 格，
/// 边界才量得住。这和真机是 HiDPI 屏的情形也更接近。
///
/// 三条取样经验（DT-586 / DT-587 / DT-588）：
///  1. 取行内**空白水道**（左右内距），不取行中线——中线会压在名字字形上，
///     量到的是文字色；
///  2. 半透明令牌（`hover`、`avatarSurface`）不能直接和渲染像素比，必须先
///     按真实底合成；
///  3. "窗口里有没有某色"这种断言会被窗口边缘的其他图层污染（在线点窗口
///     挨着头像外沿，缺环也能过），要按"从中心往外走"的方向判。
void main() {
  const Key gateKey = ValueKey<String>('row-gate');
  const double rowWidth = 337;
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

  Conversation rowConversation({int unread = 0}) {
    final WispDevice device = WispDevice(
      alias: '客厅的 Mac mini',
      ip: '192.168.1.42',
      fingerprint: 'e' * 32,
      kind: DeviceKind.desktop,
    );
    return Conversation(
      peerKey: device.key,
      peerAlias: device.alias,
      peerIp: device.ip,
      unread: unread,
      messages: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          direction: MessageDirection.incoming,
          text: '收到，我这边已经跑起来了',
          time: DateTime(2026, 3, 4, 9),
        ),
      ],
    );
  }

  Future<void> pumpRow(
    WidgetTester tester,
    Brightness brightness, {
    required bool selected,
    required bool online,
    int unread = 0,
    FocusNode? focusNode,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 120);
    addTearDown(tester.view.reset);

    final ThemeData theme =
        brightness == Brightness.dark ? WispTheme.dark() : WispTheme.light();
    await tester.pumpWidget(RepaintBoundary(
      key: gateKey,
      child: MaterialApp(
        theme: theme,
        // 底必须是列表列真正的面（surface），否则半透明的悬停带会合成到
        // Scaffold 的另一个灰上，量出来的像素和真机差一档。
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            backgroundColor: WispColors.surface(context),
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: rowWidth,
                child: ConversationRow(
                  conversation: rowConversation(unread: unread),
                  kind: DeviceKind.desktop,
                  online: online,
                  selected: selected,
                  height: 36,
                  focusNode: focusNode,
                  onTap: () {},
                  onMenu: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// 行矩形（逻辑坐标；像素读取用同一套坐标系）。
  Rect rowRect(WidgetTester tester) =>
      tester.getRect(find.byType(ConversationRow));

  /// 行内左水道：`AntMetrics.listPadLeft`（21）之内，只有底带、没有内容。
  const int gutter = 3;

  /// 在矩形里找某个颜色的包围盒（返回逻辑坐标）。
  ({int count, Rect? box}) findColor(
    CanvasShot shot,
    Rect rect,
    Color target, {
    int tolerance = 4,
  }) {
    int minX = 1 << 30, minY = 1 << 30, maxX = -1, maxY = -1, count = 0;
    for (int y = rect.top.scaled(shot.scale);
        y <= rect.bottom.scaled(shot.scale) - 1;
        y++) {
      for (int x = rect.left.scaled(shot.scale);
          x <= rect.right.scaled(shot.scale) - 1;
          x++) {
        if (channelGap(Color(shot.at(x, y)), target) > tolerance) continue;
        count++;
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
    }
    if (count == 0) return (count: 0, box: null);
    return (
      count: count,
      box: Rect.fromLTRB(
        minX / shot.scale,
        minY / shot.scale,
        (maxX + 1) / shot.scale,
        (maxY + 1) / shot.scale,
      ),
    );
  }

  /// 按"更像前景还是更像背景"划分出来的包围盒（返回逻辑坐标）。
  ///
  /// 圆角胶囊的上下两行在低倍率下几乎全是抗锯齿像素，用"接近纯色"去找会把
  /// 高度量小（14 的胶囊量成 12）。按一半混合为界量，拿到的才是形状本身的边。
  ({int count, Rect? box}) blendBox(
    CanvasShot shot,
    Rect rect,
    Color foreground,
    Color background,
  ) {
    int toFg(Color c) => _sumOfGaps(c, foreground);
    int toBg(Color c) => _sumOfGaps(c, background);

    int minX = 1 << 30, minY = 1 << 30, maxX = -1, maxY = -1, count = 0;
    for (int y = rect.top.scaled(shot.scale);
        y <= rect.bottom.scaled(shot.scale) - 1;
        y++) {
      for (int x = rect.left.scaled(shot.scale);
          x <= rect.right.scaled(shot.scale) - 1;
          x++) {
        final Color c = Color(shot.at(x, y));
        if (toFg(c) >= toBg(c)) continue;
        count++;
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
    }
    if (count == 0) return (count: 0, box: null);
    return (
      count: count,
      box: Rect.fromLTRB(
        minX / shot.scale,
        minY / shot.scale,
        (maxX + 1) / shot.scale,
        (maxY + 1) / shot.scale,
      ),
    );
  }

  for (final Brightness brightness in <Brightness>[
    Brightness.light,
    Brightness.dark,
  ]) {
    final String tone = brightness == Brightness.dark ? '深色' : '浅色';

    testWidgets('$tone：选中带铺满整列，颜色是选中档而不是悬停档',
        (WidgetTester tester) async {
      await pumpRow(tester, brightness, selected: true, online: false);
      final Rect rect = rowRect(tester);
      final CanvasShot shot = await capture(tester);
      final BuildContext context = tester.element(find.byType(ConversationRow));
      final Color selection = WispColors.selection(context);
      final Color surface = WispColors.surface(context);
      final Color hoverOnSurface = over(WispColors.hover(context), surface);

      // 上下都取，确认整条带子（含 −9/+9 的溢出）都在，不是只剩半条。
      for (final int y in <int>[
        4,
        (rect.height / 2).round(),
        rect.height.round() - 4,
      ]) {
        final Color at = Color(shot.atLogical(gutter, y));
        expect(nearColor(at, selection, 2), isTrue,
            reason: '$tone：左水道 y=$y 画出来的是 $at，不是选中的 $selection');
      }
      // 右水道（行右内距 25 之内）也应当是带子，没有被行尾那一列截断。
      final Color rightEdge = Color(shot.atLogical(
          rowWidth - 4, (rect.height / 2).round()));
      expect(nearColor(rightEdge, selection, 2), isTrue,
          reason: '$tone：右水道画出来的是 $rightEdge，带子没铺到整列');

      // 选中不能画成悬停：这两个值必须分得开。
      expect(nearColor(selection, hoverOnSurface, 2), isFalse,
          reason: '$tone：选中档和悬停档画出来一样，两个状态分不出来');
    });

    testWidgets('$tone：没选中也没焦点时，行上不该有明显底带',
        (WidgetTester tester) async {
      await pumpRow(tester, brightness, selected: false, online: false);
      final Rect rect = rowRect(tester);
      final CanvasShot shot = await capture(tester);
      final BuildContext context = tester.element(find.byType(ConversationRow));
      final Color surface = WispColors.surface(context);

      final Color at =
          Color(shot.atLogical(gutter, (rect.height / 2).round()));
      expect(nearColor(at, surface, 2), isTrue,
          reason: '$tone：空闲行底下画了 $at，应当是面 $surface');
    });

    testWidgets('$tone：键盘把焦点走到行上，画面上真的出现反馈',
        (WidgetTester tester) async {
      final FocusNode node = FocusNode(debugLabel: 'gate-row');
      addTearDown(node.dispose);
      await pumpRow(tester, brightness,
          selected: false, online: false, focusNode: node);
      final Rect rect = rowRect(tester);
      final BuildContext context = tester.element(find.byType(ConversationRow));
      final Color surface = WispColors.surface(context);
      final Color hoverOnSurface = over(WispColors.hover(context), surface);
      final int y = (rect.height / 2).round();

      final Color idle = Color((await capture(tester)).atLogical(gutter, y));
      node.requestFocus();
      await tester.pumpAndSettle();
      final Color focused =
          Color((await capture(tester)).atLogical(gutter, y));

      expect(focused, isNot(idle),
          reason: '$tone：焦点到了行上，屏幕上一点没变（$idle → $focused）');
      expect(nearColor(focused, hoverOnSurface, 3), isTrue,
          reason: '$tone：聚焦后的底是 $focused，不是焦点档 $hoverOnSurface');
    });

    testWidgets('$tone：在线点画在头像右下，且带一圈异于牌面的环',
        (WidgetTester tester) async {
      await pumpRow(tester, brightness,
          selected: false, online: true, unread: 0);
      final CanvasShot shot = await capture(tester);
      final BuildContext context = tester.element(find.byType(ConversationRow));
      final Color accent = WispColors.accent(context);
      final Color surface = WispColors.surface(context);
      final Color plate = over(WispColors.avatarSurface(context), surface);

      // 头像那一块里找主色：整行只有这一个点是主色。
      final Rect avatar = tester.getRect(find.byType(DeviceAvatar));
      final ({int count, Rect? box}) hit = findColor(shot, avatar, accent);
      expect(hit.count, greaterThan(10), reason: '$tone：头像上没有在线点的底色');
      final Rect box = hit.box!;

      // 9×9 的圆、1.5 的环，里面那团实心大约 6——不要求精确到亚像素，
      // 只要求它是个小点，不是把整块头像刷绿。
      expect(box.height, inInclusiveRange(4, 9),
          reason: '$tone：主色块高 ${box.height}，不像 9 的圆点');
      expect(box.width, inInclusiveRange(4, 9),
          reason: '$tone：主色块宽 ${box.width}，不像 9 的圆点');

      // 位置：`right:3 bottom:3` 贴在头像右下角，圆心在距边 7.5 处。
      final Offset want = Offset(
        avatar.right - 3 - 4.5,
        avatar.bottom - 3 - 4.5,
      );
      expect((box.center - want).distance, lessThan(1.5),
          reason: '$tone：点在 ${box.center}，应当在头像右下 $want');

      // 环：从点中心往外走，离开主色后紧跟着的一格必须是面色。旧版没有环，
      // 绿点直接压在牌角上，主色一路接到牌面，同色相邻就看不出是个点。
      //
      // 不能用"窗口里有没有面色"判——头像外面就是列表底色，也在窗口里，
      // 缺环照样过（本轮注入验证踩到，改成从中心向外走）。
      final int? ringAt = ringInset(shot, box.center, accent, surface);
      expect(ringAt, isNotNull,
          reason: '$tone：主色点外没有面色环，绿点会直接溶进牌面');
      final double ringRadius = ringAt! / pixelRatio;
      // 环的内沿在半径 3 处、外沿 4.5，所以面色应当落在 2~4.5 逻辑像素之间。
      expect(ringRadius, inInclusiveRange(2.0, 4.5),
          reason: '$tone：面色环在半径 $ringRadius 处，不在 9 的点边上');

      // 同时确认牌面和面色真的分得开，否则这个门等于什么都没有测。
      expect(channelGap(plate, surface), greaterThan(6),
          reason: '$tone：头像牌面和面色只差 ${channelGap(plate, surface)} 阶，'
              '环画上去也看不出来');
    });

    testWidgets('$tone：未读胶囊在行尾，主色底上还有字',
        (WidgetTester tester) async {
      await pumpRow(tester, brightness,
          selected: false, online: false, unread: 7);
      final Rect rect = rowRect(tester);
      final CanvasShot shot = await capture(tester);
      final BuildContext context = tester.element(find.byType(ConversationRow));
      final Color accent = WispColors.accent(context);

      // 只看行尾半边，别把左边的在线点算进来（这一行没有点，但换个人写
      // 用例时容易踩）。
      final Rect rightHalf =
          Rect.fromLTRB(rect.width / 2, 0, rect.width, rect.height);
      final ({int count, Rect? box}) solid =
          findColor(shot, rightHalf, accent);
      expect(solid.count, greaterThan(20),
          reason: '$tone：行尾找不到未读胶囊的底色');
      // 圆角把上下两行吃得只剩抗锯齿像素，纯色包围盒会矮一点；用"更像胶囊
      // 底还是更像面"把半透明的边补回来。只补 2 格，别够到上面的时间字。
      final ({int count, Rect? box}) hit = blendBox(
        shot,
        solid.box!.inflate(2),
        accent,
        WispColors.surface(context),
      );
      final Rect box = hit.box!;

      expect(box.height, inInclusiveRange(13, 15),
          reason: '$tone：胶囊高 ${box.height}，稿上是 14');
      // 半混合边界会比几何尺寸宽一点点（14 的量成 16.3），取 2 格余量。
      expect(box.width, inInclusiveRange(13, 17),
          reason: '$tone：单个数字的胶囊宽 ${box.width}，应当是个圆');

      // 右内距 25：胶囊右沿贴着内容右边。
      expect((box.right - (rowWidth - 25)).abs(), lessThanOrEqualTo(2),
          reason: '$tone：胶囊右沿在 ${box.right}，应当在 ${rowWidth - 25}');

      // 数字必须和底色分得开：底和字同色就等于没字。
      // WA-23 之后两支的极性相反——浅色是深绿底配白字（取最亮处），
      // 深色是亮绿底配深墨字（取最暗处），所以这里量的是「胶囊内亮暗差」，
      // 不预设字比底亮。
      int brightest = 0;
      int darkest = 255;
      for (int y = box.top.scaled(shot.scale);
          y <= box.bottom.scaled(shot.scale) - 1;
          y++) {
        for (int x = box.left.scaled(shot.scale);
            x <= box.right.scaled(shot.scale) - 1;
            x++) {
          final Color c = Color(shot.at(x, y));
          // 按亮度比，不按红通道：深色支的底是亮绿，红通道本身就只有 79。
          final int l = (0.2126 * (c.r * 255).round() +
                  0.7152 * (c.g * 255).round() +
                  0.0722 * (c.b * 255).round())
              .round();
          if (l > brightest) brightest = l;
          if (l < darkest) darkest = l;
        }
      }
      expect(brightest - darkest, greaterThan(120),
          reason: '$tone：胶囊里最亮 $brightest、最暗 $darkest，'
              '字和底色分不开');
    });
  }
}

/// 从点中心沿四个方向往外走：离开主色之后紧跟着的一格能不能读到面色。
///
/// 返回那一格离中心的**像素**距离；四向都读不到面色就返回 null——说明这个
/// 点没有环，主色直接接到了牌面上。
int? ringInset(CanvasShot shot, Offset center, Color accent, Color surface) {
  const List<Offset> dirs = <Offset>[
    Offset(1, 0),
    Offset(-1, 0),
    Offset(0, 1),
    Offset(0, -1),
  ];
  final int cx = (center.dx * shot.scale).round();
  final int cy = (center.dy * shot.scale).round();
  final int reach = (6 * shot.scale).round();
  int? best;
  for (final Offset dir in dirs) {
    int leave = -1;
    for (int r = 0; r <= reach; r++) {
      final int x = cx + (dir.dx * r).round();
      final int y = cy + (dir.dy * r).round();
      if (!nearColor(Color(shot.at(x, y)), accent, 8)) {
        leave = r;
        break;
      }
    }
    if (leave < 0) continue;
    for (int extra = 0; extra <= (2 * shot.scale).round(); extra++) {
      final int r = leave + extra;
      final int x = cx + (dir.dx * r).round();
      final int y = cy + (dir.dy * r).round();
      if (!nearColor(Color(shot.at(x, y)), surface, 6)) continue;
      if (best == null || r < best) best = r;
      break;
    }
  }
  return best;
}

/// 把半透明前景合成到实底上——像素是合成后的结果，令牌是原料，
/// 直接拿原料比像素永远不等。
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

int _sumOfGaps(Color a, Color b) {
  int sum = 0;
  for (int i = 0; i < 3; i++) {
    sum += (_channel(a, i) - _channel(b, i)).abs();
  }
  return sum;
}

bool nearColor(Color a, Color b, int tolerance) =>
    channelGap(a, b) <= tolerance;

extension on double {
  /// 逻辑坐标 → 像素坐标（向下取整到像素栅格）。
  int scaled(double factor) => (this * factor).floor();
}

/// 一帧画布的像素读取器。
class CanvasShot {
  CanvasShot({
    required this.width,
    required this.height,
    required this.scale,
    required this.bytes,
  });

  final int width;
  final int height;

  /// 渲染倍率：逻辑坐标 × scale = 像素坐标。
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

  /// 按逻辑坐标取像素（取该点的中心像素）。
  int atLogical(num x, num y) =>
      at((x.toDouble() * scale).round(), (y.toDouble() * scale).round());
}