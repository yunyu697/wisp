import 'package:flutter/foundation.dart';

/// 键盘走查清单：把 2.5.7~2.5.16 这一串"焦点 / 搜索 / 快捷键"的行为写成
/// 一条条可执行的检查，由人（或调试构建里的引导页）逐项过一遍。
///
/// 为什么要有这份东西：这些行为一直只有 widget 用例在守，用例能证明"焦点
/// 落在哪个节点上"，证明不了"人看着有没有反馈"。真机走查的判据必须写在
/// 清单里，否则每次走查都是即兴发挥，走完也说不清漏没漏。
///
/// 只在调试构建露出（见 [WispDebugFlags]）：正式包里不该多一个这样的入口。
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

/// 调试开关：只在调试构建里为 true。
///
/// 做成可变静态而不是直接用 `kDebugMode`，是为了让用例能翻成 false，
/// 验证"正式包里这个入口确实不出现"。
class WispDebugFlags {
  const WispDebugFlags._();

  static bool keyboardWalkthrough = kDebugMode;
}