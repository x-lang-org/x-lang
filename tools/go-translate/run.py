#!/usr/bin/env python3
"""Go 标准库 → X 翻译器入口。

用法：
    python tools/go-translate/run.py --all
    python tools/go-translate/run.py --pkg encoding/hex
    python tools/go-translate/run.py --all --limit 20
"""

from __future__ import annotations

import argparse
import collections
import hashlib
import json
import os
import pathlib
import re
import shutil
import sys
import time

import tree_sitter
import tree_sitter_go

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from gotox import buildtags, generated, pkgmap                   # noqa: E402
from gotox.lower import (GoToX, Symbols, collect_symbols,        # noqa: E402
                         file_condition, indent_block)
from gotox.naming import Namer, module_alias                        # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
GO_SRC = ROOT / "third_party" / "reference" / "go-src" / "go" / "src"
OUT_DIR = ROOT / "library" / "stdlib"
VERSION = "go1.27.5"

# 生成器会递归下降很大的字面量（Unicode 表），默认递归深度不够
sys.setrecursionlimit(20000)

PARSER = tree_sitter.Parser(tree_sitter.Language(tree_sitter_go.language()))


def parse(src: bytes):
    return PARSER.parse(src)


def go_package_name(src: pathlib.Path | None) -> str | None:
    """一个 Go 包目录里生产文件的 `package` 名（跳过 `//go:build ignore`）。"""
    if src is None or not src.is_dir():
        return None
    for f in sorted(src.glob("*.go")):
        if f.name.endswith("_test.go"):
            continue
        head = f.read_text(encoding="utf-8", errors="replace")[:2000]
        if re.search(r"^//go:build\s+ignore\s*$", head, re.M):
            continue
        name = test_package(f)
        if name:
            return name
    return None


def parse_imports(path: pathlib.Path) -> dict[str, str]:
    """文件里的 import 别名 → 路径。

    没有显式别名的 import，绑定名是**包的 package 名**，不是路径末段
    （`encoding/json/v2` 的包名是 `json`）。
    """
    out: dict[str, str] = {}
    for alias, path_s in _import_pairs(path):
        if alias in (".", "_"):
            continue
        if alias:
            out[alias] = path_s
            continue
        name = go_package_name(pkgmap.package_dir(GO_SRC, path_s)) or \
            path_s.rsplit("/", 1)[-1]
        out[name] = path_s
        # 包名与路径末段不同（`encoding/json/v2` 的包名是 json）时，
        # 代码里仍可能按路径末段拼名字，两个都认。
        tail = path_s.rsplit("/", 1)[-1]
        out.setdefault(tail, path_s)
    return out


def parse_dot_imports(path: pathlib.Path) -> set[str]:
    """Go 的 `. "pkg"` 点导入（测试里的 strings_test 常见）。"""
    return {p for a, p in _import_pairs(path) if a == "."}


def _import_pairs(path: pathlib.Path) -> list[tuple[str | None, str]]:
    """(别名, 路径) 列表；别名可能是 None / "." / "_" / 标识符。"""
    pairs: list[tuple[str | None, str]] = []
    text = path.read_text(encoding="utf-8", errors="replace")
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    text = re.sub(r"//[^\n]*", "", text)

    for single in re.finditer(r'^import\s+(?:(\w+|\.|_)\s+)?"([^"]+)"', text, re.M):
        pairs.append(single.groups())

    m = re.search(r"^import\s*\((.*?)^\)", text, re.M | re.S)
    if m:
        for line in m.group(1).splitlines():
            mm = re.match(r'\s*(?:(\w+|\.|_)\s+)?"([^"]+)"', line)
            if mm:
                pairs.append(mm.groups())
    return pairs


def go_files(pkg_dir: pathlib.Path) -> list[pathlib.Path]:
    out = []
    for f in sorted(pkg_dir.glob("*.go")):
        if f.name.endswith("_test.go"):
            continue
        head = f.read_text(encoding="utf-8", errors="replace")[:2000]
        if re.search(r"^//go:build\s+ignore\s*$", head, re.M):
            continue
        out.append(f)
    return out


def asm_files(pkg_dir: pathlib.Path) -> list[pathlib.Path]:
    return sorted(pkg_dir.glob("*.s"))


def test_files(pkg_dir: pathlib.Path) -> list[pathlib.Path]:
    out = []
    for f in sorted(pkg_dir.glob("*_test.go")):
        if f.name.endswith("_test_test.go"):
            continue
        head = f.read_text(encoding="utf-8", errors="replace")[:2000]
        if re.search(r"^//go:build\s+ignore\s*$", head, re.M):
            continue
        out.append(f)
    return out


def test_package(path: pathlib.Path) -> str | None:
    m = re.search(r"^package\s+(\w+)",
                  path.read_text(encoding="utf-8", errors="replace"), re.M)
    return m.group(1) if m else None


def translate_file(path: pathlib.Path, pkg: str, namer: Namer,
                   symbols: Symbols, all_paths: list[str]) -> tuple[list[str], set[str]]:
    src = path.read_bytes()
    tree = parse(src)
    imports = {a: p for a, p in parse_imports(path).items() if p in all_paths}
    dots = {p for p in parse_dot_imports(path) if p in all_paths}
    g2x = GoToX(pkg, src, path.name, namer, imports, symbols, all_paths, dots)
    frags = g2x.declarations(tree.root_node)
    return frags, g2x.used_imports


def module_name(pkg: str) -> str:
    return "std." + pkg.replace("/", ".")


def module_ref(pkg: str) -> str:
    """按模块名写引用：`std.math.rand.v2`。

    不用 `module_alias`：那个别名只用于生成上下文的命名，写进源码的
    引用用完整模块名才没有歧义（`math/rand` 与 `math/rand/v2` 末段不同）。
    """
    return module_name(pkg)


def translate_package(pkg: str, all_paths: list[str], symbols: Symbols) -> dict:
    pkg_dir = pkgmap.package_dir(GO_SRC, pkg)
    if pkg_dir is None:
        # `std` 是 pkg.go.dev 的虚拟根目录，没有对应源码
        return {"pkg": pkg, "status": "virtual"}

    namer = Namer(pkg, all_paths)
    namer.preseed(symbols, pkg)
    # 构建期生成的常量源码里没有声明，先占住名字，引用点和声明点才会一致
    for gen_name in sorted(n for (p, n) in generated.GENERATED if p == pkg):
        namer.const_name(gen_name)

    fragments: list[str] = []
    imports: set[str] = set()
    platforms: set[str] = set()
    asm = asm_files(pkg_dir)

    for f in go_files(pkg_dir):
        try:
            frags, used = translate_file(f, pkg, namer, symbols, all_paths)
        except Exception as e:      # 单文件失败不中断整包
            return {"pkg": pkg, "status": "error", "error": f"{f.name}: {e}"}
        fragments.extend(frags)
        imports |= used
        cond = file_condition(f.read_bytes(), f.name)
        if cond:
            platforms.add(cond)

    if asm:
        fragments.append(_assembly_block(pkg_dir, asm))

    # —— 测试 ——
    #
    # Go 的包内测试（package foo）直接引用未导出符号，只有和被测包放在同一个
    # 模块里才成立，所以追加到包文件末尾。外部测试（package foo_test）是独立
    # 包，生成 `<pkg>_test.x`。
    # 包名必须严格等于生产包的包名；`hex_test` 是外部测试包，不是 hex 的包内测试。
    # Go 的包名不一定是目录名（crypto/internal/fips140deps 里是 fipsdeps），
    # 所以先取生产文件的 package 名。
    prod_pkgs = {test_package(f) for f in go_files(pkg_dir)} - {None}
    prod_pkg = next(iter(prod_pkgs)) if len(prod_pkgs) == 1 else pkg.rsplit("/", 1)[-1]
    internal_tests = [f for f in test_files(pkg_dir) if test_package(f) == prod_pkg]
    external_tests = [f for f in test_files(pkg_dir) if f not in internal_tests]

    internal_test_kinds: dict[str, str] = {}
    for f in internal_tests:
        internal_test_kinds.update(_top_level_kinds(parse(f.read_bytes())))
    # 外部测试显式引用的包内测试符号才需要在包模块里导出
    internal_exports = _referenced_package_names(external_tests, pkg) \
        & set(internal_test_kinds)

    if internal_tests:
        block, used = translate_tests(pkg, pkg, namer, symbols, all_paths,
                                      internal_tests, mode="internal",
                                      export_names=internal_exports)
        if block:
            fragments.append(block)
        imports |= used

    body = "\n\n".join(f for f in fragments if f.strip())

    # 构建时生成的常量（cmd/dist 的 zbootstrap.go 等）源码里没有，补上
    generated_decls = generated.declarations(
        pkg, _declared_names(pkg, symbols), namer.const_name)
    if generated_decls:
        body = body + "\n\n" + generated_decls
    out_path = OUT_DIR / f"{pkg}.x"
    out_path.parent.mkdir(parents=True, exist_ok=True)

    text = _render(pkg, body, imports, all_paths, platforms, asm)
    _write(out_path, text)

    if asm:
        _copy_assembly(pkg, pkg_dir, asm)

    result = {
        "pkg": pkg, "status": "ok", "bytes": len(body),
        "decls": _decl_count(body), "platforms": len(platforms),
        "asm": len(asm), "imports": len(imports),
        "tests": len(internal_tests) + len(external_tests),
        "internal_tests": len(internal_tests),
        "external_tests": len(external_tests),
        "platform_conditions": sorted(platforms),
        "asm_files": sorted(f.name for f in asm),
    }

    if external_tests:
        # 外部测试包可以引用被测包包内测试导出的符号（export_test.go），
        # 这些名字不在生产符号表里，单独收集给外部测试的解析器。
        ext_namer = Namer(pkg, all_paths)
        ext_namer.preseed(symbols, pkg)
        block, ext_imports = translate_tests(
            pkg, pkg, ext_namer, symbols, all_paths, external_tests, mode="external",
            pkg_test_kinds=internal_test_kinds)
        ext_body = block or ""
        ext_path = OUT_DIR / f"{pkg}_test.x"
        ext_path.parent.mkdir(parents=True, exist_ok=True)
        mod = module_name(pkg) + "_test"
        ext_text = _render(pkg, ext_body, ext_imports | {pkg}, all_paths, set(), [],
                           module=mod, test_module=True, keep=pkg)
        _write(ext_path, ext_text)

    _copy_testdata(pkg, pkg_dir)
    _copy_embed(pkg, pkg_dir)

    return result


def _write(path: pathlib.Path, text: str, attempts: int = 8) -> None:
    """Windows 上杀毒软件偶尔短暂占用刚写过的文件，重试几次。

    直接 write_text 会截断再写；被占用时改用「先写临时文件再替换」。
    """
    for i in range(attempts):
        try:
            tmp = path.with_name(path.name + ".tmp")
            tmp.write_text(text, encoding="utf-8", newline="\n")
            os.replace(tmp, path)
            return
        except OSError:
            if i == attempts - 1:
                raise
            time.sleep(0.3 * (i + 1))


def _declared_names(pkg: str, symbols: Symbols) -> set[str]:
    return {n for (p, n) in symbols.kinds if p == pkg}


def _decl_count(body: str) -> int:
    return len(re.findall(
        r"^(?:export )?(?:function|type|class|const|let|external|trait) ",
        body, re.M))


def _render(pkg: str, body: str, imports: set[str], all_paths: list[str],
            platforms: set[str], asm: list[pathlib.Path],
            module: str | None = None, test_module: bool = False,
            keep: str | None = None) -> str:
    imp = sorted({p for p in imports if (p != pkg or p == keep) and p in all_paths})
    if not imp:
        imp_lines = ""
    elif len(imp) == 1:
        imp_lines = f"import {module_name(imp[0])}"
    else:
        inner = "".join(f"    {module_name(p)},\n" for p in imp)
        imp_lines = f"import (\n{inner})"

    decls = _decl_count(body)
    header = (
        f"// GENERATED by tools/go-translate from golang/go {VERSION} src/{pkg}/.\n"
        f"// DO NOT EDIT. Regenerate: python tools/go-translate/run.py --pkg {pkg}\n"
        f"// {decls} declarations, {len(platforms)} platform variants, "
        f"{len(asm)} assembly files\n"
    )
    return (
        header
        + f"\nmodule {module or module_name(pkg)}\n\n"
        + (imp_lines + "\n\n" if imp_lines else "")
        + body + ("\n" if body else "")
    )


def _specs(node, kind: str):
    """分组声明 `var ( ... )` 的条目；外层可能套一层 `*_spec_list`。"""
    for c in node.named_children:
        if c.type == kind:
            yield c
        elif c.type == kind + "_list":
            for g in c.named_children:
                if g.type == kind:
                    yield g


def _top_level_kinds(tree) -> dict[str, str]:
    """测试文件里的包级声明：(Go 名 → 种类)。"""
    out: dict[str, str] = {}
    for n in tree.root_node.named_children:
        t = n.type
        if t == "function_declaration":
            nm = n.child_by_field_name("name")
            if nm is not None:
                out[nm.text.decode("utf-8", "replace")] = "func"
        elif t == "type_declaration":
            for spec in n.named_children:
                if spec.type in ("type_spec", "type_alias"):
                    nm = spec.child_by_field_name("name") or (
                        spec.named_children[0] if spec.named_children else None)
                    if nm is not None:
                        out[nm.text.decode("utf-8", "replace")] = "type"
        elif t == "const_declaration":
            for spec in _specs(n, "const_spec"):
                for c in spec.named_children:
                    if c.type == "identifier":
                        out[c.text.decode("utf-8", "replace")] = "const"
        elif t == "var_declaration":
            for spec in _specs(n, "var_spec"):
                for c in spec.named_children:
                    if c.type == "identifier":
                        out[c.text.decode("utf-8", "replace")] = "var"
    return out


def _referenced_package_names(files: list[pathlib.Path], pkg: str) -> set[str]:
    """外部测试里通过 `被测包.Name` 引用到的名字。

    只有这些包内测试声明需要 `export` —— export_test.go 的目的就是把包内
    的测试钩子暴露给外部测试包，其余测试助手不应进入模块 API。
    """
    names: set[str] = set()
    for f in files:
        tree = parse(f.read_bytes())
        aliases = {a for a, p in parse_imports(f).items() if p == pkg}
        if not aliases:
            continue
        stack = [tree.root_node]
        while stack:
            n = stack.pop()
            if n.type == "selector_expression":
                op = n.child_by_field_name("operand")
                fd = n.child_by_field_name("field")
                if op is not None and fd is not None and op.type == "identifier" \
                        and op.text.decode("utf-8", "replace") in aliases:
                    names.add(fd.text.decode("utf-8", "replace"))
            elif n.type == "qualified_type":
                # 类型位置上的 `testing.HighPrecisionTime` 不是 selector_expression
                pk = n.child_by_field_name("package")
                nm = n.child_by_field_name("name")
                if pk is not None and nm is not None \
                        and pk.text.decode("utf-8", "replace") in aliases:
                    names.add(nm.text.decode("utf-8", "replace"))
            stack.extend(n.children)
    return names


def translate_tests(pkg: str, source_pkg: str, namer: Namer, symbols: Symbols,
                    all_paths: list[str], files: list[pathlib.Path],
                    mode: str, pkg_test_kinds: dict[str, str] | None = None,
                    export_names: set[str] | None = None,
                    ) -> tuple[str, set[str]]:
    """把一组测试文件翻译成一段 X 代码。

    mode="internal"：包内测试，和被测包同模块，包级裸名直接可用；
    mode="external"：外部测试，独立模块，被测包符号必须写成 `被测包::名字`。

    pkg_test_kinds：被测包包内测试（export_test.go 等）声明的顶层名字。
    外部测试可以引用它们，名字拼法必须和包模块里一致。
    """
    pkg_test_kinds = pkg_test_kinds or {}
    export_names = export_names or set()
    trees = []
    own: dict[str, str] = {}
    for f in files:
        src = f.read_bytes()
        tree = parse(src)
        trees.append((f, src, tree))
        own.update(_top_level_kinds(tree))
    # 被测包的仅测试符号先占位，外部测试引用时才能拿到同一拼法；本模块
    # 自己的声明后占位，撞名时加后缀（两个模块本来也互不冲突）。
    for name, kind in sorted(pkg_test_kinds.items()):
        namer.name_of(kind, name)
    # 测试文件里的包级名字先占位，避免与生产符号的拼法撞车
    for name, kind in sorted(own.items()):
        namer.name_of(kind, name)

    # 测试模块还有自己的 import（`math/rand/v2` 等）。同包生产文件不一定导入
    # 它们，符号表里却需要按包名解析 `rand.Uint64`。
    test_imports: dict[str, str] = {}
    for f, _, _ in trees:
        for alias, path in parse_imports(f).items():
            if path in all_paths:
                test_imports[alias] = path

    frags: list[str] = []
    imports: set[str] = set()
    for f, src, tree in trees:
        imports_map = {a: p for a, p in parse_imports(f).items() if p in all_paths}
        dots = {p for p in parse_dot_imports(f) if p in all_paths}
        merged = dict(test_imports)
        merged.update(imports_map)
        g2x = GoToX(source_pkg, src, f.name, namer, merged, symbols,
                    all_paths, dots)
        g2x.test_mode = mode
        g2x.own_kinds = dict(own)
        g2x.own_names = set(own)
        g2x.pkg_test_kinds = dict(pkg_test_kinds)
        g2x.test_export_names = set(export_names)
        parts: list[str] = []
        for node in tree.root_node.named_children:
            if node.type in ("package_clause", "import_declaration", "comment"):
                continue
            frag = g2x._decl(node)
            if frag and frag.strip():
                parts.append(frag)
        if parts:
            cond = file_condition(src, f.name)
            body = "\n\n".join(parts)
            if cond:
                body = f"when {cond} {{\n{indent_block(body)}\n}}"
            frags.append(body)
        imports |= g2x.used_imports
    if not frags:
        return "", imports
    marker = "// —— tests ——"
    return marker + "\n\n" + "\n\n".join(frags), imports


def _copy_embed(pkg: str, pkg_dir: pathlib.Path) -> None:
    """`//go:embed` 引用的文件/目录原样复制到生成树，供编译器打包时读取。"""
    for f in go_files(pkg_dir):
        try:
            head = f.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        for m in re.finditer(r"^//go:embed\s+(.+)$", head, re.M):
            for pattern in _embed_files_of(m.group(1)):
                src = pkg_dir / pattern.split("/")[0]
                if not src.exists():
                    continue
                dest = OUT_DIR / pkg / src.name
                if dest.exists():
                    continue
                if src.is_dir():
                    shutil.copytree(src, dest)
                else:
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(src, dest)


def _embed_files_of(spec: str) -> list[str]:
    """一条 `//go:embed` 指令里出现的路径（去掉 glob 后缀，取顶层名字）。"""
    out: list[str] = []
    for token in re.findall(r'"(?:[^"\\]|\\.)*"|\S+', spec):
        if token.startswith('"'):
            token = token[1:-1]
        if token:
            out.append(token)
    return out


def _copy_testdata(pkg: str, pkg_dir: pathlib.Path) -> None:
    src = pkg_dir / "testdata"
    if not src.is_dir():
        return
    dest = OUT_DIR / pkg / "testdata"
    if dest.exists():
        shutil.rmtree(dest)
    shutil.copytree(src, dest)


def _copy_assembly(pkg: str, pkg_dir: pathlib.Path, files: list[pathlib.Path]) -> None:
    dest = OUT_DIR / pkg / "assembly"
    dest.mkdir(parents=True, exist_ok=True)
    for f in files:
        shutil.copy2(f, dest / f.name)


def _assembly_block(pkg_dir: pathlib.Path, files: list[pathlib.Path]) -> str:
    """汇编声明：按架构分组，原文件复制到 assembly/。"""
    lines: list[str] = []
    for f in files:
        cond = file_condition(f.read_bytes(), f.name) or "true"
        text = f.read_text(encoding="utf-8", errors="replace")
        syms = sorted(set(re.findall(r"^TEXT\s+·?([\w.]+)\(SB\)", text, re.M)))
        header = f"// {f.name}"
        lines.append(header)
        lines.append(f"when {cond} {{")
        for s in syms:
            lines.append(f'    external assembly "{pkg_dir.name}/assembly/{f.name}" as {s}')
        if not syms:
            lines.append(f'    external assembly "{pkg_dir.name}/assembly/{f.name}"')
        lines.append("}")
        lines.append("")
    return "\n".join(lines).rstrip()


def _sha256(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def _source_files(pkg_dir: pathlib.Path) -> list[pathlib.Path]:
    out: list[pathlib.Path] = []
    out.extend(go_files(pkg_dir))
    out.extend(test_files(pkg_dir))
    out.extend(asm_files(pkg_dir))
    return out


def _write_reports(results: list[dict], all_paths: list[str]) -> None:
    """COVERAGE.md / PLATFORMS.md / PROVENANCE.toml。"""
    ok = [r for r in results if r["status"] == "ok"]
    virtual = [r for r in results if r["status"] == "virtual"]

    std_count = len([p for p in pkgmap.load_std_packages() if p != "std"])
    vendored = [r for r in ok if r["pkg"].startswith("golang.org/x/")]
    local = [r for r in ok if not r["pkg"].startswith("golang.org/x/")]
    lines = [
        "# 标准库翻译统计",
        "",
        f"源：golang/go {VERSION} `src/`，由 `tools/go-translate/run.py` 生成。",
        "`golang.org/x/...` 是从 `src/vendor/` 翻译的标准库依赖（crypto、net、text、sys）。",
        "",
        "| 指标 | 数值 |",
        "|------|------|",
        f"| pkg.go.dev/std 公开包 | {std_count} |",
        f"| 标准库自身源码包 | {len(local)} |",
        f"| 随标准库 vendor 的外部依赖包 | {len(vendored)} |",
        f"| 翻译包总计 | {len(ok)} |",
        f"| 声明总数 | {sum(r['decls'] for r in ok)} |",
        f"| 测试用例（@test） | {sum(r['tests'] for r in ok)} |",
        f"| 平台变体块 | {sum(r['platforms'] for r in ok)} |",
        f"| 汇编文件 | {sum(r['asm'] for r in ok)} |",
        "",
        "## 按包",
        "",
        "| 包 | 声明 | 内部测试 | 外部测试 | 平台变体 | 汇编 |",
        "|----|------|----------|----------|----------|------|",
    ]
    for r in sorted(local, key=lambda x: x["pkg"]):
        lines.append(f"| `{r['pkg']}` | {r['decls']} | {r['internal_tests']} | "
                     f"{r['external_tests']} | {r['platforms']} | {r['asm']} |")
    if vendored:
        lines += ["", "## vendor 依赖", "",
                  "| 包 | 声明 | 内部测试 | 外部测试 | 平台变体 | 汇编 |",
                  "|----|------|----------|----------|----------|------|"]
        for r in sorted(vendored, key=lambda x: x["pkg"]):
            lines.append(f"| `{r['pkg']}` | {r['decls']} | {r['internal_tests']} | "
                         f"{r['external_tests']} | {r['platforms']} | {r['asm']} |")
    _write(OUT_DIR / "COVERAGE.md", "\n".join(lines) + "\n")

    plat = [
        "# 平台变体与汇编",
        "",
        "每个包的 `when platform is ...` / `when architecture is ...` 条件块",
        "对应 Go 的 build tag；汇编声明对应 `external assembly`。",
        "",
    ]
    for r in sorted(ok, key=lambda x: x["pkg"]):
        if not r["platform_conditions"] and not r["asm_files"]:
            continue
        plat.append(f"## `{r['pkg']}`")
        plat.append("")
        for cond in r["platform_conditions"]:
            plat.append(f"- 条件：`{cond}`")
        for name in r["asm_files"]:
            plat.append(f"- 汇编：`{name}`")
        plat.append("")
    _write(OUT_DIR / "PLATFORMS.md", "\n".join(plat).rstrip() + "\n")

    prov = [
        "# 源文件指纹（sha256）",
        f"# golang/go {VERSION}",
        "",
    ]
    for r in sorted(ok, key=lambda x: x["pkg"]):
        pkg_dir = pkgmap.package_dir(GO_SRC, r["pkg"])
        prov.append(f"[{json.dumps(r['pkg'])}]")
        for f in _source_files(pkg_dir):
            prov.append(f'"{f.name}" = "{_sha256(f)}"')
        prov.append("")
    _write(OUT_DIR / "PROVENANCE.toml", "\n".join(prov).rstrip() + "\n")


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--pkg", action="append", default=[])
    ap.add_argument("--limit", type=int, default=0)
    args = ap.parse_args(argv)

    if not GO_SRC.is_dir():
        print(f"error: Go source not found at {GO_SRC}", file=sys.stderr)
        return 2

    std = pkgmap.load_std_packages()
    order, graph = pkgmap.closure(GO_SRC, std, include_test_imports=True)
    all_paths = sorted(order)

    print(f"scanning symbols for {len(all_paths)} packages ...", file=sys.stderr)
    symbols = collect_symbols(GO_SRC, all_paths, parse)
    print(f"  {len(symbols.kinds)} symbols, {len(symbols.methods)} method sets",
          file=sys.stderr)

    targets = args.pkg or (order if args.all else [])
    if not targets:
        print("pass --all or --pkg <path>", file=sys.stderr)
        return 2
    if args.limit:
        targets = targets[:args.limit]

    stats = collections.Counter()
    failures = []
    results: list[dict] = []
    for i, pkg in enumerate(targets, 1):
        r = translate_package(pkg, all_paths, symbols)
        stats[r["status"]] += 1
        results.append(r)
        if r["status"] == "virtual":
            continue
        if r["status"] != "ok":
            failures.append(r)
            print(f"[{i}/{len(targets)}] {r['status']:8s} {pkg}"
                  f"  {r.get('error', '')}", file=sys.stderr)
        elif i % 25 == 0 or len(targets) <= 30:
            print(f"[{i}/{len(targets)}] ok       {pkg}", file=sys.stderr)

    print(f"\ntotal {len(targets)}: " + ", ".join(f"{k}={v}" for k, v in stats.items()))
    if args.all and not args.limit:
        _write_reports(results, all_paths)
    if failures:
        print(f"{len(failures)} failures", file=sys.stderr)
        for f in failures[:20]:
            print(f"  {f['pkg']}: {f.get('error', 'missing')}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
