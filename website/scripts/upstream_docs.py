#!/usr/bin/env python3
"""Extract upstream stdlib documentation from local Go, Zig, Rust, and C23 toolchains
and attach it to X stdlib modules via doc/api-coverage/{c23,go,zig,rust}.md.
"""

from __future__ import annotations

import glob
import os
import re
import subprocess
from collections import defaultdict
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
COVERAGE_DIR = REPO_ROOT / "doc" / "api-coverage"

MAX_DOC_LEN = 420
ARCH_MAX_DOC_LEN = 240
ROW_RE = re.compile(
    r"^\|\s*✅\s*\|\s*`([^`]+)`\s*\|\s*`([^`]+)`\s*\|\s*([^|]+?)\s*\|\s*`([^`]+)`\s*\|"
)

LANG_LABELS = {
    "go": "Go 1.27",
    "rust": "Rust 1.99",
    "zig": "Zig 0.17",
    "c23": "C23",
}

C23_KIND_EN = {
    "函数": "function",
    "宏": "macro",
    "类型": "type",
    "常量": "constant",
}

ZIG_DECL_RE = re.compile(
    r"^\s*pub\s+(?:inline\s+|export\s+|extern\s+|comptime\s+)?(fn|const|var)\s+([A-Za-z_][A-Za-z0-9_]*)\b"
)
ZIG_CONTAINER_RE = re.compile(
    r"^\s*pub\s+const\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(?:packed\s+|extern\s+)?(?:struct|enum|union|opaque)\b"
)

GO_FUNC_RE = re.compile(
    r"^func\s+(?:\(\s*(?:[A-Za-z_][A-Za-z0-9_]*\s+)?\*?([A-Za-z_][A-Za-z0-9_]*)\s*\)\s*)?([A-Z][A-Za-z0-9_]*)\b"
)
GO_TYPE_RE = re.compile(r"^type\s+([A-Z][A-Za-z0-9_]*)\b")
GO_CV_SINGLE_RE = re.compile(r"^(?:const|var)\s+([A-Z][A-Za-z0-9_]*)\b")
GO_CV_BLOCK_RE = re.compile(r"^(?:const|var)\s*\(")
GO_FIELD_OR_IDENT_RE = re.compile(r"^\s+([A-Z][A-Za-z0-9_]*)\b")

RUST_DECL_RE = re.compile(
    r"^\s*(?:pub(?:\([^)]*\))?\s+)?"
    r"(?:const\s+|async\s+|unsafe\s+|extern\s+(?:\"[^\"]*\"\s+)?)*"
    r"(fn|struct|enum|trait|type|const|static|union)\s+([A-Za-z_][A-Za-z0-9_]*)\b"
)
RUST_MACRO_RE = re.compile(r"^\s*macro_rules!\s+([A-Za-z_][A-Za-z0-9_]*)\b")
RUST_IMPL_RE = re.compile(
    r"^\s*(?:unsafe\s+)?impl(?:\s*<[^>]*>)?\s+(?:[A-Za-z0-9_:]+\s*(?:<[^>]*>\s*)?for\s+)?(?:\*?(?:const|mut)\s+|&(?:mut\s+)?)?([A-Za-z_][A-Za-z0-9_]*)"
)
RUST_SCOPE_OPEN_RE = re.compile(
    r"^\s*(?:pub(?:\([^)]*\))?\s+)?(?:unsafe\s+)?(struct|enum|trait|union)\s+([A-Za-z_][A-Za-z0-9_]*)\b"
)
RUST_STOP_HEADING_RE = re.compile(
    r"^#{1,3}\s+(?:Examples?|Panics?|Safety|Portability|Implementation|Errors?|Current implementation|Notes?)\b",
    re.I,
)


def truncate_doc(text: str, limit: int = MAX_DOC_LEN) -> str:
    text = text.replace("\r\n", "\n").strip()
    if not text:
        return ""
    if len(text) <= limit:
        return text
    cut = text[: limit - 3]
    sp = cut.rfind(" ")
    if sp > limit // 2:
        cut = cut[:sp]
    return cut.rstrip(".,;: ") + "..."


def clean_doc_lines(lines: list[str], stop_heading: bool = False) -> str:
    cleaned: list[str] = []
    in_fence = False
    for line in lines:
        s = line.strip()
        if s.startswith("```"):
            in_fence = not in_fence
            if cleaned and in_fence:
                break
            continue
        if in_fence:
            continue
        if stop_heading and cleaned and RUST_STOP_HEADING_RE.match(s):
            break
        cleaned.append(s)
    out: list[str] = []
    blank = False
    for s in cleaned:
        if not s:
            if out:
                blank = True
            continue
        if blank:
            out.append("")
            blank = False
        out.append(s)
        if len("\n".join(out)) >= MAX_DOC_LEN:
            break
    return truncate_doc("\n".join(out))


def clean_go_doc_lines(lines: list[str]) -> str:
    kept: list[str] = []
    blank = False
    for line in lines:
        trim = line.strip()
        if not trim:
            if kept:
                blank = True
            continue
        if line.startswith("\t") or line.startswith("    "):
            if kept:
                break
            continue
        if trim.startswith("//go:"):
            continue
        if blank:
            kept.append("")
            blank = False
        kept.append(trim)
        if len("\n".join(kept)) >= MAX_DOC_LEN:
            break
    return truncate_doc("\n".join(kept))


def find_go_src_dir() -> Path | None:
    try:
        proc = subprocess.run(
            ["go", "env", "GOROOT"], capture_output=True, text=True, timeout=15
        )
        if proc.returncode == 0:
            p = Path(proc.stdout.strip()) / "src"
            if p.is_dir():
                return p
    except Exception:
        pass
    cand = Path(r"C:\Users\ixion\scoop\apps\go\current\src")
    return cand if cand.is_dir() else None


def load_go_docs() -> dict[str, str]:
    src_dir = find_go_src_dir()
    if not src_dir:
        print("[upstream_docs] Go src dir not found")
        return {}

    out: dict[str, str] = {}
    go_files = 0
    for root, dirs, files in os.walk(src_dir):
        rel_root = Path(root).relative_to(src_dir).as_posix()
        dirs[:] = [
            d for d in dirs
            if d not in ("internal", "vendor", "testdata") and not (rel_root == "." and d == "cmd")
        ]
        if rel_root == ".":
            continue
        pkg = rel_root
        for fname in files:
            if not fname.endswith(".go") or fname.endswith("_test.go"):
                continue
            go_files += 1
            try:
                lines = Path(root, fname).read_text(encoding="utf-8", errors="replace").splitlines()
            except OSError:
                continue
            pending: list[str] = []
            in_cv_block = False
            in_struct_type: str | None = None
            depth = 0
            for line in lines:
                s = line.lstrip()
                if s.startswith("//"):
                    txt = s[2:]
                    pending.append(txt[1:] if txt.startswith(" ") else txt)
                    continue
                if not s or s.startswith("/*"):
                    pending = []
                    continue

                if in_cv_block:
                    if s.startswith(")"):
                        in_cv_block = False
                        pending = []
                        continue
                    fm = GO_FIELD_OR_IDENT_RE.match(line)
                    if fm and pending:
                        d = clean_go_doc_lines(pending)
                        if d:
                            out.setdefault(f"{pkg}.{fm.group(1)}", d)
                    pending = []
                    continue

                if in_struct_type is not None and depth == 1:
                    if s.startswith("}"):
                        in_struct_type = None
                        depth = 0
                        pending = []
                        continue
                    fm = GO_FIELD_OR_IDENT_RE.match(line)
                    if fm and pending:
                        d = clean_go_doc_lines(pending)
                        if d:
                            out.setdefault(f"{pkg}.{in_struct_type}.{fm.group(1)}", d)
                    pending = []
                    continue

                if depth == 0:
                    mfn = GO_FUNC_RE.match(line)
                    if mfn:
                        recv, name = mfn.group(1), mfn.group(2)
                        if pending:
                            d = clean_go_doc_lines(pending)
                            if d:
                                key = f"{pkg}.{recv}.{name}" if recv else f"{pkg}.{name}"
                                out.setdefault(key, d)
                        pending = []
                    else:
                        mt = GO_TYPE_RE.match(line)
                        if mt:
                            tname = mt.group(1)
                            if pending:
                                d = clean_go_doc_lines(pending)
                                if d:
                                    out.setdefault(f"{pkg}.{tname}", d)
                            if ("struct {" in line or "interface {" in line) and "}" not in line:
                                in_struct_type = tname
                            pending = []
                        elif GO_CV_BLOCK_RE.match(line):
                            in_cv_block = True
                            pending = []
                        else:
                            mc = GO_CV_SINGLE_RE.match(line)
                            if mc and pending:
                                d = clean_go_doc_lines(pending)
                                if d:
                                    out.setdefault(f"{pkg}.{mc.group(1)}", d)
                            pending = []
                else:
                    pending = []

                code = line.split("//", 1)[0]
                depth = max(0, depth + code.count("{") - code.count("}"))
                if depth == 0:
                    in_struct_type = None

    print(f"[upstream_docs] Go docs loaded: {len(out)} keys from {go_files} files")
    return out


def find_zig_std_dir() -> Path | None:
    try:
        proc = subprocess.run(
            ["zig", "env"], capture_output=True, text=True, timeout=15
        )
        if proc.returncode == 0:
            m = re.search(r'\.std_dir\s*=\s*"([^"]+)"', proc.stdout)
            if m:
                p = Path(m.group(1).replace("\\\\", "\\"))
                if p.is_dir():
                    return p
    except Exception:
        pass
    candidates = glob.glob(
        os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\zig.*\zig-*\lib\std")
    )
    for c in candidates:
        p = Path(c)
        if p.is_dir():
            return p
    return None


def load_zig_docs() -> tuple[dict[str, str], dict[str, str]]:
    std_dir = find_zig_std_dir()
    if not std_dir:
        print("[upstream_docs] Zig std_dir not found")
        return {}, {}

    exact: dict[str, str] = {}
    by_leaf: dict[str, str] = {}
    zig_files = sorted(std_dir.rglob("*.zig"))

    for fpath in zig_files:
        rel = fpath.relative_to(std_dir).as_posix()
        mod_rel = rel[:-4]
        if mod_rel.endswith("/index"):
            mod_rel = mod_rel[:-6]
        mod_prefix = "std" if mod_rel == "std" else "std." + mod_rel.replace("/", ".")

        try:
            lines = fpath.read_text(encoding="utf-8", errors="replace").splitlines()
        except OSError:
            continue

        mod_doc_lines: list[str] = []
        for l in lines[:30]:
            s = l.lstrip()
            if s.startswith("//!"):
                mod_doc_lines.append(s[3:][1:] if s[3:4] == " " else s[3:])
            elif s:
                break
        if mod_doc_lines:
            md = clean_doc_lines(mod_doc_lines)
            if md:
                exact[mod_prefix] = md

        pending: list[str] = []
        depth = 0
        containers: list[tuple[int, str]] = []

        for line in lines:
            s = line.lstrip()
            if s.startswith("///"):
                pending.append(s[3:][1:] if s[3:4] == " " else s[3:])
                continue
            if not s:
                pending = []
                continue

            dm = ZIG_DECL_RE.match(line)
            if dm and pending:
                sym = dm.group(2)
                doc_text = clean_doc_lines(pending)
                if doc_text:
                    prefix_parts = [mod_prefix] + [c[1] for c in containers]
                    full_key = ".".join(prefix_parts) + "." + sym
                    exact.setdefault(full_key, doc_text)
                    by_leaf.setdefault(sym, doc_text)
                pending = []
            elif not s.startswith("//"):
                pending = []

            cm = ZIG_CONTAINER_RE.match(line)
            code_part = line.split("//", 1)[0]
            opens = code_part.count("{")
            closes = code_part.count("}")
            if cm and opens > closes:
                containers.append((depth + 1, cm.group(1)))
            depth = max(0, depth + opens - closes)
            while containers and depth < containers[-1][0]:
                containers.pop()

    print(f"[upstream_docs] Zig docs loaded: {len(exact)} exact keys from {len(zig_files)} files")
    return exact, by_leaf


def find_rust_library_dir() -> Path | None:
    try:
        proc = subprocess.run(
            ["rustc", "--print", "sysroot"],
            capture_output=True,
            text=True,
            timeout=15,
        )
        if proc.returncode == 0:
            p = Path(proc.stdout.strip()) / "lib" / "rustlib" / "src" / "rust" / "library"
            if p.is_dir():
                return p
    except Exception:
        pass
    return None


def load_rust_source_docs() -> tuple[dict[str, str], dict[tuple[str, str], str], dict[str, str]]:
    """Fast scanner over Rust stdlib .rs files (core, alloc, std, stdarch)."""
    lib_dir = find_rust_library_dir()
    if not lib_dir:
        print("[upstream_docs] Rust library source dir not found")
        return {}, {}, {}

    by_type_mem: dict[str, str] = {}
    by_mod_name: dict[tuple[str, str], str] = {}
    by_leaf: dict[str, str] = {}
    rs_files = 0

    for sub in ("core", "alloc", "std", "stdarch"):
        sub_dir = lib_dir / sub
        if not sub_dir.is_dir():
            continue
        for root, dirs, files in os.walk(sub_dir):
            dirs[:] = [d for d in dirs if d not in ("tests", "benches", "examples")]
            mod_tail = Path(root).name
            for fname in files:
                if not fname.endswith(".rs"):
                    continue
                rs_files += 1
                fpath = Path(root, fname)
                stem = fname[:-3]
                file_mod = mod_tail if stem in ("mod", "lib") else stem
                is_arch = "core_arch" in fpath.parts or "arch" in fpath.parts
                try:
                    lines = fpath.read_text(encoding="utf-8", errors="replace").splitlines()
                except OSError:
                    continue

                pending: list[str] = []
                in_attr = False
                depth = 0
                scopes: list[tuple[int, str]] = []  # (depth_inside, TypeName)

                for line in lines:
                    s = line.strip()
                    if s.startswith("///"):
                        if in_attr:
                            in_attr = False
                        txt = s[3:]
                        pending.append(txt[1:] if txt.startswith(" ") else txt)
                        continue
                    if s.startswith("#[") or (in_attr and pending):
                        in_attr = not s.endswith("]")
                        continue
                    if not s:
                        pending = []
                        in_attr = False
                        continue

                    in_attr = False
                    # Match declaration with pending doc
                    sym_name = ""
                    mm = RUST_MACRO_RE.match(line)
                    if mm:
                        sym_name = mm.group(1)
                    else:
                        dm = RUST_DECL_RE.match(line)
                        if dm:
                            sym_name = dm.group(2)

                    if sym_name and pending:
                        doc_text = clean_doc_lines(pending, stop_heading=True)
                        if doc_text:
                            if scopes:
                                owner = scopes[-1][1]
                                by_type_mem.setdefault(f"{owner}::{sym_name}", doc_text)
                            by_mod_name.setdefault((file_mod, sym_name), doc_text)
                            by_mod_name.setdefault((mod_tail, sym_name), doc_text)
                            if is_arch or len(sym_name) >= 6 or sym_name.startswith("_"):
                                by_leaf.setdefault(sym_name, doc_text)
                        pending = []
                    elif not s.startswith("//"):
                        pending = []

                    # Track enclosing impl / struct / enum / trait scope
                    code = line.split("//", 1)[0]
                    opens = code.count("{")
                    closes = code.count("}")
                    if opens > closes:
                        im = RUST_IMPL_RE.match(line)
                        sm = RUST_SCOPE_OPEN_RE.match(line) if not im else None
                        if im and im.group(1) not in ("for", "where"):
                            scopes.append((depth + 1, im.group(1)))
                        elif sm:
                            scopes.append((depth + 1, sm.group(2)))

                    depth = max(0, depth + opens - closes)
                    while scopes and depth < scopes[-1][0]:
                        scopes.pop()

    print(
        f"[upstream_docs] Rust source docs loaded from {rs_files} files: "
        f"type_mem={len(by_type_mem)}, mod_name={len(by_mod_name)}, leaf={len(by_leaf)}"
    )
    return by_type_mem, by_mod_name, by_leaf


def lookup_rust_doc(
    source_api: str,
    by_type_mem: dict[str, str],
    by_mod_name: dict[tuple[str, str], str],
    by_leaf: dict[str, str],
) -> str:
    parts = [p for p in source_api.split("::") if p]
    if len(parts) < 2:
        return ""
    leaf = parts[-1]
    parent = parts[-2]
    # 1. Exact Type::method
    d = by_type_mem.get(f"{parent}::{leaf}")
    if d:
        return d
    # 2. (module_tail, item_name)
    d = by_mod_name.get((parent, leaf))
    if d:
        return d
    if len(parts) >= 3:
        d = by_mod_name.get((parts[-3], leaf))
        if d:
            return d
    # 3. Distinctive leaf fallback (critical for core::arch intrinsics)
    if source_api.startswith("core::arch::") or leaf.startswith("_") or len(leaf) >= 6:
        d = by_leaf.get(leaf)
        if d:
            return d
    return ""


def norm_leaf(s: str) -> str:
    return re.sub(r"[^a-z0-9]+", "", s.lower())


def api_leaf(lang: str, source_api: str) -> str:
    if lang == "rust":
        return source_api.split("::")[-1]
    if lang in ("go", "zig"):
        return source_api.split(".")[-1]
    return source_api


def parse_x_targets(
    x_col: str,
    x_exact_index: dict[tuple[str, str], tuple[str, str]],
    x_bare_index: dict[str, list[tuple[str, str]]],
) -> list[tuple[str, str]]:
    targets: list[tuple[str, str]] = []
    seen: set[tuple[str, str]] = set()
    for raw in x_col.split("/"):
        tok = raw.strip().split("(")[0].strip()
        if not tok or tok.startswith("asm") or tok.startswith("naked"):
            continue
        found: tuple[str, str] | None = None
        if "." in tok:
            parts = tok.split(".")
            mod = parts[0]
            sym = parts[1]
            for cand in (sym, f"{mod}_{sym}", f"{mod}.{sym}"):
                if (mod, cand) in x_exact_index:
                    found = x_exact_index[(mod, cand)]
                    break
            if not found and len(parts) >= 3:
                for cand in (parts[1], parts[2]):
                    if (mod, cand) in x_exact_index:
                        found = x_exact_index[(mod, cand)]
                        break
        else:
            bare = x_bare_index.get(tok, [])
            if len(bare) == 1:
                found = bare[0]
        if found and found not in seen:
            seen.add(found)
            targets.append(found)
    return targets


def preferred_lang_order(category: str) -> dict[str, int]:
    if category == "ext/compat-go":
        return {"go": 4, "rust": 2, "zig": 1, "c23": 1}
    if category in ("ext/compat-rust", "ext/arch"):
        return {"rust": 4, "zig": 2, "go": 1, "c23": 1}
    if category == "ext/compat-zig":
        return {"zig": 4, "rust": 2, "go": 1, "c23": 1}
    if category == "ext/compat-c":
        return {"c23": 4, "rust": 2, "go": 2, "zig": 1}
    return {"go": 3, "rust": 3, "zig": 2, "c23": 1}


def format_ref_label(lang: str, group: str, source_api: str) -> str:
    label = LANG_LABELS[lang]
    if lang == "c23":
        return f"{label} · {group} {source_api}"
    return f"{label} · {source_api}"


def enrich_modules(modules_data: list[dict[str, Any]]) -> dict[str, int]:
    x_exact_index: dict[tuple[str, str], tuple[str, str]] = {}
    x_bare_index: dict[str, list[tuple[str, str]]] = defaultdict(list)

    for mod in modules_data:
        mname = mod["name"]
        if mname == "builtins":
            continue
        for it in mod["items"]:
            name = it["name"]
            qual = it["qualified"]
            x_exact_index[(mname, name)] = (mname, name)
            x_exact_index[(mname, qual)] = (mname, name)
            if "." in qual:
                short = qual.split(".", 1)[1]
                x_exact_index[(mname, short)] = (mname, name)
            x_bare_index[name].append((mname, name))

    go_docs = load_go_docs()
    zig_exact, zig_leaf = load_zig_docs()
    rs_type_mem, rs_mod_name, rs_leaf = load_rust_source_docs()

    candidates: dict[tuple[str, str], list[dict[str, Any]]] = defaultdict(list)

    for lang in ("c23", "go", "zig", "rust"):
        cov_path = COVERAGE_DIR / f"{lang}.md"
        if not cov_path.is_file():
            continue
        matched_rows = 0
        with_prose = 0
        for line in cov_path.read_text(encoding="utf-8", errors="replace").splitlines():
            m = ROW_RE.match(line)
            if not m:
                continue
            group, source_api, kind_zh, x_col = m.group(1), m.group(2), m.group(3), m.group(4)
            targets = parse_x_targets(x_col, x_exact_index, x_bare_index)
            if not targets:
                continue
            matched_rows += 1

            doc_text = ""
            doc_text_zh = ""
            is_prose = False
            if lang == "go":
                doc_text = go_docs.get(source_api, "")
                if doc_text:
                    is_prose = True
            elif lang == "zig":
                doc_text = zig_exact.get(source_api, "")
                if not doc_text:
                    leaf = api_leaf("zig", source_api)
                    if len(leaf) >= 4:
                        doc_text = zig_leaf.get(leaf, "")
                if doc_text:
                    is_prose = True
            elif lang == "rust":
                doc_text = lookup_rust_doc(source_api, rs_type_mem, rs_mod_name, rs_leaf)
                if doc_text:
                    is_prose = True
            elif lang == "c23":
                kind_en = C23_KIND_EN.get(kind_zh, kind_zh)
                doc_text = f"ISO C23 {group} standard API `{source_api}` ({kind_en})."
                doc_text_zh = f"ISO C23 {group} 标准 API `{source_api}`（{kind_zh}）。"
                is_prose = False

            if is_prose:
                with_prose += 1

            ref_label = format_ref_label(lang, group, source_api)
            leaf_norm = norm_leaf(api_leaf(lang, source_api))
            for tgt in targets:
                candidates[tgt].append(
                    {
                        "lang": lang,
                        "ref": ref_label,
                        "doc": doc_text,
                        "doc_zh": doc_text_zh,
                        "is_prose": is_prose,
                        "leaf_norm": leaf_norm,
                    }
                )
        print(f"[upstream_docs] {lang}: matched_rows={matched_rows}, prose_rows={with_prose}")

    doc_sources: dict[str, int] = {"x": 0, "go": 0, "rust": 0, "zig": 0, "c23": 0}
    for mod in modules_data:
        mname = mod["name"]
        cat = mod["category"]
        is_arch_mod = cat == "ext/arch"
        lang_prefs = preferred_lang_order(cat)

        for it in mod["items"]:
            if it.get("doc"):
                it["doc_src"] = "x"
                doc_sources["x"] += 1
            if mname == "builtins":
                continue

            cands = candidates.get((mname, it["name"]))
            if not cands:
                continue

            x_short = it["qualified"].split(".", 1)[1] if "." in it["qualified"] else it["name"]
            x_norm = norm_leaf(x_short)
            x_name_norm = norm_leaf(it["name"])

            def score_cand(c: dict[str, Any]) -> tuple[int, int, int, int]:
                prose_score = 1 if c["is_prose"] else 0
                cl = c["leaf_norm"]
                if cl and (cl == x_norm or cl == x_name_norm):
                    name_score = 4
                elif cl and (x_norm.endswith(cl) or cl.endswith(x_norm)) and min(len(cl), len(x_norm)) >= 4:
                    name_score = 2
                elif cl and (cl in x_norm or x_norm in cl) and min(len(cl), len(x_norm)) >= 4:
                    name_score = 1
                else:
                    name_score = 0
                lang_score = lang_prefs.get(c["lang"], 0)
                has_doc = 1 if c["doc"] else 0
                return (prose_score, name_score, lang_score, has_doc)

            ranked = sorted(cands, key=score_cand, reverse=True)
            seen_refs: set[str] = set()
            refs: list[str] = []
            for c in ranked:
                r = c["ref"]
                if r not in seen_refs:
                    seen_refs.add(r)
                    refs.append(r)
                    if len(refs) >= 4:
                        break
            if refs:
                it["refs"] = refs

            if not it.get("doc"):
                best = ranked[0]
                best_score = score_cand(best)
                if len(cands) > 15 and best_score[1] == 0:
                    continue
                if best["doc"]:
                    limit = ARCH_MAX_DOC_LEN if is_arch_mod else MAX_DOC_LEN
                    doc_txt = truncate_doc(best["doc"], limit)
                    it["doc"] = doc_txt
                    it["doc_src"] = best["lang"]
                    it["doc_ref"] = best["ref"]
                    if best.get("doc_zh"):
                        it["doc_zh"] = truncate_doc(best["doc_zh"], limit)
                    doc_sources[best["lang"]] += 1

    total_doc = sum(doc_sources.values())
    print(f"[upstream_docs] Final doc sources: {doc_sources} (total={total_doc})")
    return doc_sources
