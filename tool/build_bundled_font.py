"""把 Noto Sans SC 变量字体裁成 Wisp 用的两个静态字重子集。

- 以 wght=400 / 600 实例化变量字体（界面只用到 400 与 600）。
- 字符集：GB2312 全部汉字 + ASCII + 中文标点/全角区 + 少量符号。
- 保留 OFL 许可文本，随包分发。
"""

import codecs
import os
import subprocess
import sys

ROOT = r"C:\Users\Tyler Zhang\WorkBuddy AI\2026-10-27-20-51-53\wisp"
SRC = r"C:\Windows\Fonts\NotoSansSC-VF.ttf"
OUT_DIR = os.path.join(ROOT, "assets", "fonts")
WORK = os.path.join(ROOT, "build", "fontwork")


def gb2312_chars() -> str:
    chars = set()
    for hi in range(0xB0, 0xF8):
        for lo in range(0xA1, 0xFF):
            try:
                chars.add(bytes([hi, lo]).decode("gb2312"))
            except UnicodeDecodeError:
                continue
    return "".join(sorted(chars))


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(WORK, exist_ok=True)

    text = gb2312_chars()
    text += "".join(chr(c) for c in range(0x20, 0x7F))
    text += "".join(chr(c) for c in range(0xA0, 0x100))
    text += "".join(chr(c) for c in range(0x2000, 0x2070))
    text += "".join(chr(c) for c in range(0x3000, 0x3040))
    text += "".join(chr(c) for c in range(0xFF00, 0xFFF0))
    # 界面里出现过、但不在上面区间里的符号。
    text += "•‣◦→←↑↓✓✔✕×÷±≈≠≤≥§¶†‡‰°′″€£¥©®™…—–‘’“”「」『』【】"
    text = "".join(sorted(set(text)))
    text_file = os.path.join(WORK, "charset.txt")
    with open(text_file, "w", encoding="utf-8") as handle:
        handle.write(text)
    print("charset", len(text))

    for weight, name in ((400, "Regular"), (500, "Medium"), (600, "SemiBold")):
        instance = os.path.join(WORK, f"WispSans-{name}-full.ttf")
        subprocess.run(
            [sys.executable, "-m", "fontTools.varLib.instancer", SRC,
             f"wght={weight}", "-o", instance],
            check=True,
        )
        out = os.path.join(OUT_DIR, f"WispSans-{name}.ttf")
        subprocess.run(
            [sys.executable, "-m", "fontTools.subset", instance,
             f"--text-file={text_file}",
             "--layout-features=*",
             "--name-IDs=*",
             "--drop-tables+=DSIG",
             f"--output-file={out}"],
            check=True,
        )
        print(name, round(os.path.getsize(out) / 1024 / 1024, 2), "MB")


if __name__ == "__main__":
    main()
