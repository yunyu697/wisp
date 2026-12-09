/// 键盘走查清单：把 2.5.7~2.5.16 这一串"焦点 / 搜索 / 快捷键"的行为写成
/// 一条条可执行的检查，由人逐项过一遍。
///
/// 为什么要有这份东西：这些行为一直只有 widget 用例在守，用例能证明"焦点
/// 落在哪个节点上"，证明不了"人看着有没有反馈"。真机走查的判据必须写在
/// 清单里，否则每次走查都是即兴发挥，走完也说不清漏没漏。
///
/// 2.5.17 时它只在调试构建出现；2.5.19 改成正式包也能打开——真正做验收的
/// 人用的是正式包，藏在调试构建里等于谁都打不开。既然要出现在正式包里，
/// 就得能记住"哪条过了"，否则每次打开都从零看一遍，走查做不下去。
library;

class WispWalkthroughStep {
  const WispWalkthroughStep({
    required this.area,
    required this.action,
    required this.expectation,
  });

  /// 在哪儿做（哪一栏、哪个入口）。
  final String area;

  /// 做什么操作。
  final String action;

  /// 应该看到什么。写成可判断的事实，不写"感觉顺不顺"。
  final String expectation;
}

/// 11 条，按一个人真实的动线排：先列表、再进会话、最后退出。
const List<WispWalkthroughStep> wispKeyboardWalkthrough =
    <WispWalkthroughStep>[
  WispWalkthroughStep(
    area: '会话列表',
    action: '点顶上搜索框',
    expectation: '框底比未聚焦时深一档（浅色更深、深色更亮），不是变浅；旁边出现光标',
  ),
  WispWalkthroughStep(
    area: '会话列表',
    action: '输入「记录」，再按 ↓ ↓',
    expectation: '焦点逐行下移，当前行有底带；搜索命中的行摘录显示命中原句',
  ),
  WispWalkthroughStep(
    area: '会话列表',
    action: '按一次 Esc',
    expectation: '只清空搜索词，框还在、光标还在框里（不是直接退出搜索）',
  ),
  WispWalkthroughStep(
    area: '会话列表',
    action: '再按一次 Esc',
    expectation: '搜索框整个收起，焦点回到列表',
  ),
  WispWalkthroughStep(
    area: '会话列表',
    action: '在一个有搜索词的列表上按 Ctrl/Cmd+F',
    expectation: '光标落到顶上搜索框（不是落在会话行、也不是没反应）',
  ),
  WispWalkthroughStep(
    area: '会话列表 → 会话',
    action: '回车打开第一行进入会话',
    expectation: '进来就能直接打字：光标已在底部输入框，输入框底比未聚焦时深一档',
  ),
  WispWalkthroughStep(
    area: '会话内',
    action: '按 Ctrl/Cmd+F',
    expectation: '标题栏换成搜索条，光标在搜索框里，搜索条挂一层底',
  ),
  WispWalkthroughStep(
    area: '会话内',
    action: '搜一个能命中多条的词，按 ↓ 若干次',
    expectation: '文案从「命中 N 条」变成「第 i / N 条」，视图逐条跳到命中处并高亮',
  ),
  WispWalkthroughStep(
    area: '会话内',
    action: '按一次 Esc',
    expectation: '退出搜索、回到进搜索前读到的那一段，光标回到输入框',
  ),
  WispWalkthroughStep(
    area: '会话内',
    action: '再按一次 Esc（光标原本在输入框）',
    expectation: '第一下只收走光标（草稿还在），第二下退出会话回列表',
  ),
  WispWalkthroughStep(
    area: '单栏（手机宽度）',
    action: '进入会话后点「返回会话列表」',
    expectation: '回到列表时焦点落在刚才那一行，能直接按 ↑ ↓ 继续挑会话',
  ),
];

// ---------------------------------------------------------------------------
// 进度：按位存。第 index 位为 1 表示第 index+1 条已经过。
//
// 位运算只写这一份，界面、状态、用例都调这里——否则"哪一位对应第几条"
// 迟早会在三处写出三种错法。
// ---------------------------------------------------------------------------

/// 把第 [index] 条标成过（[done] 为真）或没过。
int walkthroughMaskWith(int mask, int index, bool done) {
  if (index < 0 || index >= wispKeyboardWalkthrough.length) return mask;
  final int bit = 1 << index;
  return done ? (mask | bit) : (mask & ~bit);
}

/// 第 [index] 条过没过。
bool walkthroughStepDone(int mask, int index) {
  if (index < 0 || index >= wispKeyboardWalkthrough.length) return false;
  return (mask & (1 << index)) != 0;
}

/// 过了几条。清单长度固定，直接按长度数，忽略高位上的脏数据。
int walkthroughDoneCount(int mask) {
  int count = 0;
  for (int i = 0; i < wispKeyboardWalkthrough.length; i++) {
    if (walkthroughStepDone(mask, i)) count++;
  }
  return count;
}

/// 全过了没有。
bool walkthroughAllDone(int mask) =>
    walkthroughDoneCount(mask) == wispKeyboardWalkthrough.length;

// ---------------------------------------------------------------------------
// 结果文本：走查做完了，得能把结论带出来。
//
// 这份清单守的全是"人看着有没有反馈"的事，机器的截图和用例都替不了。
// 但走查的人（尤其不在同一台机器前）说不出"第几条、看到了什么"，反馈就
// 只剩"感觉还行"，等于白走。所以给一个复制按钮，把版本号、过了几条、
// 没过的是哪几条拼成一段纯文本，粘出来就能直接对上号。
//
// 只写没过的那几条，不列已过的：已过的没有待办信息，列出来只会把真正
// 要看的三行淹掉。
// ---------------------------------------------------------------------------

/// 拼一段可直接粘贴的走查结论。[version] 用当前版本号，好让收到的人知道
/// 这份结论是对着哪一版做的。
String walkthroughReport(int mask, String version) {
  final StringBuffer buffer = StringBuffer();
  final int done = walkthroughDoneCount(mask);
  final int total = wispKeyboardWalkthrough.length;
  buffer.writeln('Wisp $version · 键盘走查 $done/$total');

  final List<String> pending = <String>[];
  int pendingCount = 0;
  for (int i = 0; i < total; i++) {
    if (walkthroughStepDone(mask, i)) continue;
    final WispWalkthroughStep step = wispKeyboardWalkthrough[i];
    pendingCount++;
    pending.add('${i + 1}. ${step.area} · ${step.action}');
    pending.add('   该看到：${step.expectation}');
  }

  if (pendingCount == 0) {
    buffer.write('$total 条全过。');
  } else {
    buffer.writeln('没过的 $pendingCount 条：');
    for (final String line in pending) {
      buffer.writeln(line);
    }
  }
  return buffer.toString().trimRight();
}