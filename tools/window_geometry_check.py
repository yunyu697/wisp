"""真实窗口几何门禁：起真实进程，量主窗口外框 == 客户区 == Flutter 子视图。

背景：2.12.1 主壳错位是原生 WM_NCCALCSIZE 用陈旧外框快照覆写客户区导致的，
Dart 侧的 widget 探针与 golden 都在假视口里，观察不到真实 HWND 几何；CI 之前
只编译链接、不起真实窗口，这类原生盲区只能靠装机人工看。本脚本在 Windows 构建
产物上起真实进程，从外部读外框 / 客户区 / 子视图矩形，跨两个以上尺寸断言三者
一致，把原生几何纳入自动门。

用法：
    python tools/window_geometry_check.py <wisp.exe 路径> [--wait 8]

退出码：0 三帧几何全一致；1 找不到窗口、缺子视图或任一帧外框/客户区/子视图
尺寸（或原点）对不上。脚本只做只读读数与外部缩放，不改产品代码。
"""

import ctypes
import ctypes.wintypes as wt
import subprocess
import sys
import time

# CI Windows runner 的 stdout 默认 cp1252，诊断串里的中文会触发
# UnicodeEncodeError 把门禁打崩（几何其实已通过）。强制 UTF-8 输出，
# 实在编码不了的字符替换掉，而不是让脚本退出非 0。
for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(encoding="utf-8", errors="replace")
    except (AttributeError, ValueError):
        pass

user32 = ctypes.windll.user32

# per-monitor v2：跨进程读数不被系统按 DPI 虚拟化 ÷2，拿到物理像素。
try:
    ctypes.windll.user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
except OSError:
    pass

GW_CHILD = 5
SWP_NOMOVE = 0x0040
SWP_NOACTIVATE = 0x0010
SW_MAXIMIZE = 3
SW_MINIMIZE = 6
SW_RESTORE = 9

# 两档都高于应用最小窗口（900×600 逻辑），避免被 WM_GETMINMAXINFO 钳回最小尺寸，
# 保证测到的是一次真实缩放后的几何。
RESIZE_SIZES = [(2400, 1500), (2000, 1300)]


class RECT(ctypes.Structure):
    _fields_ = [
        ("left", wt.LONG),
        ("top", wt.LONG),
        ("right", wt.LONG),
        ("bottom", wt.LONG),
    ]


def find_window(title="Wisp"):
    found = []

    @ctypes.WINFUNCTYPE(wt.BOOL, wt.HWND, wt.LPARAM)
    def callback(hwnd, _):
        n = user32.GetWindowTextLengthW(hwnd)
        if n:
            buf = ctypes.create_unicode_buffer(n + 1)
            user32.GetWindowTextW(hwnd, buf, n + 1)
            if buf.value == title:
                found.append(hwnd)
        return True

    user32.EnumWindows(callback, 0)
    return found[0] if found else None


def outer_rect(hwnd):
    r = RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(r))
    return r.left, r.top, r.right, r.bottom


def client_rect(hwnd):
    r = RECT()
    user32.GetClientRect(hwnd, ctypes.byref(r))
    pt = wt.POINT(0, 0)
    user32.ClientToScreen(hwnd, ctypes.byref(pt))
    return pt.x, pt.y, pt.x + r.right, pt.y + r.bottom


def measure(hwnd):
    outer = outer_rect(hwnd)
    client = client_rect(hwnd)
    child = user32.GetWindow(hwnd, GW_CHILD)
    child = outer_rect(child) if child else None
    return outer, client, child


def report(tag, outer, client, child, problems, warnings=None,
           requested=None, zoomed=False):
    ow, oh = outer[2] - outer[0], outer[3] - outer[1]
    cw, ch = client[2] - client[0], client[3] - client[1]
    cw_child = (child[2] - child[0]) if child else None
    ch_child = (child[3] - child[1]) if child else None
    print(f"GEOMETRY|{tag}|outer={outer}|client={client}|child={child}")
    print(
        f"GEOMETRY|{tag}|W outer/client/child="
        f"{ow}/{cw}/{cw_child} H={oh}/{ch}/{ch_child}"
    )

    # 环境把窗口钳回最小/工作区尺寸时，请求的缩放根本没生效；此时三相等是
    # 真空通过，必须单独告警，不能和真实 post-resize 几何混在一起。
    if requested is not None:
        rw, rh = requested
        if abs(ow - rw) > 1 or abs(oh - rh) > 1:
            print(
                f"GEOMETRY|WARN|{tag}|窗口被钳回 {ow}×{oh}，"
                f"未达到请求 {rw}×{rh}，本帧几何跟随未被实测"
            )
            if warnings is not None:
                warnings.append(tag)

    if child is None:
        problems.append(f"[{tag}] 主窗口没有 Flutter 子视图")
        return
    # 子视图必须铺满客户区（这条在最大化态同样必须成立）。
    if client != child:
        problems.append(f"[{tag}] 客户区与子视图不一致 client={client} child={child}")
    # 最大化态保留系统非客户边距，outer 与 client 本就相差标准边框，不要求相等；
    # 正常态客户区铺满整个外框，原点与宽高都要一致。
    if zoomed:
        if not (client[0] >= outer[0] and client[1] >= outer[1]
                and client[2] <= outer[2] and client[3] <= outer[3]):
            problems.append(f"[{tag}] 最大化客户区越出外框 outer={outer} client={client}")
    elif outer != client:
        problems.append(f"[{tag}] 外框与客户区不一致 outer={outer} client={client}")


def main():
    exe = sys.argv[1]
    wait = 8
    if "--wait" in sys.argv:
        wait = int(sys.argv[sys.argv.index("--wait") + 1])

    try:
        proc = subprocess.Popen([exe])
    except OSError as e:
        print(f"GEOMETRY|FAIL|无法启动 {exe}: {e}")
        return 1

    hwnd = None
    for _ in range(40):
        time.sleep(0.5)
        hwnd = find_window()
        if hwnd:
            break

    if not hwnd:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
        print("GEOMETRY|FAIL|启动后未找到主窗口，真实窗口无法在本环境拉起")
        return 1

    print(f"GEOMETRY|boot|hwnd={hwnd} pid={proc.pid}")
    time.sleep(wait)

    problems = []
    warnings = []
    report("boot", *measure(hwnd), problems=problems, warnings=warnings)

    for i, (w, h) in enumerate(RESIZE_SIZES, start=1):
        user32.SetWindowPos(hwnd, 0, 0, 0, w, h, SWP_NOMOVE | SWP_NOACTIVATE)
        time.sleep(1.0)
        report(f"resize-{i}-{w}x{h}", *measure(hwnd), problems=problems,
               warnings=warnings, requested=(w, h))

    # 最大化 → 还原：隐藏→露面这类过渡态是旧帧/陈旧子视图矩形最容易掉队的
    # 路径，静态 SetWindowPos 两档覆盖不到。最大化态保留系统边框，outer 与
    # client 不必相等；还原回正常态后必须三对齐。
    user32.ShowWindow(hwnd, SW_MAXIMIZE)
    time.sleep(1.0)
    report("maximize", *measure(hwnd), problems=problems, warnings=warnings,
           zoomed=True)
    user32.ShowWindow(hwnd, SW_RESTORE)
    time.sleep(1.0)
    report("restore-after-max", *measure(hwnd), problems=problems,
           warnings=warnings)

    # 最小化 → 恢复：最小化窗口矩形落在 -32000 桌面外，不参与相等断言；
    # 只测恢复到正常态后的对齐。
    user32.ShowWindow(hwnd, SW_MINIMIZE)
    time.sleep(0.8)
    user32.ShowWindow(hwnd, SW_RESTORE)
    time.sleep(1.0)
    report("restore-after-min", *measure(hwnd), problems=problems,
           warnings=warnings)

    proc.terminate()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()

    if problems:
        print("GEOMETRY|FAIL|" + "; ".join(problems))
        return 1
    if warnings:
        print(
            "GEOMETRY|PASS|外框 == 客户区 == 子视图；但 "
            f"{len(warnings)} 帧被环境钳回，post-resize 跟随未实测："
            + ", ".join(warnings)
        )
    else:
        print("GEOMETRY|PASS|外框 == 客户区 == 子视图，跨两档尺寸一致")
    return 0


if __name__ == "__main__":
    sys.exit(main())
