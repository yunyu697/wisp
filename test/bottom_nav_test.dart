import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:wisp/core/design/app_colors.dart';
import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/core/design/t1_icons.dart';
import 'package:wisp/ui/widgets/wisp_bottom_nav.dart';

import 'support/t1_assets.dart';
import 'support/test_fonts.dart';

/// 底栏专项测试。
///
/// 底栏出过一个问题：高亮胶囊的高度和位置是手算的常数，
/// 结果切断了文字。截图只能事后发现，这里同时用几何断言把关系钉死——
/// 胶囊必须完整包住「图标 + 文字」这一组内容。
void main() {
  late String fontFamily;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fontFamily = await loadTestFonts();
  });

  // 先于所有截图用例执行，把图标解码进共享 ImageCache；否则深色图标会截成空白。
  testWidgets('预热 t1 图标资源', (WidgetTester tester) async {
    await warmUpT1Icons(tester);
  });

  Widget host(int index, {ThemeMode mode = ThemeMode.light}) {
    final ThemeData base = mode == ThemeMode.dark
        ? WispTheme.dark(fontFamily: fontFamily)
        : WispTheme.light(fontFamily: fontFamily);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: base,
      home: Scaffold(
        body: const SizedBox.shrink(),
        bottomNavigationBar: WispBottomNav(index: index, onChanged: (_) {}),
      ),
    );
  }

  void usePhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
  }

  /// 底栏改成微信式之后不再有填充胶囊：选中只改图标和文字颜色。
  /// 这里仍然量几何，防止图标/文字被 56 的底栏裁掉。
  testWidgets('选中项内容完整落在底栏内且文字变绿', (WidgetTester tester) async {
    usePhone(tester);
    await tester.pumpWidget(host(0));
    await tester.pump(const Duration(milliseconds: 600));

    final Rect barRect = tester.getRect(find.byType(WispBottomNav));
    final Rect iconRect = tester.getRect(
      find.byWidgetPredicate(
        (Widget w) => w is WispT1Icon && w.glyph == T1Glyph.chat,
      ).first,
    );
    final Rect labelRect = tester.getRect(find.text('会话'));
    expect(barRect.contains(iconRect.topLeft), isTrue, reason: '图标顶部被裁');
    expect(barRect.contains(labelRect.bottomRight), isTrue, reason: '文字底部被裁');

    final RenderParagraph paragraph =
        tester.renderObject<RenderParagraph>(find.text('会话'));
    expect(paragraph.text.style?.color, WispColors.teal,
        reason: '选中标签应为品牌绿');
  });

  testWidgets('每个标签页的内容都完整落在底栏内', (WidgetTester tester) async {
    usePhone(tester);
    const List<String> labels = <String>['会话', '联系人', '文件', '设置'];

    for (int i = 0; i < labels.length; i++) {
      await tester.pumpWidget(host(i));
      await tester.pump(const Duration(milliseconds: 600));

      final Rect barRect = tester.getRect(find.byType(WispBottomNav));
      final Rect labelRect = tester.getRect(find.text(labels[i]));
      expect(
        barRect.contains(labelRect.topLeft) &&
            barRect.contains(labelRect.bottomRight),
        isTrue,
        reason: '「${labels[i]}」的文字被底栏裁掉',
      );
    }
  });

  testWidgets('切换选中项只移动颜色，不移动布局', (WidgetTester tester) async {
    usePhone(tester);
    await tester.pumpWidget(host(0));
    await tester.pump(const Duration(milliseconds: 600));
    final Rect before = tester.getRect(find.text('会话'));

    await tester.pumpWidget(host(3));
    await tester.pump(const Duration(milliseconds: 600));
    final Rect after = tester.getRect(find.text('会话'));

    expect(after, before, reason: '底栏是四等分固定格，不该有滑动指示块推内容');
  });

  testWidgets('导航项是设计稿的四项，顺序固定', (WidgetTester tester) async {
    usePhone(tester);
    await tester.pumpWidget(host(0));
    await tester.pump(const Duration(milliseconds: 600));

    expect(wispNavItems.map((WispNavItem i) => i.label).toList(),
        <String>['会话', '联系人', '文件', '设置']);
    expect(kMessagesNavIndex, 0, reason: '未读角标挂在「会话」上');
  });

  testWidgets('切换过程中图标不缩放、文字不加粗', (WidgetTester tester) async {
    usePhone(tester);
    await tester.pumpWidget(host(0));
    await tester.pump(const Duration(milliseconds: 600));

    final Finder chatIcon = find.byWidgetPredicate(
      (Widget w) => w is WispT1Icon && w.glyph == T1Glyph.chat,
    );
    final Rect iconBefore = tester.getRect(chatIcon);
    final RenderParagraph labelBefore =
        tester.renderObject<RenderParagraph>(find.text('会话'));
    expect(labelBefore.text.style?.fontWeight, FontWeight.w500);

    await tester.pumpWidget(host(1));
    // 60ms 正是旧版 AnimatedScale 冲到最大的时刻；现在必须原地不动。
    await tester.pump(const Duration(milliseconds: 60));

    expect(tester.getRect(chatIcon), iconBefore, reason: '图标不该缩放');
    final RenderParagraph labelDuring =
        tester.renderObject<RenderParagraph>(find.text('会话'));
    expect(labelDuring.text.style?.fontWeight, FontWeight.w500,
        reason: '选中与否字重一致，否则文字宽度变化会带动整格重排');
    expect(
      find.descendant(
        of: find.byType(WispBottomNav),
        matching: find.byType(AnimatedScale),
      ),
      findsNothing,
    );
  });

  testWidgets('golden: 底栏（浅色）', tags: 'golden', (WidgetTester tester) async {
    usePhone(tester);
    await tester.pumpWidget(host(0));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(WispBottomNav), matchesGoldenFile('goldens/06-bottom-nav.png'));
  });

  testWidgets('golden: 底栏（深色）', tags: 'golden', (WidgetTester tester) async {
    usePhone(tester);
    await tester.pumpWidget(host(0, mode: ThemeMode.dark));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(WispBottomNav), matchesGoldenFile('goldens/07-bottom-nav-dark.png'));
  });
}
