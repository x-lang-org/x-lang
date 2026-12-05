#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""禁止定向优化检查。

扫描 compiler/、library/、tools/ 下的源码，禁止出现 Benchmark Game 用例的
名称或特征常量。所有优化必须是通用变换——如果编译器/运行时/工具链需要
“知道”某个 benchmark 的存在才能变快，那就是定向优化，本检查会失败。

允许的位置：tests/（含 benchmarks_game 与本文）、test_output/cross_bench/、
docs/、根目录文档。扫描只针对源码扩展名，避免误伤说明性 Markdown。

用法：
    python tests/check_no_benchmark_specific.py
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCAN_DIRS = ["compiler", "library", "tools"]
SOURCE_SUFFIXES = {
    ".rs", ".x", ".c", ".h", ".zig", ".py",
    ".java", ".cs", ".ts", ".js", ".go", ".swift", ".erl",
}

# 每个模式是 (说明, 正则)。大小写不敏感，整词匹配，避免 "function body"
# 之类的误报。名称的 -/_ 变体一并覆盖。
NAME_PATTERNS = [
    ("fasta", r"\bfasta\b"),
    ("pidigits", r"\bpidigits\b"),
    ("binary-trees", r"\bbinary[-_ ]?trees\b"),
    ("k-nucleotide", r"\bk[-_ ]?nucleotide\b"),
    ("spectral-norm", r"\bspectral[-_ ]?norm\b"),
    ("regex-redux", r"\bregex[-_ ]?redux\b"),
    ("reverse-complement", r"\breverse[-_ ]?complement\b"),
    ("mandelbrot", r"\bmandelbrot\b"),
    ("n-body", r"\bn[-_ ]?body\b"),
    ("fannkuch", r"\bfannkuch\b"),
]

# benchmark 特征常量：出现即说明代码对该用例有先验知识。
CONSTANT_PATTERNS = [
    ("Pfannkuchen", r"pfannkuchen"),
    ("139968", r"(?<!\d)139968(?!\d)"),
    ("GGCCGGGCGC", r"GGCCGGGCGC"),
    ("agggtaaa", r"agggtaaa"),
    ("tttaccct", r"tttaccct"),
    ("3877", r"(?<!\d)3877(?!\d)"),
    ("29573", r"(?<!\d)29573(?!\d)"),
    ("n-body constant 4.8414314424647", r"4\.8414314424647"),
    ("n-body constant 1.16032004402742", r"1\.16032004402742"),
    ("regex-redux output", r"GGTATTTTAATTTATAGT"),
]

ALL_PATTERNS = [
    (f"benchmark name `{desc}`", re.compile(pat, re.IGNORECASE))
    for desc, pat in NAME_PATTERNS
] + [
    (f"benchmark constant `{desc}`", re.compile(pat, re.IGNORECASE))
    for desc, pat in CONSTANT_PATTERNS
]


def main() -> int:
    violations = []
    scanned = 0
    for dirname in SCAN_DIRS:
        base = ROOT / dirname
        if not base.is_dir():
            continue
        for path in base.rglob("*"):
            if not path.is_file() or path.suffix not in SOURCE_SUFFIXES:
                continue
            # 跳过构建产物目录（例如 tools/x-cli/target）。
            if "target" in path.parts or "node_modules" in path.parts:
                continue
            try:
                text = path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            scanned += 1
            for lineno, line in enumerate(text.splitlines(), 1):
                for label, rx in ALL_PATTERNS:
                    if rx.search(line):
                        rel = path.relative_to(ROOT).as_posix()
                        violations.append((rel, lineno, label, line.strip()))

    if violations:
        print(f"FAIL: found {len(violations)} benchmark-specific reference(s) "
              f"in compiler/library/tools source:")
        for rel, lineno, label, line in violations:
            print(f"  {rel}:{lineno}: {label}\n    {line}")
        return 1

    print(f"OK: scanned {scanned} source files; no benchmark-specific "
          f"references in compiler/, library/, tools/")
    return 0


if __name__ == "__main__":
    sys.exit(main())
