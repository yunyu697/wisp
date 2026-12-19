/// J4「零间距」的分族判据（纯函数，不碰 Flutter 树）。
///
/// 为什么要有它：2.5.27～2.6.5 这段时间里 `J4-gapZero` 一直是「只统计不判红」，
/// 每版输出 1300～1400 条同质条目，人眼扫不出差异——判据等于没有。这一版把
/// 采集到的事实（同轴尺寸、交叉轴尺寸、是否可点、有没有文字、父容器跨度）
/// 交给这里分族：认得出的族按设计意图豁免并输出理由，认不出的族一律判红。
///
/// 分族只用几何与语义事实，绝不按场景名或标签文案硬编码——否则换一页新界面
/// 就绕过了判据。
class GapFacts {
  const GapFacts({
    required this.direction,
    required this.gap,
    required this.spans,
    required this.crosses,
    required this.tappable,
    required this.hasText,
    required this.labels,
    required this.parentSpan,
    required this.parentCross,
  });

  /// `horizontal` / `vertical`，取 Flex 的方向。
  final String direction;

  /// 这一对相邻可点件之间的间距（同轴）。
  final double gap;

  /// 组内每个兄弟在同轴上的尺寸。
  final List<double> spans;

  /// 组内每个兄弟在交叉轴上的尺寸。
  final List<double> crosses;

  /// 每个兄弟是不是「整块自己可点」。
  final List<bool> tappable;

  /// 每个兄弟里有没有真文字（图标字形不算）。
  final List<bool> hasText;

  /// 每个兄弟的语义标签（读屏文本）。
  final List<String> labels;

  /// 父 Flex 在同轴上的长度。
  final double parentSpan;

  /// 父 Flex 在交叉轴上的长度。
  final double parentCross;

  int get count => spans.length;
}

/// 径距容差：等宽判定 1.5px（渲染取整后仍算等宽）。
const double gapEqualTolerance = 1.5;

/// 零间距的判定上界：≤2px 才算「贴着」，3～4px 属未论证间距，判红。
const double gapZeroLimit = 2.0;

/// 分族判据。返回族名即豁免（并会以 `EXEMPT|J4-gapZero|<族名>` 输出理由）；
/// 返回 null 即判红。
String? gapFamily(GapFacts f) {
  if (f.count < 2) return null;
  // 只要有一个兄弟不是整块可点，这一对就不是「两个动作拼在一起」，
  // 而是「文字贴着按钮」这类排版，判红让人来看。
  if (!f.tappable.every((bool b) => b)) return null;
  // 3～4px 是典型的手工留白，没有设计依据；只有 ≤2px 才算分族里说的「贴合」。
  if (f.gap > gapZeroLimit) return null;

  // 1) A–Z 索引条：整列全是单字母可点格。每格都是整块热区，中间留缝会点空；
  //    26 个字母要挤进可用高度，间距只能是 0。
  if (f.direction == 'vertical' &&
      f.count >= 3 &&
      f.labels.every(_singleUpperLetter)) {
    return 'index-letters';
  }

  final bool equalSpans = _maxSpan(f.spans) - _minSpan(f.spans) <= gapEqualTolerance;
  final double spanSum = f.spans.fold<double>(0, (double a, double b) => a + b);

  // 2) 分段控件 / 等分页签：等宽 + 首尾正好铺满父容器。Ant Segmented 的选中态
  //    靠白块与灰底区分，格与格之间本来就没有缝；底栏四个页签同理。
  if (f.direction == 'horizontal' &&
      equalSpans &&
      f.count >= 2 &&
      (spanSum - f.parentSpan).abs() <= 2) {
    return 'segmented';
  }

  // 3) 图标钮组：等宽、整组都是纯图标（没有真文字）、不铺满父容器——典型是
  //    页头的「搜索 / 资料 / 更多」。图标本身 18～20px 画在 36～42 的热区里，
  //    视觉上并不挤；拆成带缝反而让页头对不齐。
  if (f.direction == 'horizontal' &&
      equalSpans &&
      f.count >= 2 &&
      !f.hasText.any((bool b) => b)) {
    return 'icon-group';
  }

  // 4) 列表行 / 菜单行：整宽行上下相接，间距就是分隔线本身（0 或 1～2px）。
  //    行是整块热区，行与行之间不留缝属列表语义接合。判据要求「整宽」——
  //    只有半宽的两个按钮叠在一起，不在这一族里。
  if (f.direction == 'vertical' &&
      f.count >= 2 &&
      f.crosses.every((double c) => c >= f.parentCross * 0.6)) {
    return 'list-rows';
  }

  return null;
}

/// 把同一行/列里的可点兄弟按「彼此贴着」切成若干岛，只返回 ≥2 个兄弟的岛。
///
/// 为什么必须先切岛：分族判据看的是「一个动作簇内部怎么排」，而一行里往往还
/// 躺着与动作簇无关的兄弟。2.6.6 第一版的教训——把整行可点件当成一组喂给
/// 等宽判据，头部 48 的返回键把右侧三枚 32 的动作簇污染成「不等宽」，420p
/// 三档全红；其实那三个方块等宽且不相接于返回键，本来就没问题。
///
/// [spans] 是每个兄弟的同轴尺寸，[gaps] 是 `gaps[i]`（第 i 个与第 i-1 个之间
/// 的间隙，`gaps[0]` 不使用）。整宽兄弟（span ≥ 0.6×parentSpan）按列表语义
/// 接合，不进岛；间隙超出 `(-1, 4]` 就断开。
List<List<int>> gapIslands({
  required List<double> spans,
  required List<double> gaps,
  required double parentSpan,
  double islandRatio = 0.6,
  double breakLimit = 4.0,
}) {
  final List<List<int>> out = <List<int>>[];
  List<int> cur = <int>[];
  for (int i = 0; i < spans.length; i++) {
    if (spans[i] >= parentSpan * islandRatio) {
      if (cur.length >= 2) out.add(cur);
      cur = <int>[];
      continue;
    }
    if (cur.isNotEmpty) {
      final double g = i < gaps.length ? gaps[i] : breakLimit + 1;
      if (g > breakLimit || g <= -1) {
        if (cur.length >= 2) out.add(cur);
        cur = <int>[];
      }
    }
    cur.add(i);
  }
  if (cur.length >= 2) out.add(cur);
  return out;
}

bool _singleUpperLetter(String s) {
  final String t = s.trim();
  if (t.length != 1) return false;
  final int code = t.codeUnitAt(0);
  return code >= 0x41 && code <= 0x5A; // A–Z
}

double _maxSpan(List<double> v) => v.reduce((double a, double b) => a > b ? a : b);

double _minSpan(List<double> v) => v.reduce((double a, double b) => a < b ? a : b);

/// 四个族的说明，报告与台账直接引用这一份，避免文档与代码各写一套。
const Map<String, String> gapFamilyReasons = <String, String>{
  'segmented': '等宽且铺满父容器的分段控件/等分页签：选中态靠白块与灰底区分，格间无缝隙是控件形态本身',
  'icon-group': '等宽的纯图标钮组（页头搜索/资料/更多）：18～20px 字形画在 36～42 热区里，视觉不挤，留缝反而破坏对齐',
  'list-rows': '整宽列表行/菜单行上下相接：行是整块热区，间距就是分隔线，属列表语义接合',
  'index-letters': 'A–Z 索引条：26 个单字母整块热区要挤进可用高度，0 间距是排布前提，留缝会点空',
};
