"""冒烟检查：`别名::` 引用的模块必须在文件的 import 里。

模块别名规则与生成器一致（`gotox.naming.module_alias`）：末段重名时用
全路径拼下划线。`thread`、`memory` 等语言内建能力不算模块。

用法：
    python tools/go-translate/check_imports.py
"""

from __future__ import annotations

import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from gotox.naming import module_alias  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2] / "library" / "stdlib"
REF = re.compile(r"(?<![\w.:])([a-z_][a-z0-9_]*)::")
IMPORT = re.compile(r"(?:^\s*import\s+|^\s+)(std(?:\.[\w.]+)?)\s*,?\s*$", re.M)
BUILTIN = {"thread",
           # 内建类型上的 `::zero()` / `::new()` 构造（SPEC §2.6）
           "any", "boolean", "integer", "float", "string", "character"}


def strip_literals(text: str) -> str:
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == "/" and i + 1 < n and text[i + 1] == "/":
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i))
            i = j
            continue
        if ch in "\"'":
            quote = ch
            j = i + 1
            while j < n:
                if text[j] == "\\":
                    j += 2
                    continue
                if text[j] == quote:
                    j += 1
                    break
                j += 1
            out.append("".join("\n" if c == "\n" else " " for c in text[i:j]))
            i = j
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    # 生成树里的模块名 → 对应的 Go 包路径（别名规则按 Go 路径计算）
    all_paths = sorted(
        "std." + p.relative_to(ROOT).with_suffix("").as_posix().replace("/", ".")
        for p in ROOT.rglob("*.x")
        if not p.name.endswith("_test.x")
    )
    go_paths = sorted(m[len("std."):].replace(".", "/") for m in all_paths)
    bad = 0
    for f in sorted(ROOT.rglob("*.x")):
        raw = f.read_text(encoding="utf-8", errors="replace")
        body = strip_literals(raw)
        imported = {module_alias(m[len("std."):].replace(".", "/"), go_paths)
                    for m in IMPORT.findall(body)}
        aliases = set(imported)
        # 撞名模块会拼成 `a_b`，前缀 `a` 也可能作为限定符出现（如 math_rand）
        for m in IMPORT.findall(body):
            alias = module_alias(m[len("std."):].replace(".", "/"), go_paths)
            if "_" in alias:
                aliases.add(alias.split("_")[0])
        own = re.search(r"^module\s+([\w.]+)", body, re.M)
        if own:
            aliases.add(own.group(1).rsplit(".", 1)[-1])
        used = {m.group(1) for m in REF.finditer(body)} - BUILTIN
        missing = sorted(used - aliases)
        if missing:
            bad += 1
            print(f"{f.relative_to(ROOT)}: missing import for {missing[:6]}")
    print(f"{bad} files with unresolved module references")
    return 0 if bad == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
