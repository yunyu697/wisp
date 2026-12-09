#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <shlobj.h>
#include <shellapi.h>
#include <windows.h>

#include "flutter_window.h"
#include "keepalive_service.h"
#include "utils.h"
#include "win32_window.h"

namespace {

// 只允许一个界面实例。
//
// 两个实例同时跑会各自去绑 53317：后启动的那个绑不上，界面上看着"服务起不来"，
// 用户在第一个窗口里又看不到对方发的请求——这就是"越用越怪"的来源之一。
// 第二次启动的正确行为是：把已经开着的窗口拉到前面，然后自己退出。
//
// 注意：命令行模式（--wisp-send / --wisp-selftest / --wisp-openurl）是脚本化的
// 一次性任务，必须能和界面实例共存，否则自测与命令行发送会直接失效。
bool IsCommandLineMode(const std::wstring &command_line) {
  return command_line.find(L"--wisp-send=") != std::wstring::npos ||
         command_line.find(L"--wisp-selftest") != std::wstring::npos ||
         command_line.find(L"--wisp-openurl=") != std::wstring::npos;
}

// 把已存在的窗口恢复并置前。找不到窗口也照样退出——宁可让用户再点一次，
// 也不要出现"两个窗口抢同一个端口"的状态。
void ActivateExistingWindow() {
  // 类名和 win32_window.cpp 里的 kWindowClassName 必须一致；那边是 .cpp 内的
  // 局部常量，这里只能写字面量，改类名时两处一起改。
  HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", nullptr);
  if (existing == nullptr) {
    return;
  }
  // 窗口"看不见"有三种，得分开处理：
  //   · 最小化——IsIconic 为真，SW_RESTORE 才有效；
  //   · 收进托盘——WM_CLOSE 时走的是 SW_HIDE，窗口还在，IsIconic 为假；
  //   · 静默启动——窗口建好了但从没显示过，IsIconic 也为假。
  // 只判 IsIconic 会漏掉后两种：SetForegroundWindow 对着一个不可见的窗口
  // 什么也不会发生，第二个进程随即退出，用户看到的就是"点了图标没反应"。
  if (::IsIconic(existing)) {
    ::ShowWindow(existing, SW_RESTORE);
  } else if (!::IsWindowVisible(existing)) {
    ::ShowWindow(existing, SW_SHOWNORMAL);
  }
  ::SetForegroundWindow(existing);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // 服务模式：作为看护服务运行，不初始化 Flutter、不建窗口。
  // 服务由 SCM 启动，进程里没有消息循环可用，必须最先分流。
  if (command_line != nullptr && wcsstr(command_line, L"--wisp-service") != nullptr) {
    return RunKeepAliveService();
  }

  const std::wstring full_command_line =
      command_line != nullptr ? std::wstring(command_line) : std::wstring();

  // 单实例门禁：放在最前面，连 COM、Dart 工程都不用初始化。
  // mutex 用 Local\ 前缀（每个登录会话一把），多用户登录互不影响。
  HANDLE instance_mutex = nullptr;
  if (!IsCommandLineMode(full_command_line)) {
    instance_mutex = ::CreateMutexW(nullptr, TRUE, L"Local\\Wisp.Desktop.SingleInstance");
    if (instance_mutex != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
      ActivateExistingWindow();
      ::CloseHandle(instance_mutex);
      return EXIT_SUCCESS;
    }
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // 正常启动（手动或被服务拉起）：清除托盘退出留下的标记，
  // 服务守护随即恢复工作。
  DeleteUserExitFlag();

  // 初始化 COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  // 给进程一个明确的应用标识，任务栏和托盘才能正确归组、正确显示图标，
  // 否则窗口会挂到宿主程序名下，图标也可能显示成默认的空白块。
  ::SetCurrentProcessExplicitAppUserModelID(L"Wisp.Desktop");

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Wisp", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
