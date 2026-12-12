"""把完整的中文字型裁成只含遊戲實際用到的字，讓網頁版下載量從 5 MB 降到約 100 KB。

用法：python make_font.py <來源字型> <輸出字型>

會掃描 scripts/、scenes/ 與 project.godot 裡出現過的所有非 ASCII 字元，
所以之後在腳本裡新增中文介面文字，下次部署時字型會自動包含。
"""
import pathlib
import sys
import tempfile

from fontTools import subset

src, dst = sys.argv[1], sys.argv[2]

chars = {chr(c) for c in range(0x20, 0x7F)}
for pattern in ("scripts/**/*.gd", "scenes/**/*.tscn", "project.godot"):
    for path in pathlib.Path(".").glob(pattern):
        text = path.read_text(encoding="utf-8")
        chars.update(c for c in text if ord(c) > 0x7F)
chars -= {"﻿", "\n", "\r", "\t"}

pathlib.Path(dst).parent.mkdir(parents=True, exist_ok=True)
with tempfile.NamedTemporaryFile("w", suffix=".txt", encoding="utf-8", delete=False) as f:
    f.write("".join(sorted(chars)))
    text_file = f.name

subset.main([
    src,
    f"--text-file={text_file}",
    f"--output-file={dst}",
    "--layout-features=*",
    "--no-hinting",
    "--desubroutinize",
])
print(f"font subset: {len(chars)} characters -> {dst} "
      f"({pathlib.Path(dst).stat().st_size / 1024:.0f} KB)")
