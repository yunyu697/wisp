import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/debug_walkthrough.dart';
import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/services/settings_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/settings_page.dart';

/// 「键盘走查」：清单要完整、入口正式包也开、勾选能记住。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Future<AppState> pumpSettings(WidgetTester tester, {int category = 0}) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          home: const Scaffold(body: SettingsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 右侧按分组导航过滤：要断言哪一组就先点到对应分类。
    if (category != 0) {
      await tester.tap(
          find.byKey(ValueKey<String>('settings-cat-$category')));
      await tester.pumpAndSettle();
    }
    return state;
  }

  test('清单本身：每条都写了"在哪儿、做什么、该看到什么"', () {
    expect(wispKeyboardWalkthrough, isNotEmpty);
    for (final WispWalkthroughStep step in wispKeyboardWalkthrough) {
      expect(step.area.trim(), isNotEmpty);
      expect(step.action.trim(), isNotEmpty);
      expect(step.expectation.trim(), isNotEmpty);
      // 判据要能判：别出现"看看顺不顺"这种没法回答的措辞。
      expect(step.expectation.contains('感觉'), isFalse,
          reason: '「${step.action}」的判据写了"感觉"，走查时判不了');
    }
  });

  test('进度位：置位、清位、越界不动、计数按清单长度算', () {
    int mask = 0;
    expect(walkthroughDoneCount(mask), 0);

    mask = walkthroughMaskWith(mask, 0, true);
    mask = walkthroughMaskWith(mask, 2, true);
    expect(mask, 0x5);
    expect(walkthroughStepDone(mask, 0), isTrue);
    expect(walkthroughStepDone(mask, 1), isFalse);
    expect(walkthroughDoneCount(mask), 2);

    mask = walkthroughMaskWith(mask, 2, false);
    expect(walkthroughStepDone(mask, 2), isFalse);
    expect(walkthroughDoneCount(mask), 1);

    // 越界不能改到别的位，也不能抛。
    expect(walkthroughMaskWith(mask, -1, true), mask);
    expect(walkthroughMaskWith(mask, wispKeyboardWalkthrough.length, true),
        mask);
    expect(walkthroughStepDone(mask, 99), isFalse);

    // 高位脏数据不该被数进来。
    expect(walkthroughDoneCount(0xFFFF), wispKeyboardWalkthrough.length);
    expect(walkthroughAllDone(0xFFFF), isTrue);
  });

  test('进度写进设置：JSON 往返不丢', () {
    final WispSettings base = WispSettings.defaults();
    final WispSettings withMask = base.copyWith(walkthroughMask: 0x2A);
    final WispSettings back = WispSettings.fromJson(withMask.toJson());
    expect(back.walkthroughMask, 0x2A);
    // 老配置没有这个键，要退回 0 而不是崩。
    final Map<String, dynamic> legacy = base.toJson()..remove('walkthroughMask');
    expect(WispSettings.fromJson(legacy).walkthroughMask, 0);
  });

  test('结论文本：带版本号和进度，只列没过的那几条', () {
    const String version = '9.9.9';
    final int total = wispKeyboardWalkthrough.length;

    // 一条没过：11 条全列。
    final String none = walkthroughReport(0, version);
    expect(none, startsWith('Wisp 9.9.9 · 键盘走查 0/$total'));
    expect(none, contains('没过的 $total 条：'));
    for (int i = 0; i < total; i++) {
      expect(none, contains('${i + 1}. ${wispKeyboardWalkthrough[i].area}'));
      expect(none, contains(wispKeyboardWalkthrough[i].expectation));
    }

    // 过了一半：已过的编号不许再出现（各条"在哪儿 · 做什么"的首行整行比）。
    int mask = 0;
    for (int i = 0; i < 5; i++) {
      mask = walkthroughMaskWith(mask, i, true);
    }
    final String half = walkthroughReport(mask, version);
    expect(half, contains('键盘走查 5/$total'));
    expect(half, contains('没过的 ${total - 5} 条：'));
    for (int i = 0; i < 5; i++) {
      expect(half.contains('${i + 1}. ${wispKeyboardWalkthrough[i].area}'),
          isFalse, reason: '第 ${i + 1} 条已经过了，不该出现在待办里');
    }

    // 全过：不再列条目，一句话收尾。
    final String all = walkthroughReport(0xFFFF, version);
    expect(all, contains('键盘走查 $total/$total'));
    expect(all, contains('$total 条全过。'));
    expect(all.contains('没过的'), isFalse);
  });

  testWidgets('点「复制结果」把结论写进剪贴板', (WidgetTester tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    final AppState state = await pumpSettings(tester, category: 5);
    await tester.ensureVisible(find.text('键盘走查'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('键盘走查'));
    await tester.pumpAndSettle();

    // 先勾一条，再复制：文本里的进度必须跟着走，不能是打开弹层那一刻的旧值。
    final WispWalkthroughStep first = wispKeyboardWalkthrough.first;
    await tester.tap(find.text('1. ${first.area} · ${first.action}'));
    await tester.pumpAndSettle();
    expect(state.settings.walkthroughMask, 1);

    await tester.tap(find.text('复制结果'));
    await tester.pumpAndSettle();

    expect(copied, isNotNull);
    expect(copied, contains('键盘走查 1/${wispKeyboardWalkthrough.length}'));
    expect(copied, startsWith('Wisp '));
    expect(find.text('走查结果已复制'), findsOneWidget);
  });

  testWidgets('「关于」里有「键盘走查」入口，值显示的是进度', (WidgetTester tester) async {
    await pumpSettings(tester, category: 5);

    expect(find.text('键盘走查'), findsOneWidget);
    expect(find.text('0 / ${wispKeyboardWalkthrough.length}'), findsOneWidget);
  });

  testWidgets('点开能看全每一条：编号、在哪儿、该看到什么', (WidgetTester tester) async {
    await pumpSettings(tester, category: 5);

    // 「关于」在设置页靠下，先滚到入口可见再点（off-screen 的点会被判成
    // 撞到别的控件，报的是"没有响应"而不是位置问题）。
    await tester.ensureVisible(find.text('键盘走查'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('键盘走查'));
    await tester.pumpAndSettle();

    expect(find.text('已过 0 / ${wispKeyboardWalkthrough.length}'), findsOneWidget);
    final WispWalkthroughStep first = wispKeyboardWalkthrough.first;
    expect(find.text('1. ${first.area} · ${first.action}'), findsOneWidget);
    expect(find.text(first.expectation), findsOneWidget);
  });

  testWidgets('勾一条就记一条：弹层里的进度、设置里的位、行上的值都跟着走',
      (WidgetTester tester) async {
    final AppState state = await pumpSettings(tester, category: 5);

    await tester.ensureVisible(find.text('键盘走查'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('键盘走查'));
    await tester.pumpAndSettle();

    final WispWalkthroughStep first = wispKeyboardWalkthrough.first;
    await tester.tap(find.text('1. ${first.area} · ${first.action}'));
    await tester.pumpAndSettle();

    expect(find.text('已过 1 / ${wispKeyboardWalkthrough.length}'), findsOneWidget);
    expect(state.settings.walkthroughMask, 1);

    // 点第二下取消，退回 0。
    await tester.tap(find.text('1. ${first.area} · ${first.action}'));
    await tester.pumpAndSettle();
    expect(find.text('已过 0 / ${wispKeyboardWalkthrough.length}'), findsOneWidget);
    expect(state.settings.walkthroughMask, 0);

    // 再勾一条，关掉弹层后设置行的值要能反映出来。
    await tester.tap(find.text('1. ${first.area} · ${first.action}'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('键盘走查').last)).pop();
    await tester.pumpAndSettle();
    expect(find.text('1 / ${wispKeyboardWalkthrough.length}'), findsOneWidget);
  });
}