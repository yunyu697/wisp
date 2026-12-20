#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""静态契约体检 · 薄壳（Wisp 侧唯一入口）。

判据只有一份，住在 UFA 技能里：`ui-feature-audit/scripts/contract-probe-dart.py`
（第十八把的 Dart / Flutter 后端）。本仓库只留两样东西——口径文件 `contract-probe.json`
和这个转发参数的薄壳。**不要把判据抄进项目**：抄一份就是两份会各自演进的判据，
从此红绿不可比。

真身从哪找（按顺序）：
  1. 环境变量 `UFA_CONTRACT_PROBE` 指向脚本本体；
  2. `contract-probe.json` 里的 `probe` 字段（绝对路径或相对仓库根）；
  3. 本机常见技能目录（Doubao 用户目录下的 .user_skills、Doubao/skills）。

找不到就报错退出（退出码 2），绝不回落到过期副本、也不打印「全绿」。

用法与直接跑真身一致：
    python tools/audit.py                # 查本项目，P0/P1 命中退出码 1
    python tools/audit.py --all          # 连 P2 卫生项
    python tools/audit.py --json         # 机读
    python tools/audit.py --analyze      # 顺带跑 flutter analyze
    python tools/audit.py --self-test    # 先证会红（跑的是技能里那份的真身自检）
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / "contract-probe.json"
PROBE_NAME = "contract-probe-dart.py"


def candidates() -> list[Path]:
    out: list[Path] = []
    env = os.environ.get("UFA_CONTRACT_PROBE")
    if env:
        out.append(Path(env))
    if CONFIG.exists():
        try:
            cfg = json.loads(CONFIG.read_text(encoding="utf-8-sig"))
        except json.JSONDecodeError as exc:
            print(f"口径文件解析失败：{CONFIG}（{exc}）")
            sys.exit(2)
        if cfg.get("probe"):
            p = Path(cfg["probe"])
            out.append(p if p.is_absolute() else ROOT / p)
    local = os.environ.get("LOCALAPPDATA") or str(Path.home() / "AppData" / "Local")
    out += [
        Path(local) / "Doubao/User Data/Default/.doubao/agent_mode/workspace/.user_skills"
        / "ui-feature-audit/scripts" / PROBE_NAME,
        Path.home() / "Doubao/skills/ui-feature-audit/scripts" / PROBE_NAME,
        Path.home() / ".doubao/agent_mode/workspace/.user_skills/ui-feature-audit/scripts" / PROBE_NAME,
        Path.home() / ".doubao/agent_mode/workspace/.skills/ui-feature-audit/scripts" / PROBE_NAME,
    ]
    return out


def locate() -> Path:
    tried: list[str] = []
    for p in candidates():
        tried.append(str(p))
        if p.is_file():
            return p
    print("找不到判据真身（UFA 第十八把的 Dart 后端）。试过：")
    for t in tried:
        print("  - " + t)
    print("装好 ui-feature-audit 技能，或设 UFA_CONTRACT_PROBE 指向 contract-probe-dart.py。")
    sys.exit(2)


def main() -> int:
    probe = locate()
    if not CONFIG.exists():
        print(f"没找到口径文件 {CONFIG}")
        return 2
    args = [sys.executable, str(probe), "--config", str(CONFIG), "--root", str(ROOT)]
    args += sys.argv[1:]
    if "--self-test" in sys.argv:
        # 自检造的是临时样本，不读本项目口径，交给真身自己跑。
        args = [sys.executable, str(probe), "--self-test"]
    print(f"判据真身：{probe}")
    return subprocess.call(args)


if __name__ == "__main__":
    sys.exit(main())
