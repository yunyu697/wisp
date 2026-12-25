import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Windows 原生层的源码级编译护栏。
///
/// 本机没有可用的 MSVC 工具链，C++ 只能靠 CI 编译；而 const 一致性这类错误
/// 在 Dart 侧完全看不出来。v2.0.0 首轮 CI 就是这么挂的：悬浮球退役时把
/// `BallWorkArea() const` 改名成 `ToastWorkArea() const`，定位依据却从成员
/// HWND 换成了 `Win32Window::GetHandle()`（非 const 方法），MSVC 直接 C2662。
/// 这里把这类错误挡在推 tag 之前。
void main() {
  final File cpp = File('windows/runner/flutter_window.cpp');
  final File header = File('windows/runner/flutter_window.h');

  late String cppText;
  late String headerText;

  setUpAll(() {
    cppText = cpp.readAsStringSync();
    headerText = header.readAsStringSync();
  });

  String bodyOf(String source, int openBrace) {
    int depth = 1;
    int i = openBrace + 1;
    while (i < source.length && depth > 0) {
      if (source[i] == '{') depth++;
      if (source[i] == '}') depth--;
      i++;
    }
    return source.substring(openBrace + 1, i - 1);
  }

  test('通知卡落点函数不能是 const（要调非 const 的 GetHandle）', () {
    expect(cppText, contains('FlutterWindow::ToastWorkArea()'),
        reason: '通知卡定位函数应仍在 Windows 原生层');
    expect(cppText, isNot(contains('FlutterWindow::ToastWorkArea() const')),
        reason: 'const 成员函数里调不到 Win32Window::GetHandle()，CI 会报 C2662');
    expect(headerText, contains('RECT ToastWorkArea();'),
        reason: '头文件声明必须和 cpp 定义同步去掉 const');
    expect(headerText, isNot(contains('ToastWorkArea() const')),
        reason: '头文件里残留 const 声明同样会编译失败');
  });

  test('任何 const 成员函数体内都不调用 GetHandle()', () {
    // 找所有形如 `... ) const {` 的定义，逐个检查函数体。
    // 当前 cpp 里已无 const 成员函数，扫到 0 个是正常的；
    // 这条护栏针对的是「以后又有人给通知卡定位函数加回 const」。
    final RegExp constFn = RegExp(r'\)\s*const\s*\{');
    for (final Match match in constFn.allMatches(cppText)) {
      final int open = cppText.indexOf('{', match.start);
      final String body = bodyOf(cppText, open);
      expect(body.contains('GetHandle()'), isFalse,
          reason: 'const 成员函数调用了非 const 的 GetHandle()：'
              '${cppText.substring(match.start, (match.start + 80).clamp(0, cppText.length))}');
    }
  });

  test('桌面窗口默认横向、最小宽度守住两栏', () {
    final RegExp defaultW =
        RegExp(r'constexpr int kDefaultWindowWidth = (\d+);');
    final RegExp defaultH =
        RegExp(r'constexpr int kDefaultWindowHeight = (\d+);');
    final RegExp minW = RegExp(r'constexpr LONG kMinWindowWidth = (\d+);');
    final RegExp minH = RegExp(r'constexpr LONG kMinWindowHeight = (\d+);');

    final int dw = int.parse(defaultW.firstMatch(cppText)!.group(1)!);
    final int dh = int.parse(defaultH.firstMatch(cppText)!.group(1)!);
    final int mw = int.parse(minW.firstMatch(cppText)!.group(1)!);
    final int mh = int.parse(minH.firstMatch(cppText)!.group(1)!);

    expect(dw, greaterThanOrEqualTo(1200),
        reason: '桌面首次启动应直接进三栏，不能再给手机竖屏');
    expect(dw, greaterThan(dh),
        reason: '默认窗口必须是横向，440×820 竖屏就是“桌面像手机”的根因');
    expect(mw, greaterThanOrEqualTo(900),
        reason: '900 是导航轨 56 + 会话栏 280 + 聊天区 564 的两栏下限');
    expect(mh, greaterThanOrEqualTo(600));
  });

  test('cpp 里的 FlutterWindow 方法在头文件中都有声明', () {
    final RegExp def = RegExp(r'FlutterWindow::(\w+)\s*\(');
    final Set<String> names = <String>{};
    for (final Match match in def.allMatches(cppText)) {
      names.add(match.group(1)!);
    }
    expect(names.length, greaterThan(10), reason: '解析不到足够的原生方法');
    for (final String name in names) {
      expect(headerText.contains('$name('), isTrue,
          reason: 'cpp 里有 FlutterWindow::$name 的定义，头文件却找不到声明');
    }
  });

  test('NCCALCSIZE 客户区不能用陈旧外框快照覆写（2.12.1 错位根因回归）', () {
    // 只取 WM_NCCALCSIZE 这一支的 if 体，不把后面 WM_NCHITTEST 里的
    // GetWindowRect 边缘热区算进来——那一支读数是允许的。
    final RegExp nc = RegExp(r'message == WM_NCCALCSIZE\b');
    final Match? ncMatch = nc.firstMatch(cppText);
    expect(ncMatch, isNotNull, reason: '必须保留 WM_NCCALCSIZE 原生处理块');
    // 关键词在最外层 if 内部，向前回溯取最外层 `if (`，避免误取内层 IsZoomed 分支。
    final int ifOpen = cppText.lastIndexOf('if (', ncMatch!.start);
    expect(ifOpen, greaterThan(0), reason: '定位不到 NCCALCSIZE 的 if 语句');
    final String body = bodyOf(cppText, cppText.indexOf('{', ifOpen));

    // 最大化态交还系统：保留任务栏避让与边框，不自铺。
    expect(body, contains('IsZoomed(hwnd)'),
        reason: '最大化态必须用 IsZoomed 判定并交还系统');
    expect(body, contains('return DefWindowProc(hwnd, message, wparam, lparam);'),
        reason: '最大化分支必须走 DefWindowProc 交还默认处理');

    // 正常态：先存本次提议外框，DefWindowProc 走完非客户区计算，再回填该外框。
    final int captureIdx =
        body.indexOf('const RECT proposed_outer = params->rgrc[0];');
    expect(captureIdx, greaterThanOrEqualTo(0),
        reason: '必须先把本次提议外框存到 proposed_outer，不能读陈旧快照');
    final int normalProcIdx = body.indexOf('DefWindowProc', captureIdx);
    expect(normalProcIdx, greaterThan(captureIdx),
        reason: '必须先存提议外框，再走 DefWindowProc 算非客户区');
    final int restoreIdx = body.indexOf('params->rgrc[0] = proposed_outer;');
    expect(restoreIdx, greaterThan(normalProcIdx),
        reason: 'DefWindowProc 之后再把客户区铺回本次提议外框');

    // 陈旧外框快照是 2.12.1 主壳错位的根因：本支内禁止 GetWindowRect 调用覆写 rgrc[0]。
    // 注释里提到该名字不算调用，这里只拦真实的 `GetWindowRect(` 取值。
    expect(body, isNot(contains('GetWindowRect(')),
        reason: 'NCCALCSIZE 支内禁止用 GetWindowRect 陈旧快照覆写客户区');
    expect(body, contains('WVR_REDRAW'),
        reason: '自绘标题栏铺满客户区后必须返回 WVR_REDRAW 重绘');

    // DefWindowProc 应有两处：最大化交还 + 正常态计算非客户区。
    final int procCount =
        'DefWindowProc(hwnd, message, wparam, lparam)'.allMatches(body).length;
    expect(procCount, greaterThanOrEqualTo(2),
        reason: '最大化与正常态各应有一次 DefWindowProc');
  });

  test('引擎视图必须把 WM_NCHITTEST 转发给顶层窗口（边缘缩放热区回归）', () {
    // 铺满客户区的 FLUTTERVIEW 子视图会把系统命中测试收走，其原过程一律
    // 返回 HTCLIENT；若不转发，顶层窗口的边缘缩放热区永远收不到，窗口只能
    // 最大化、拖边调不动。护栏钉死子视图过程替换 + 转发这条链。
    final File winCpp = File('windows/runner/win32_window.cpp');
    final File winHeader = File('windows/runner/win32_window.h');
    final String winCppText = winCpp.readAsStringSync();
    final String winHeaderText = winHeader.readAsStringSync();

    expect(winCppText, contains('ChildViewProc'),
        reason: '必须存在引擎视图过程替换函数');
    expect(winHeaderText, contains('ChildViewProc'),
        reason: '头文件必须声明 ChildViewProc');
    expect(winCppText, contains('SetWindowLongPtr('),
        reason: 'SetChildContent 必须替换子视图窗口过程');
    expect(winCppText, contains('SendMessage(parent, message, wparam, lparam)'),
        reason: 'NCHITTEST 必须先交顶层窗口判定边缘热区');
    expect(winCppText, contains('CallWindowProc(that->original_child_proc_'),
        reason: '内部区域必须退回引擎视图原过程，不能吞掉正常鼠标输入');
  });

  test('引擎视图必须把非客户区按下/松开转发给顶层窗（缩放热区起循环回归）', () {
    // 仅转发 WM_NCHITTEST 只决定光标形态；落在边缘缩放/标题非客户区的
    // WM_NCLBUTTONDOWN / WM_NCLBUTTONUP 若留在子视图，父窗 DefWindowProc
    // 起不了缩放/移动循环。护栏钉死这条按下/松开转发链，避免热区只有光标、
    // 拖不动。
    final File winCpp = File('windows/runner/win32_window.cpp');
    final String winCppText = winCpp.readAsStringSync();

    expect(winCppText, contains('WM_NCLBUTTONDOWN'),
        reason: '子视图过程必须拦截非客户区左键按下并转发顶层窗');
    expect(winCppText, contains('WM_NCLBUTTONUP'),
        reason: '子视图过程必须拦截非客户区左键松开并转发顶层窗');
    expect(winCppText, contains('ReleaseCapture()'),
        reason: '转发前必须先释放子视图上的鼠标捕获');
    expect(winCppText, contains('PostMessage(parent, message, wparam, lparam)'),
        reason: '非客户区动作须异步投递到顶层窗，由父窗 DefWindowProc 起循环');
  });

  test('WM_EXITSIZEMOVE 松手后必须补绘连扫（拖拽/缩放残影回归）', () {
    // 拖拽 / 缩放松手后若不补绘，Impeller 交换链旧帧可能在旧位置留下一串
    // 残影。复用既有 ForceMainWindowRepaint + ScheduleRestoreRedraws 连扫，
    // 钉死这条触发路径，避免以后又被改回只落盘位置。
    final RegExp ex = RegExp(r'message == WM_EXITSIZEMOVE\b');
    final Match? exMatch = ex.firstMatch(cppText);
    expect(exMatch, isNotNull, reason: '必须保留 WM_EXITSIZEMOVE 分支');
    final int ifOpen = cppText.lastIndexOf('if (', exMatch!.start);
    final String body = bodyOf(cppText, cppText.indexOf('{', ifOpen));
    expect(body, contains('SaveWindowPlacement()'),
        reason: '松手后仍要落盘窗口位置');
    expect(body, contains('ForceMainWindowRepaint()'),
        reason: '松手后必须先强制重绘一次');
    expect(body, contains('ScheduleRestoreRedraws()'),
        reason: '松手后必须启动异步连扫覆盖交换链重建空窗');
  });

  test('去 caption 的自绘标题栏必须显式要求窗口外框圆角（2.12.0 回归）', () {
    // 2.12.0 自绘标题栏去掉 WS_CAPTION 后，窗口变为非标准边框，DWM 不再按
    // 默认给外框圆角；必须在主窗口上显式设 DWMWCP_ROUND，恢复改之前的外框形状。
    expect(cppText, contains('DWMWA_WINDOW_CORNER_PREFERENCE'),
        reason: '必须引入窗口圆角偏好属性（33）');
    expect(cppText, contains('DWMWCP_ROUND'),
        reason: '圆角偏好须取 DWMWCP_ROUND（2）');
    expect(
      cppText,
      contains('DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE'),
      reason: '必须在主窗口上设置圆角偏好属性，否则未来标题栏改动会再次把圆角改没');
  });
}
