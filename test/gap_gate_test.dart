import 'package:flutter_test/flutter_test.dart';

import 'support/gap_family.dart';

/// J4 分族判据的正反例。正例的事实全部抄自 2.6.5 的探针读数（`DIAG|J4` 行），
/// 反例是「同样的几何但语义不同」的构造——一个判据如果只有正例，全绿什么也证明不了。
void main() {
  GapFacts facts({
    String direction = 'horizontal',
    double gap = 0,
    List<double> spans = const <double>[],
    List<double> crosses = const <double>[],
    List<bool>? tappable,
    List<bool>? hasText,
    List<String>? labels,
    double parentSpan = 0,
    double parentCross = 0,
  }) {
    return GapFacts(
      direction: direction,
      gap: gap,
      spans: spans,
      crosses:
          crosses.isEmpty ? List<double>.filled(spans.length, 28) : crosses,
      tappable: tappable ?? List<bool>.filled(spans.length, true),
      hasText: hasText ?? List<bool>.filled(spans.length, true),
      labels: labels ?? List<String>.filled(spans.length, 'x'),
      parentSpan: parentSpan,
      parentCross: parentCross == 0 ? 800 : parentCross,
    );
  }

  group('正例：四族都认得出', () {
    test('分段控件（文件页 只看全部/发送/接收）', () {
      // 1440/light：kids=3 equal=true tiled=true parentSpan=292 sum=292 h=28
      expect(
        gapFamily(facts(
          spans: <double>[97.33, 97.33, 97.34],
          parentSpan: 292,
          parentCross: 28,
          labels: <String>['只看全部2', '只看发送1', '只看接收1'],
        )),
        'segmented',
      );
    });

    test('等分页签（设置页 自动/组播/扫描）', () {
      // kids=3 equal=true tiled=true parentSpan=698 sum=698 h=37
      expect(
        gapFamily(facts(
          spans: <double>[232.67, 232.67, 232.66],
          parentSpan: 698,
          parentCross: 37,
        )),
        'segmented',
      );
    });

    test('两格分段（外观页 舒适/紧凑）', () {
      // kids=2 equal=true tiled=true parentSpan=698 sum=698
      expect(
        gapFamily(facts(spans: <double>[349, 349], parentSpan: 698)),
        'segmented',
      );
    });

    test('纯图标钮组（聊天页头 搜索/资料/更多）', () {
      // kids=3 equal=true tiled=false text=false parentSpan=1028 sum=126 h=42
      expect(
        gapFamily(facts(
          spans: <double>[42, 42, 42],
          parentSpan: 1028,
          parentCross: 42,
          hasText: <bool>[false, false, false],
          labels: <String>['搜索这段对话', '联系人资料', '更多'],
        )),
        'icon-group',
      );
    });

    test('A–Z 索引条（联系人页 26 字母）', () {
      // kids=26 equal=true parentSpan=786 sum=624 h=28
      expect(
        gapFamily(facts(
          direction: 'vertical',
          spans: List<double>.filled(26, 24),
          crosses: List<double>.filled(26, 28),
          labels: 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split(''),
          parentSpan: 786,
          parentCross: 28,
        )),
        'index-letters',
      );
    });

    test('整宽列表行（设置页 行与行之间 1px 分隔线）', () {
      // kids=5 gap=1.0 parentSpan=288 sum=284 h=738（行宽 = 父容器宽）
      expect(
        gapFamily(facts(
          direction: 'vertical',
          gap: 1,
          spans: <double>[56, 57, 57, 57, 57],
          crosses: List<double>.filled(5, 738),
          parentSpan: 288,
          parentCross: 738,
        )),
        'list-rows',
      );
    });

    test('整宽菜单行（记录动作 再次发送/打开目录/删除）', () {
      // kids=3 gap=0 parentSpan=172 sum=144 h=616
      expect(
        gapFamily(facts(
          direction: 'vertical',
          spans: <double>[48, 48, 48],
          crosses: List<double>.filled(3, 616),
          parentSpan: 172,
          parentCross: 616,
        )),
        'list-rows',
      );
    });
  });

  group('反例：认不出就该判红', () {
    test('两个文字按钮并排 0 间距且不铺满父容器（WA-29 形态）', () {
      expect(
        gapFamily(facts(
          spans: <double>[72, 32],
          parentSpan: 600,
          labels: <String>['发消息', '更多'],
        )),
        isNull,
      );
    });

    test('文字按钮与图标按钮混排 0 间距', () {
      expect(
        gapFamily(facts(
          spans: <double>[72, 32],
          parentSpan: 104,
          hasText: <bool>[true, false],
        )),
        isNull,
      );
    });

    test('两个等宽文字按钮但只占父容器一半（不是分段控件）', () {
      expect(
        gapFamily(facts(
          spans: <double>[80, 80],
          parentSpan: 400,
        )),
        isNull,
      );
    });

    test('3～4px 属未论证间距，即使形态是分段控件也判红', () {
      expect(
        gapFamily(facts(
          gap: 4,
          spans: <double>[100, 100],
          parentSpan: 204,
        )),
        isNull,
      );
    });

    test('半宽的两个按钮上下相接，不算列表行', () {
      expect(
        gapFamily(facts(
          direction: 'vertical',
          spans: <double>[36, 36],
          crosses: List<double>.filled(2, 120),
          parentSpan: 72,
          parentCross: 400,
        )),
        isNull,
      );
    });

    test('兄弟里有一个不是整块可点（文字贴着按钮）', () {
      expect(
        gapFamily(facts(
          spans: <double>[96, 96],
          parentSpan: 192,
          tappable: <bool>[true, false],
        )),
        isNull,
      );
    });

    test('索引条里混进一个字以上的标签，就不再按索引条豁免', () {
      expect(
        gapFamily(facts(
          direction: 'vertical',
          spans: List<double>.filled(4, 24),
          crosses: List<double>.filled(4, 24),
          labels: <String>['A', 'B', '全部', 'D'],
          parentSpan: 96,
          parentCross: 24,
        )),
        'list-rows',
      );
    });

    // 切岛是判据的前置：一组事实只能来自「彼此贴着」的兄弟。下面四条用
    // 探针实测的 420p 头部读数（返回键 48、右侧动作簇三枚 32）当素材。
    test('切岛：远端大按钮不与贴着的一组共用同一岛', () {
      expect(
        gapIslands(
          spans: <double>[48, 32, 32, 32],
          gaps: <double>[0, 380, 0, 0],
          parentSpan: 406,
        ),
        <List<int>>[
          <int>[1, 2, 3],
        ],
      );
    });

    test('切岛：head 三枚 32 各自贴着，进同一岛且等宽（420p 真形态）', () {
      final List<List<int>> islands = gapIslands(
        spans: <double>[48, 32, 32, 32],
        gaps: <double>[0, 380, 0, 0],
        parentSpan: 406,
      );
      final List<int> head = islands.single;
      final List<double> islandSpans =
          head.map((int i) => <double>[48, 32, 32, 32][i]).toList();
      expect(
        gapFamily(facts(
          spans: islandSpans,
          hasText: <bool>[false, false, false],
          parentSpan: 406,
        )),
        'icon-group',
      );
    });

    test('切岛：整宽兄弟自成一档，不与半宽按钮并组', () {
      expect(
        gapIslands(
          spans: <double>[288, 40, 40],
          gaps: <double>[0, 0, 0],
          parentSpan: 288,
        ),
        <List<int>>[
          <int>[1, 2],
        ],
      );
    });

    test('切岛：间隙超过 4px 或重叠时断开，只有真贴合的一对才成岛', () {
      expect(
        gapIslands(
          spans: List<double>.filled(4, 40),
          gaps: <double>[0, 5, 0],
          parentSpan: 400,
        ),
        <List<int>>[
          <int>[1, 2],
        ],
      );
      expect(
        gapIslands(
          spans: List<double>.filled(3, 40),
          gaps: <double>[0, -2, 0],
          parentSpan: 400,
        ),
        <List<int>>[
          <int>[1, 2],
        ],
      );
    });
  });
}
