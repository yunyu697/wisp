import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:wisp/core/design/app_colors.dart';

/// 输入类控件的聚焦底：一件东西只能有一个方向——比自己的底更显眼。
///
/// 出过的错：列表搜索框的底是 [WispColors.field]（#EEEEEE），聚焦色却直接
/// 借了 [WispColors.sunken]（#F0F0F0），浅色下聚焦反而变亮；而聊天输入框
/// 从 #FAFAFA 到 #F0F0F0 是变暗。同一件事两个方向，用户会当成没聚焦上。
void main() {
  /// 在给定主题下取一次 BuildContext，用来读需要 context 的令牌。
  Future<BuildContext> contextOf(
    WidgetTester tester, {
    required Brightness brightness,
  }) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: Builder(
          builder: (BuildContext context) {
            captured = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    return captured;
  }

  int delta(Color a, Color b) => ((a.r - b.r) * 255).round();

  testWidgets('浅色：搜索框聚焦比自己的底更深，且和输入框是同一档差', (WidgetTester tester) async {
    final BuildContext context =
        await contextOf(tester, brightness: Brightness.light);

    final Color base = WispColors.field(context);
    final Color focused = WispColors.fieldFocused(context);
    expect(focused.computeLuminance(), lessThan(base.computeLuminance()),
        reason: '浅色下聚焦要比底更深，不能变亮');

    final int searchDelta = delta(focused, base);
    final int inputDelta =
        delta(WispColors.sunken(context), WispColors.inputField(context));
    expect(searchDelta, -10);
    expect(inputDelta, -10, reason: '两个输入控件压深同一档，不能一个 -10 一个 -30');
  });

  testWidgets('深色：两个输入控件都往上提一档，方向一致', (WidgetTester tester) async {
    final BuildContext context =
        await contextOf(tester, brightness: Brightness.dark);

    expect(
      WispColors.fieldFocused(context).computeLuminance(),
      greaterThan(WispColors.field(context).computeLuminance()),
      reason: '深色底上"更显眼"是更亮，不是更暗',
    );
    expect(
      delta(WispColors.sunken(context), WispColors.inputField(context)),
      positiveDelta(),
    );
  });
}

/// 深色下两档差是 +10；单独写出来是为了让失败信息说清方向。
Matcher positiveDelta() => predicate<int>((int v) => v == 10, '每通道 +10');
