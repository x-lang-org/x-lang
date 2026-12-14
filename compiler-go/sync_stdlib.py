#!/usr/bin/env python3
"""Stage library/**/*.x and compiler-go/bridges/** into compiler-go/src/std/<pkg>/."""

import os
import re
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIBRARY_DIR = os.path.join(ROOT, "library")
STD_DIR = os.path.join(ROOT, "compiler-go", "src", "std")
BRIDGES_DIR = os.path.join(ROOT, "compiler-go", "bridges")

STRIP_EXTERN_PKGS = {
    "internal/abi",
    "internal/cpu",
    "internal/bytealg",
    "internal/runtime/atomic",
    "sync/atomic",
    "math",
    "maps",
    "internal/synctest",
    "internal/sync",
    "sync",
    "hash/crc32",
    "internal/runtime/maps",
    "internal/runtime/sys",
    "internal/runtime/syscall/windows",
}

EXTERN_DECL_RE = re.compile(r"^\s*(?:export\s+)?extern\s+function\b")


def strip_extern_decls(text: str) -> str:
    """Remove single-line extern function declarations and immediately attached @target / go: comments."""
    lines = text.splitlines(keepends=True)
    remove = [False] * len(lines)
    for i, line in enumerate(lines):
        if EXTERN_DECL_RE.match(line):
            remove[i] = True
            j = i - 1
            while j >= 0:
                s = lines[j].strip()
                if s.startswith("@target(") or s.startswith("// go:") or s.startswith("// NO go:"):
                    remove[j] = True
                    j -= 1
                else:
                    break
    return "".join(line for i, line in enumerate(lines) if not remove[i])


def patch_math_bits(text: str) -> str:
    old = """// go:linkname overflowError runtime.overflowError
let mutable overflow_error: Error = nil

// go:linkname divideError runtime.divideError
let mutable divide_error: Error = nil"""
    new = """struct BitsError {
    msg: string,
}

export function (e: BitsError).error() -> string {
    return e.msg
}

let overflow_error: Error = BitsError { msg: "integer overflow" }

let divide_error: Error = BitsError { msg: "integer divide by zero" }"""
    if old in text:
        return text.replace(old, new, 1)
    return text


def main():
    count = 0
    for dirpath, _, filenames in os.walk(LIBRARY_DIR):
        for fn in sorted(filenames):
            if not fn.endswith(".x"):
                continue
            src = os.path.join(dirpath, fn)
            rel = os.path.relpath(src, LIBRARY_DIR)
            pkg_rel = os.path.splitext(rel)[0]
            pkg_norm = pkg_rel.replace(os.sep, "/")
            dst_dir = os.path.join(STD_DIR, pkg_rel)
            os.makedirs(dst_dir, exist_ok=True)
            dst = os.path.join(dst_dir, os.path.basename(pkg_rel) + ".x")

            with open(src, "r", encoding="utf-8") as f:
                content = f.read()

            if pkg_norm == "math/bits":
                content = patch_math_bits(content)
            elif pkg_norm in STRIP_EXTERN_PKGS:
                content = strip_extern_decls(content)

            with open(dst, "w", encoding="utf-8", newline="\n") as f:
                f.write(content)
            count += 1

    # Remove any stale _bridge.go files inside src/std
    for dirpath, _, filenames in os.walk(STD_DIR):
        for fn in filenames:
            if fn == "_bridge.go":
                os.remove(os.path.join(dirpath, fn))

    bridge_count = 0
    if os.path.isdir(BRIDGES_DIR):
        for dirpath, _, filenames in os.walk(BRIDGES_DIR):
            for fn in sorted(filenames):
                src = os.path.join(dirpath, fn)
                rel = os.path.relpath(src, BRIDGES_DIR)
                dst = os.path.join(STD_DIR, rel)
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                shutil.copy2(src, dst)
                bridge_count += 1

    # Copy required //go:embed asset directories from upstream src/ into src/std/
    embed_assets = [
        ("encoding/json/internal/jsontest/_embed", "encoding/json/internal/jsontest/_embed"),
        ("internal/trace/traceviewer/static", "internal/trace/traceviewer/static"),
    ]
    src_root = os.path.join(ROOT, "compiler-go", "src")
    for src_rel, dst_rel in embed_assets:
        src_asset = os.path.join(src_root, src_rel)
        dst_asset = os.path.join(STD_DIR, dst_rel)
        if os.path.isdir(src_asset):
            shutil.copytree(src_asset, dst_asset, dirs_exist_ok=True)

    print(f"Synced {count} X stdlib packages and {bridge_count} bridge files into {STD_DIR}")


if __name__ == "__main__":
    main()
