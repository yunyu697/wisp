import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/hotkeys.dart';

/// 在应用根部收 `Ctrl/Cmd+F`，焦点在哪儿都收得到。
///
/// 这一层不参与布局、也不占焦点：它挂的是 `HardwareKeyboard` 的原始回调，
/// 从 focus 树外面绕过去。正因为它绕过了 focus 树，"焦点掉到根 scope 就按不动"
/// 这个洞才补得上——`Shortcuts` 那套是跟着焦点冒泡走的，焦点在 root 上时
/// 它根本不在冒泡路径里。
///
/// 代价是它比 focus 链更晚也一定会被叫到（`HardwareKeyboard` 把同一次按键
/// 派给所有 handler，不会因为前面处理过就停）。所以去重放在 [WispFind.send]
/// 里，按事件的 timeStamp 认"这是同一次按下"。
class FindHotkeyScope extends StatefulWidget {
  const FindHotkeyScope({super.key, required this.child});

  final Widget child;

  @override
  State<FindHotkeyScope> createState() => _FindHotkeyScopeState();
}

class _FindHotkeyScopeState extends State<FindHotkeyScope> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    // 只认第一次按下：长按的 repeat 不该反复清词。
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyF) return false;
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    // Alt 组合留给系统（Ctrl+Alt+F 在一些桌面环境里有别的含义）。
    if (keyboard.isAltPressed) return false;
    if (!keyboard.isControlPressed && !keyboard.isMetaPressed) return false;
    return WispFind.send(event);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}