#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""静态契约体检（Dart 版）：不跑 App，就能挡住「引用对不上」这一类错。

口径来自 UFA 第十八把（ui-feature-audit v1.58.3 的 `scripts/contract-probe.py`），
按 Wisp 的实际形态换成 Dart 的四条判据。判据本体在技能里只有一份、且只认
Python + JS/HTML/CSS；Wisp 是 Flutter 项目，直接拿那份来跑会让六项全部打
「未校验」然后退 0——那是假绿，比不查更糟。所以这里不复制它的实现，只把
同一条道理（引用与实际求差、按后果分三级、例外必须留痕）落在 Dart 上：

  C1 路径契约  客户端引用的 WispProtocol.*Path，接收端 switch 里没有对应分支 → P0
  C2 元素契约  测试里 find.byKey(Key('x'))，lib 里找不到这个 Key → P0
  C3 临时件配对 同一函数内创建临时资源多于清理 → P0
  C4 吞错       catch 块空着：块内有写盘/删除/改名/起停 → P1，纯读 → P2
  C5 语法       交给 `flutter analyze`，本脚本不重复实现（没跑就打印「未校验」）

例外留痕：确认是误判，在对应行写 `// noqa: SWALLOW <理由>`，理由写在同一行。

用法：
    python tools/check_contract.py            # 只看 P0/P1
    python tools/check_contract.py --all      # 连 P2
    python tools/check_contract.py --json
    python tools/check_contract.py --analyze  # 顺带跑 flutter analyze
    python tools/check_contract.py --self-test  # 先证会红

退出码：0 全过 / 1 有 P0 或 P1 / 2 没找到配置 / 3 自检没过
"""
from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

LEVEL_ORDER = {"P0": 0, "P1": 1, "P2": 2}
findings: list[dict] = []
skipped: list[str] = []

KEYWORDS = {
    "if", "for", "while", "switch", "catch", "try", "else", "do", "when",
    "on", "finally", "return", "in", "is", "as", "new",
}

DANGER = re.compile(
    r"\.(?:writeAs\w+|openWrite|rename|copy)\b|\bProcess\.(?:run|runSync|start)\b"
)
CREATE = re.compile(r"\b(?:createTemp|openWrite)\b")
CLEAN = re.compile(r"\.(?:delete|rename)\b")


def add(level: str, area: str, where: str, msg: str, detail: str = "") -> None:
    findings.append({"level": level, "area": area, "where": where, "msg": msg, "detail": detail})


def note(what: str) -> None:
    skipped.append(what)


def read(p: Path) -> str:
    return p.read_text(encoding="utf-8-sig", errors="replace")


def mask(src: str, strings: bool = True) -> str:
    """把注释与字符串换成等长空格（保留换行），位置与原文一一对应。

    这样后续所有括号匹配都能直接用下标，而调用名、常量名这些我们真正要比对的
    标识符不在字符串/注释里，换成空格不影响判据。差值按「字符个数」算账的
    老问题（注释里写一句创建就能骗过计数）也就被挡住了。

    strings=False 时只抹注释、留着字符串——查 Key 的取值必须看得见字面量，
    但同一行里注释提到的 `Key('x')` 不能算作引用（实测被注释误报过两条）。
    """
    out = list(src)
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        nxt = src[i + 1] if i + 1 < n else ""
        if c == "/" and nxt == "/":
            while i < n and src[i] != "\n":
                out[i] = " "
                i += 1
            continue
        if c == "/" and nxt == "*":
            while i < n and not (src[i] == "*" and i + 1 < n and src[i + 1] == "/"):
                if src[i] != "\n":
                    out[i] = " "
                i += 1
            for k in (i, i + 1):
                if k < n:
                    out[k] = " "
            i += 2
            continue
        if strings and c in "'\"":
            triple = src[i:i + 3]
            if triple in ("'''", '"""'):
                out[i] = out[i + 1] = out[i + 2] = " "
                i += 3
                while i < n:
                    if src[i:i + 3] == triple:
                        out[i] = out[i + 1] = out[i + 2] = " "
                        i += 3
                        break
                    if src[i] != "\n":
                        out[i] = " "
                    i += 1
                continue
            out[i] = " "
            i += 1
            while i < n:
                if src[i] == "\\" and i + 1 < n:
                    out[i] = " "
                    if src[i + 1] != "\n":
                        out[i + 1] = " "
                    i += 2
                    continue
                if src[i] == c:
                    out[i] = " "
                    i += 1
                    break
                if src[i] != "\n":
                    out[i] = " "
                i += 1
            continue
        i += 1
    return "".join(out)


def line_of(src: str, idx: int) -> int:
    return src.count("\n", 0, idx) + 1


def match_brace(m: str, start: int) -> int:
    """从 '{' 或 '(' 的下标出发，返回与之配对的闭合下标；找不到返回 -1。"""
    open_c = m[start]
    close_c = {"{": "}", "(": ")", "[": "]"}[open_c]
    depth = 0
    for i in range(start, len(m)):
        if m[i] == open_c:
            depth += 1
        elif m[i] == close_c:
            depth -= 1
            if depth == 0:
                return i
    return -1


def dart_files(root: Path, dirs: list[str], exclude: list[str]) -> list[Path]:
    out = []
    for d in dirs:
        base = root / d
        if not base.exists():
            continue
        for p in sorted(base.rglob("*.dart")):
            rel = p.relative_to(root).as_posix()
            if any(rel.startswith(x.rstrip("/")) for x in exclude):
                continue
            out.append(p)
    return out


def functions(m: str) -> list[tuple[str, int, int]]:
    """(函数名, 函数体起, 函数体止)：只认「标识符 + 参数表 + {」的形态。

    if/for/while/switch/catch 这些控制流块不算函数边界——它们的函数体仍然
    落在外层函数里，否则一个 if 里的创建会被算成独立作用域而漏报。
    """
    out = []
    for i, ch in enumerate(m):
        if ch != "{":
            continue
        j = i - 1
        while j >= 0 and m[j] in " \t\r\n":
            j -= 1
        # `Future<void> f() async {` / `Stream<int> f() async* {`：
        # 修饰符夹在参数表与函数体之间，跳过去才认得出这是函数而不是控制流块。
        for mod in ("async*", "async", "sync*"):
            if j >= len(mod) - 1 and m[j - len(mod) + 1:j + 1] == mod:
                j -= len(mod)
                while j >= 0 and m[j] in " \t\r\n":
                    j -= 1
                break
        if j < 0 or m[j] != ")":
            continue
        open_paren = match_open(m, j)
        if open_paren < 0:
            continue
        k = open_paren - 1
        while k >= 0 and m[k] in " \t\r\n":
            k -= 1
        end = k + 1
        while k >= 0 and (m[k].isalnum() or m[k] in "_$"):
            k -= 1
        name = m[k + 1:end]
        if not name or name in KEYWORDS:
            continue
        if k >= 0 and m[k] == ".":
            continue
        close = match_brace(m, i)
        if close < 0:
            continue
        out.append((name, i, close))
    return out


def match_open(m: str, close_idx: int) -> int:
    depth = 0
    for i in range(close_idx, -1, -1):
        if m[i] == ")":
            depth += 1
        elif m[i] == "(":
            depth -= 1
            if depth == 0:
                return i
    return -1


def innermost(scopes, idx: int):
    best = None
    for s in scopes:
        if s[1] <= idx <= s[2]:
            if best is None or (s[2] - s[1]) < (best[2] - best[1]):
                best = s
    return best


# ---------- C1 路径契约 ----------
def check_paths(root: Path, cfg: dict) -> None:
    proto = cfg.get("protocol")
    server = cfg.get("server")
    if not proto or not server:
        note("路径契约（没配 protocol / server）")
        return
    pf, sf = root / proto, root / server
    if not pf.exists() or not sf.exists():
        note("路径契约（protocol 或 server 文件不存在）")
        return
    client_refs: dict[str, str] = {}
    cls = cfg.get("protocol_class", "WispProtocol")
    pat = re.compile(re.escape(cls) + r"\.(\w+Path)\b")
    for p in dart_files(root, cfg.get("dart", []), cfg.get("exclude", [])):
        if p.resolve() == sf.resolve():
            continue
        m = mask(read(p))
        for name in pat.findall(m):
            client_refs.setdefault(name, p.relative_to(root).as_posix())
    served = set(re.findall(r"case\s+" + re.escape(cls) + r"\.(\w+Path)\s*:", mask(read(sf))))
    for name in sorted(set(client_refs) - served):
        add("P0", "path", f"{client_refs[name]}",
            f"客户端用 WispProtocol.{name}，接收端 switch 里没有这个分支",
            "对端（含官方 LocalSend 客户端）照协议打过来会落到 404 分支，且只有那条路失效")


# ---------- C2 元素契约 ----------
KEY_RE = re.compile(r"\b(?:Value)?Key(?:<[^>]{0,40}>)?\(\s*'([^'$\\]+)'\s*\)")
KEY_RAW_RE = re.compile(r"\b(?:Value)?Key(?:<[^>]{0,40}>)?\(\s*'([^'\\]+)'\s*\)")
LIB_ASSIGN_RE = re.compile(r"\bkey:\s*(?:const\s+)?(?:Value)?Key(?:<[^>]{0,40}>)?\(\s*'([^'$\\]+)'")
LOOKUP_RE = re.compile(r"find\.byKey\(")


def check_keys(root: Path, cfg: dict) -> None:
    tests = dart_files(root, cfg.get("test", []), cfg.get("exclude", []))
    if not tests:
        note("元素契约（没配 test 目录）")
        return
    libs = dart_files(root, cfg.get("dart", []), cfg.get("exclude", []))
    declared: set[str] = set()
    prefixes: set[str] = set()
    for p in libs:
        text = mask(read(p), strings=False)
        declared |= set(KEY_RE.findall(text))
        # `ValueKey<String>('history-word-$word')`：值由变量拼出来，只能按前缀认。
        for raw in KEY_RAW_RE.findall(text):
            if "$" in raw:
                head = raw.split("$")[0]
                if head:
                    prefixes.add(head)
    # 用例自己挂的 Key 也算已声明：夹具里给容器挂个门牌再去找它，是合法的。
    for p in tests:
        declared |= set(LIB_ASSIGN_RE.findall(mask(read(p), strings=False)))
    for p in tests:
        for i, ln in enumerate(mask(read(p), strings=False).splitlines(), 1):
            if not LOOKUP_RE.search(ln):
                continue
            for k in KEY_RE.findall(ln):
                if k in declared or any(k.startswith(x) for x in prefixes):
                    continue
                add("P0", "key", f"{p.relative_to(root).as_posix()}:{i}",
                    f"测试找 Key('{k}')，lib 里没有这个 Key",
                    "find.byKey 永远找不到：用例要么直接失败，要么在 pump 里被当成空态蒙过去")


# ---------- C3 临时件配对 ----------
def check_tmp(root: Path, cfg: dict) -> None:
    for p in dart_files(root, cfg.get("dart", []), cfg.get("exclude", [])):
        src = read(p)
        m = mask(src)
        scopes = functions(m)
        for name, start, end in scopes:
            body = m[start:end + 1]
            mk = len(CREATE.findall(body))
            if not mk:
                continue
            rm = len(CLEAN.findall(body))
            if mk > rm:
                add("P0", "tmp", f"{p.relative_to(root).as_posix()}:{line_of(m, start)}",
                    f"函数 {name} 创建临时资源 {mk} 处、清理 {rm} 处",
                    "差额就是每调用一次漏一份：临时目录会一直长")


# ---------- C4 吞错 ----------
def check_swallow(root: Path, cfg: dict) -> None:
    for p in dart_files(root, cfg.get("dart", []), cfg.get("exclude", [])):
        src = read(p)
        m = mask(src)
        for mt in re.finditer(r"\btry\s*\{", m):
            try_open = m.index("{", mt.start())
            try_close = match_brace(m, try_open)
            if try_close < 0:
                continue
            danger = DANGER.findall(m[try_open:try_close + 1])
            # 收集紧随其后的 catch / on 处理器
            pos = try_close + 1
            while True:
                seg = m[pos:pos + 400]
                hm = re.match(r"\s*(?:on\s+[\w<>\[\],\s.?]+?\s*)?(?:catch\s*\([^)]*\)\s*)?(?::\s*)?\{", seg)
                if not hm:
                    break
                h_open = pos + seg.index("{")
                h_close = match_brace(m, h_open)
                if h_close < 0:
                    break
                silent = m[h_open + 1:h_close].strip(" \t\r\n;") == ""
                if silent:
                    # 豁免写在块里：`} catch (_) { // noqa: SWALLOW <理由> }`
                    # 或下一行注释都算——写成只认块外那一行会漏掉真实的留痕。
                    exempt = "SWALLOW" in src[h_open:h_close + 1]
                    if not exempt:
                        loc = f"{p.relative_to(root).as_posix()}:{line_of(m, h_open)}"
                        if danger:
                            add("P1", "swallow", loc,
                                "catch 空着，但 try 体里有 " + "/".join(sorted(set(danger))[:3]),
                                "动作失败会变成静默成功：界面/日志说成了，磁盘或服务没动")
                        else:
                            add("P2", "swallow", loc, "catch 后什么都不做，异常被吞掉",
                                "只读探测可接受；写路径上要留 `// noqa: SWALLOW <理由>` 或改成记日志")
                pos = h_close + 1


# ---------- C5 语法 ----------
def check_analyze(root: Path, cfg: dict) -> None:
    if not cfg.get("analyze"):
        note("语法（config 里 analyze=false，交给 flutter analyze 单独跑）")
        return
    exe = shutil.which("flutter") or shutil.which("dart")
    if exe is None:
        note("语法（本机没有 flutter/dart）")
        return
    args = [exe, "analyze", "--no-fatal-infos"] + cfg.get("analyze_targets", ["lib", "test"])
    r = subprocess.run(args, cwd=str(root), capture_output=True, text=True, shell=False)
    if r.returncode == 0:
        return
    for ln in (r.stdout or "").splitlines():
        mt = re.match(r"\s*(error|warning)\s+•\s*(.+?):(\d+):(\d+)\s+•\s*(.+)$", ln)
        if not mt:
            continue
        sev, f, line, _col, msg = mt.groups()
        add("P0" if sev == "error" else "P1", "syntax", f"{f}:{line}", msg)


CHECKS = [check_paths, check_keys, check_tmp, check_swallow, check_analyze]


def run(root: Path, cfg: dict) -> None:
    findings.clear()
    skipped.clear()
    for fn in CHECKS:
        fn(root, cfg)


def report(as_json: bool, show_all: bool) -> int:
    counts = {k: sum(1 for f in findings if f["level"] == k) for k in LEVEL_ORDER}
    if as_json:
        print(json.dumps({"findings": findings, "skipped": skipped, "counts": counts},
                         ensure_ascii=False, indent=1))
    else:
        shown = [f for f in findings if show_all or f["level"] in ("P0", "P1")]
        for f in sorted(shown, key=lambda x: (LEVEL_ORDER[x["level"]], x["area"], x["where"])):
            print("[%s] %-8s %-46s %s" % (f["level"], f["area"], f["where"], f["msg"]))
            if f["detail"]:
                print("      → " + f["detail"])
        if not show_all and counts["P2"]:
            print("（另有 %d 项 P2 卫生项，看明细加 --all）" % counts["P2"])
        for s in skipped:
            print("（未校验）" + s)
        print("\n合计：P0 %d / P1 %d / P2 %d" % (counts["P0"], counts["P1"], counts["P2"]))
    return 1 if (counts["P0"] or counts["P1"]) else 0


# ---------- 自检：先证会红 ----------
FIXTURE = {
    "contract-probe.json": json.dumps({
        "name": "fixture",
        "protocol_class": "P",
        "dart": ["lib"],
        "test": ["test"],
        "protocol": "lib/constants.dart",
        "server": "lib/server.dart",
        "exclude": [],
        "analyze": False,
    }, ensure_ascii=False),
    "lib/constants.dart": (
        "class P {\n"
        "  static const String realPath = '/api/real';\n"
        "  static const String ghostPath = '/api/ghost';\n"
        "}\n"
    ),
    "lib/server.dart": (
        "class S {\n"
        "  void handle(String path) {\n"
        "    switch (path) {\n"
        "      case P.realPath:\n"
        "        return;\n"
        "    }\n"
        "  }\n"
        "}\n"
    ),
    "lib/client.dart": (
        "import 'constants.dart';\n"
        "class C {\n"
        "  void go() {\n"
        "    Uri.parse('http://x' + P.realPath);\n"
        "    Uri.parse('http://x' + P.ghostPath);\n"
        "  }\n"
        "}\n"
    ),
    "lib/ui.dart": (
        "class U {\n"
        "  Widget build() => Row(key: const Key('real-key'), children: []);\n"
        "}\n"
    ),
    "test/ui_test.dart": (
        "void main() {\n"
        "  testWidgets('x', (t) async {\n"
        "    await t.pumpWidget(const SizedBox(key: Key('real-key')));\n"
        "    expect(find.byKey(const Key('ghost-key')), findsOneWidget);\n"
        "  });\n"
        "}\n"
    ),
    "lib/io.dart": (
        "class IO {\n"
        "  Future<void> leak() async {\n"
        "    final d = await Directory.systemTemp.createTemp('x-');\n"
        "    await File(d.path + '/a').writeAsString('x');\n"
        "  }\n"
        "  Future<void> ok() async {\n"
        "    final d = await Directory.systemTemp.createTemp('y-');\n"
        "    await d.delete(recursive: true);\n"
        "  }\n"
        "}\n"
    ),
    "lib/swallow.dart": (
        "class W {\n"
        "  Future<void> bad() async {\n"
        "    try {\n"
        "      await File('/tmp/a').writeAsString('x');\n"
        "    } catch (e) {\n"
        "    }\n"
        "  }\n"
        "  Future<void> declared() async {\n"
        "    try {\n"
        "      await File('/tmp/b').delete();\n"
        "    } catch (e) {\n"
        "      // noqa: SWALLOW 收尾用，删不掉不影响\n"
        "    }\n"
        "  }\n"
        "  Future<void> quiet() async {\n"
        "    try {\n"
        "      await File('/tmp/c').exists();\n"
        "    } catch (e) {\n"
        "    }\n"
        "  }\n"
        "}\n"
    ),
}

MUST = {("path", "P0"), ("key", "P0"), ("tmp", "P0"), ("swallow", "P1")}


def self_test() -> int:
    tmp = Path(tempfile.mkdtemp(prefix="wisp-contract-selftest-"))
    try:
        for rel, body in FIXTURE.items():
            p = tmp / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(body, encoding="utf-8")
        cfg = json.loads(FIXTURE["contract-probe.json"])
        run(tmp, cfg)
        got = {(f["area"], f["level"]) for f in findings}
        miss = MUST - got
        bad = [f for f in findings if f["area"] == "swallow" and f["level"] == "P1"
               and "declared" in f["where"]]
        ghost = [f for f in findings if f["area"] == "key" and "real-key" in f["msg"]]
        extra_tmp = [f for f in findings if f["area"] == "tmp" and re.search(r":\d+", f["where"])
                     and "created ok" in f["msg"]]
        ok = not miss and not bad and not ghost and not extra_tmp
        for area, level in sorted(MUST):
            print(("  ✔ " if (area, level) in got else "  ✘ ") + f"{area} 应报 {level}")
        if bad:
            print("  ✘ 已声明 SWALLOW 的仍被报 P1")
        if ghost:
            print("  ✘ 存在的 Key 被误报")
        if extra_tmp:
            print("  ✘ 已配对的临时件被误报")
        print("自检" + ("通过：四类缺陷都会红，声明过的与干净样本都不红" if ok else "未通过"))
        return 0 if ok else 3
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", default=None, help="默认取脚本上级目录的 contract-probe.json")
    ap.add_argument("--root", default=None)
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--analyze", action="store_true", help="顺带跑 flutter analyze")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()

    if a.self_test:
        return self_test()

    here = Path(__file__).resolve().parent
    cfg_path = Path(a.config) if a.config else here.parent / "contract-probe.json"
    if not cfg_path.exists():
        print(f"没找到配置 {cfg_path}：在仓库根写一份 contract-probe.json")
        return 2
    cfg = json.loads(read(cfg_path))
    if a.analyze:
        cfg["analyze"] = True
    root = Path(a.root) if a.root else cfg_path.resolve().parent
    run(root, cfg)
    return report(a.json, a.all)


if __name__ == "__main__":
    sys.exit(main())
