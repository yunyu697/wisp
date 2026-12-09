/// 应用级「查找」（Ctrl/Cmd+F）的落点登记表。
///
/// 为什么不在页面里各判各的键：页面的 `Focus.onKeyEvent` 只有在焦点落在
/// 这一页里面的时候才收得到。焦点一旦掉到根 scope——窄窗口（<900）进来时
/// 刻意不抢输入框、弹层关掉之后、点了没有焦点的空白处——`Ctrl/Cmd+F` 就哑了，
/// 用户看到的是"这个快捷键时灵时不灵"。所以按键统一在应用根部收，再按优先级
/// 派给当前真正接得住的那一页：会话里是"搜这段对话"，列表上是"搜会话"。
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show KeyEvent;

typedef WispFindHandler = void Function();

class _Entry {
  _Entry(this.owner, this.handler, this.priority);

  final Object owner;
  final WispFindHandler handler;
  final int priority;
}

class WispFind {
  WispFind._();

  static final List<_Entry> _entries = <_Entry>[];

  /// 同一次按下会同时经过「页面焦点链」和「应用根部」两条路，两条路都
  /// 调到这里。按事件对象本身认身份（同一个 `KeyEvent` 实例被两条路各收一次），
  /// 只派发一次——否则每按一下 Ctrl+F 都会把手刚打的搜索词清两遍。
  ///
  /// 不用 `timeStamp` 认：测试里模拟按键的 timeStamp 默认都是 0，
  /// 用它去重会让同一用例里的第二次 Ctrl+F 直接失效。
  static KeyEvent? _lastEvent;

  /// 登记一个落点。[priority] 大的先接：会话里（20）压过列表（10），
  /// 三栏同时在屏时 Ctrl+F 指的是"搜这段对话"，这是 2.5.10 定下的口径。
  static void register(
    Object owner,
    WispFindHandler handler, {
    int priority = 0,
  }) {
    _entries.removeWhere((_Entry e) => identical(e.owner, owner));
    _entries
      ..add(_Entry(owner, handler, priority))
      ..sort((_Entry a, _Entry b) => b.priority.compareTo(a.priority));
  }

  static void unregister(Object owner) {
    _entries.removeWhere((_Entry e) => identical(e.owner, owner));
  }

  /// 派发一次「查找」；有落点返回 true（调用方据此吃掉这个按键）。
  ///
  /// [event] 为空表示程序化调用（测试、菜单项），不做去重。
  static bool send([KeyEvent? event]) {
    if (event != null) {
      if (identical(event, _lastEvent)) return true;
      _lastEvent = event;
    }
    if (_entries.isEmpty) return false;
    _entries.first.handler();
    return true;
  }

  /// 只给测试用：把去重标记和登记表清空，免得用例之间互相串。
  @visibleForTesting
  static void resetForTest() {
    _entries.clear();
    _lastEvent = null;
  }
}