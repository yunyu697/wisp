import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/core/design/app_theme.dart';
import 'package:wisp/models/contact.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/pages/contacts_page.dart';

/// WA-33 回归：联系人一多，A–Z 索引条的 26 个字母按固定 24 高排就是 624，
/// 比 900×600 窗口给它的可用高度还高 140px，最后几个字母被顶出可视区
/// （`RenderFlex overflowed by 140 pixels on the bottom`）。
///
/// 只断言「不抛异常」不够——裁切可以发生在一个自己会 scroll 的父级里而不
/// 报错。所以同时量索引条自身矩形必须落在窗口内，且每格还够点。
void main() {
  testWidgets('26 个字母全出现时索引条压进可用高度，不溢出', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.binding.setSurfaceSize(const Size(900, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final AppState state = AppState();
    for (int i = 0; i < 26; i++) {
      final String alias = '${String.fromCharCode(65 + i)} 号设备';
      final WispDevice device = WispDevice(
        alias: alias,
        ip: '10.0.0.${i + 1}',
        fingerprint: 'k$i'.padRight(32, '0'),
        kind: DeviceKind.desktop,
      );
      state.acceptDeviceForTest(device);
      state.contacts.add(Contact(
        id: device.key,
        alias: alias,
        kind: device.kind,
        state: ContactState.kept,
      ));
    }

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: WispTheme.light(),
          home: const Scaffold(body: ContactsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull, reason: '索引条不应溢出（WA-33）');

    final Finder rail = find.byKey(const ValueKey<String>('index-bar'));
    expect(rail, findsOneWidget);
    final Rect rect = tester.getRect(rail);
    expect(rect.bottom, lessThanOrEqualTo(600),
        reason: '索引条必须落在窗口内，最后一个字母不能被顶出可视区');

    // 26 格压到 484 左右 → 每格约 18.5；再小就没法点了（下限写在实现里）。
    final double per = (rect.height - 2) / 26;
    expect(per, greaterThanOrEqualTo(8),
        reason: '压缩后每格仍要有点击面积，不能压成看不见');
  });
}
