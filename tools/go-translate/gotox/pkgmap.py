"""包集合：pkg.go.dev/std 的 368 个包 + import 闭包，拓扑排序。"""

from __future__ import annotations

import json
import pathlib
import re

# pkg.go.dev/std 抓下来的包清单，保存为 JSON，避免每次联网。
STD_LIST = pathlib.Path(__file__).with_name("std_packages.json")

# 只扫这些顶层目录之外的（cmd/ 是 Go 工具链，不属于标准库 API）
_SKIP_ROOTS = {"cmd", "vendor"}


def load_std_packages() -> list[str]:
    if STD_LIST.exists():
        return json.loads(STD_LIST.read_text(encoding="utf-8"))
    raise SystemExit(
        f"missing {STD_LIST}; run `python tools/go-translate/fetch_std_list.py` first"
    )


_IMPORT_BLOCK = re.compile(r"^import\s*\((.*?)^\)", re.M | re.S)
_IMPORT_ONE = re.compile(r'^import\s+(?:\w+\s+)?"([^"]+)"', re.M)
_QUOTED = re.compile(r'"([^"]+)"')
_BLOCK_COMMENT = re.compile(r"/\*.*?\*/", re.S)
_LINE_COMMENT = re.compile(r"//[^\n]*")


def package_dir(go_src: pathlib.Path, pkg: str) -> pathlib.Path | None:
    d = go_src / pkg
    if d.is_dir():
        return d
    # 外部依赖（golang.org/x/...）在 src/vendor/ 下，Go 的 import 写的是
    # 逻辑路径，源码实际在 vendor 里。
    v = go_src / "vendor" / pkg
    return v if v.is_dir() else None


def package_imports(pkg_dir: pathlib.Path, with_tests: bool = False) -> set[str]:
    """一个包的全部 import（已去掉外部模块与 "C"）。

    with_tests=True 时连 `*_test.go` 一起算：测试代码里的 import 也必须
    能找到源码（否则生成出来的测试引用会悬空）。
    """
    out: set[str] = set()
    for f in pkg_dir.glob("*.go"):
        if not with_tests and f.name.endswith("_test.go"):
            continue
        if f.name.endswith("_test_test.go"):
            continue
        try:
            s = f.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        # `//go:build ignore` 的是生成器程序（go run xxx.go），不属于包
        if re.search(r"^//go:build\s+ignore\s*$", s[:2000], re.M):
            continue
        s = _BLOCK_COMMENT.sub("", s)
        s = _LINE_COMMENT.sub("", s)
        imports: set[str] = set()
        for block in _IMPORT_BLOCK.findall(s):
            imports |= set(_QUOTED.findall(block))
        imports |= set(_IMPORT_ONE.findall(s))
        for imp in imports:
            if imp == "C":
                continue
            if imp.split("/")[0] in _SKIP_ROOTS:
                continue
            out.add(imp)
    return out


def closure(go_src: pathlib.Path, roots: list[str],
            include_test_imports: bool = False) -> tuple[list[str], dict[str, set[str]]]:
    """从 roots 出发求 import 闭包，返回（拓扑序，依赖图）。"""
    graph: dict[str, set[str]] = {}
    missing: set[str] = set()
    stack = [p for p in roots if package_dir(go_src, p)]
    while stack:
        pkg = stack.pop()
        if pkg in graph:
            continue
        d = package_dir(go_src, pkg)
        if d is None:
            missing.add(pkg)
            continue
        # 可选的测试 import 纳入闭包（测试代码里的依赖也要有源码）
        deps = package_imports(d, with_tests=include_test_imports)
        graph[pkg] = {d0 for d0 in deps if package_dir(go_src, d0)}
        missing |= {d0 for d0 in deps if package_dir(go_src, d0) is None}
        stack.extend(d0 for d0 in graph[pkg] if d0 not in graph)

    # Kahn 拓扑排序（被依赖者在前）。排序在副本上做，返回值里的图保持完整。
    remaining = {p: set(deps) for p, deps in graph.items()}
    indeg = {p: len(deps) for p, deps in remaining.items()}
    ready = sorted(p for p, n in indeg.items() if n == 0)
    order: list[str] = []
    while ready:
        p = ready.pop(0)
        order.append(p)
        for q, deps in remaining.items():
            if p in deps:
                deps.remove(p)
                indeg[q] -= 1
                if indeg[q] == 0:
                    ready.append(q)
        ready.sort()
    if len(order) != len(graph):
        # 有环：按字母序追加剩余
        order.extend(sorted(set(graph) - set(order)))
    return order, graph
