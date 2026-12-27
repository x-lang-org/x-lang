#!/usr/bin/env python3
"""X stage0 成熟化就绪检查 / X stage0 readiness check.

Run from anywhere with the standard library only:

    python -I compiler/tools/stage0_check.py
    python -I compiler/tools/stage0_check.py --smoke
    python -I compiler/tools/stage0_check.py --json <tmp>/stage0-check.json

What it checks (all numbers are recomputed from the working tree):

* compiler version and sha256 of the built stage0 compiler binary;
* stdlib module count with core/platform/ext buckets, stdlib tests and
  language tests (positive and negative);
* compiler source line counts (compiler/lib and compiler/bin OCaml files)
  and test line counts;
* the transitive import closure of the 16 compiler seed modules, its
  `_runtime_*` primitive kinds/call sites against the frozen, measured
  minimal-set budget (kinds <= 76, calls <= 82; see
  doc/x-bootstrap-plan.md section 3.3 and doc/x-stage0-runtime-core.md
  section 1.1) and the per-category split;
* whole-stdlib `_runtime_*` primitive totals (raw regex scan and code-only
  scan that ignores comments/string literals);
* forbidden high-level primitive families must be zero;
* presence of `compiler/tests/` sub-suites and their run.py runners;
* `--emit-c-determinism` (default ON): emit C twice for a hello fixture and
  for a list/record/closure fixture in a temporary directory and require
  byte-identical, non-empty output;
* `--smoke` (default OFF): run `x run test/stdlib/core_test.x` and
  `python -I test/language/run.py`.

Exit status: 0 when all checks pass (or only warnings remain), 1 otherwise.
A budget overrun is a FAIL unless `--allow-budget-change` is given, which
downgrades it to a warning.  Forbidden primitive families are always FAIL.
"""

from __future__ import annotations

import argparse
import collections
import datetime
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
from typing import Any

# ---------------------------------------------------------------------------
# Frozen baseline constants (doc/x-standard-library-design.md section 8.5)
# ---------------------------------------------------------------------------

SEED_MODULES = [
    "bytes",
    "errors",
    "filesystem",
    "format",
    "io",
    "limits",
    "lists",
    "maps",
    "os",
    "parse",
    "path",
    "process",
    "strings",
    "testing",
    "time",
    "unicode",
]

# Measured minimal set of the bootstrap closure after the pure-X errors.panic
# sink and the raw process/io handle boundaries landed (2026-12-27):
#   platform ABI (fs/io/os/process/time) 63 kinds / 68 calls
#   bytes_* 12 kinds / 13 calls, thread helper 1 kind / 1 call, _runtime_fail 0.
BUDGET_KINDS = 76
BUDGET_CALLS = 82

FORBIDDEN_PREFIXES = [
    "_runtime_math_",
    "_runtime_binary_",
    "_runtime_bits_",
    "_runtime_unicode_",
    "_runtime_format_",
    "_runtime_parse_float",
]

PLATFORM_PREFIXES = ("fs", "io", "os", "process", "time")

PRIMITIVE_RE = re.compile(r"_runtime_[A-Za-z0-9_]+")
IMPORT_RE = re.compile(
    r'^\s*import\s+(?:"([^"]+)"|([A-Za-z_][A-Za-z0-9_]*(?:[./][A-Za-z_][A-Za-z0-9_]*)*))'
    r'(?:\s+as\s+[A-Za-z_][A-Za-z0-9_]*)?\s*$'
)

HELLO_SOURCE = 'function main() {\n    write_string("hello\\n")\n}\n'

LIST_RECORD_CLOSURE_SOURCE = """record Point { x: integer, y: integer }

function make_adder(base: integer) -> function(integer) -> integer {
    return function (v: integer) -> integer { return v + base }
}

function main() {
    let p = Point(x: 3, y: 4)
    let add = make_adder(p.x)
    let xs = [1, 2, 3]
    let total = add(xs[1]) + p.y
    write_string(string(total) + "\\n")
}
"""

FIXTURES = [
    ("hello", HELLO_SOURCE),
    ("list_record_closure", LIST_RECORD_CLOSURE_SOURCE),
]


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def configure_streams() -> None:
    """Force UTF-8 output so Chinese/English summaries are stable on Windows."""
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def rel_posix(path: pathlib.Path, root: pathlib.Path) -> str:
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return str(path)


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_text(path: pathlib.Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def count_lines(path: pathlib.Path) -> int:
    try:
        return len(read_text(path).splitlines())
    except OSError:
        return 0


def strip_x(text: str, strip_strings: bool) -> str:
    """Remove X comments and optionally blank string/char literals.

    The X lexer has `//` line comments, `/* ... */` block comments, `"..."`,
    backtick raw strings and `'...'` character literals with backslash escapes.
    Keeping strings intact is needed for `import "..."`; blanking them avoids
    counting `_runtime_*` names that only appear inside messages/comments.
    """
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        if c == "/" and i + 1 < n and text[i + 1] == "/":
            while i < n and text[i] not in "\r\n":
                i += 1
        elif c == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                i += 1
            i = min(i + 2, n)
        elif c == '"' or c == "`" or c == "'":
            start = i
            quote = c
            i += 1
            while i < n:
                if quote != "`" and text[i] == "\\":
                    i += 2
                    continue
                if text[i] == quote:
                    i += 1
                    break
                i += 1
            if strip_strings:
                out.append(" ")
            else:
                out.append(text[start:i])
        else:
            out.append(c)
            i += 1
    return "".join(out)


def code_only(text: str) -> str:
    return strip_x(text, strip_strings=True)


def import_basenames(text: str) -> list[str]:
    cleaned = strip_x(text, strip_strings=False)
    names: list[str] = []
    for line in cleaned.splitlines():
        m = IMPORT_RE.match(line)
        if not m:
            continue
        raw = m.group(1) or m.group(2)
        parts = re.split(r"[./]", raw)
        names.append(parts[-1])
    return names


def primitive_counter(texts: list[str], graph: bool = True) -> collections.Counter[str]:
    counter: collections.Counter[str] = collections.Counter()
    for text in texts:
        source = code_only(text) if graph else text
        counter.update(PRIMITIVE_RE.findall(source))
    return counter


def primitive_category(name: str) -> str:
    if name == "_runtime_fail":
        return "fail"
    if name.startswith("_runtime_bytes_"):
        return "bytes"
    if name.startswith("_runtime_thread_"):
        return "thread"
    if any(name.startswith(f"_runtime_{p}_") for p in PLATFORM_PREFIXES):
        return "platform_abi"
    return "other"


def primitive_prefix(name: str) -> str:
    if name == "_runtime_fail":
        return "fail"
    parts = name.split("_")
    return parts[2] if len(parts) > 2 else name


def summarize_counter(counter: collections.Counter[str]) -> dict[str, dict[str, int]]:
    cats: dict[str, dict[str, int]] = {}
    prefixes: dict[str, dict[str, int]] = {}
    for name, calls in sorted(counter.items()):
        cat = primitive_category(name)
        entry = cats.setdefault(cat, {"kinds": 0, "calls": 0})
        entry["kinds"] += 1
        entry["calls"] += calls
        pref = primitive_prefix(name)
        pentry = prefixes.setdefault(pref, {"kinds": 0, "calls": 0})
        pentry["kinds"] += 1
        pentry["calls"] += calls
    for key in ("platform_abi", "bytes", "fail", "thread", "other"):
        cats.setdefault(key, {"kinds": 0, "calls": 0})
    return {"categories": cats, "prefixes": prefixes}


def run_process(
    args: list[str],
    cwd: pathlib.Path,
    timeout: int,
) -> tuple[int, str, str, bool]:
    """Return (returncode, stdout, stderr, timed_out)."""
    try:
        proc = subprocess.run(
            args,
            cwd=str(cwd),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
        )
        return proc.returncode, proc.stdout, proc.stderr, False
    except subprocess.TimeoutExpired as exc:
        out = exc.stdout or ""
        err = exc.stderr or ""
        if isinstance(out, bytes):
            out = out.decode("utf-8", errors="replace")
        if isinstance(err, bytes):
            err = err.decode("utf-8", errors="replace")
        return -1, out, err + f"\n[timeout after {timeout}s]", True
    except OSError as exc:
        return -1, "", f"{exc}", False


def find_compiler(root: pathlib.Path) -> pathlib.Path | None:
    env = os.environ.get("X_BIN")
    candidates: list[pathlib.Path] = []
    if env:
        candidates.append(pathlib.Path(env))
    exe = "x.exe" if os.name == "nt" else "x"
    candidates.append(root / "compiler" / "_build" / "default" / "bin" / exe)
    candidates.append(root / "compiler" / "_build" / "default" / "bin" / "x.exe")
    candidates.append(root / "compiler" / "_build" / "default" / "bin" / "x")
    for candidate in candidates:
        if candidate.exists() and candidate.is_file():
            return candidate
    return None


# ---------------------------------------------------------------------------
# Data collection
# ---------------------------------------------------------------------------


def collect_stdlib(root: pathlib.Path) -> dict[str, Any]:
    std_dir = root / "stdlib"
    files = sorted(std_dir.rglob("*.x")) if std_dir.exists() else []
    buckets = {"core": 0, "platform": 0, "ext": 0, "other": 0}
    bucket_lines = {"core": 0, "platform": 0, "ext": 0, "other": 0}
    basenames: dict[str, list[str]] = {}
    total_lines = 0
    for path in files:
        rel = path.relative_to(std_dir)
        layer = rel.parts[0] if len(rel.parts) > 1 else "other"
        if layer not in buckets:
            layer = "other"
        buckets[layer] += 1
        lines = count_lines(path)
        bucket_lines[layer] += lines
        total_lines += lines
        basenames.setdefault(path.stem, []).append(rel_posix(path, root))
    duplicates = {name: paths for name, paths in sorted(basenames.items()) if len(paths) > 1}
    return {
        "dir": rel_posix(std_dir, root),
        "files": files,
        "total": len(files),
        "buckets": buckets,
        "bucket_lines": bucket_lines,
        "lines": total_lines,
        "basenames": basenames,
        "duplicate_basenames": duplicates,
    }


def collect_tests(root: pathlib.Path, stdlib_files: list[pathlib.Path]) -> dict[str, Any]:
    stdlib_tests = sorted((root / "test" / "stdlib").glob("*_test.x"))
    lang_pos = sorted((root / "test" / "language").glob("*_test.x"))
    lang_neg = sorted((root / "test" / "language" / "negative").glob("*.x"))
    lang_runner = root / "test" / "language" / "run.py"
    stdlib_runner = root / "test" / "stdlib" / "run.py"
    return {
        "stdlib_tests": {
            "count": len(stdlib_tests),
            "lines": sum(count_lines(p) for p in stdlib_tests),
            "runner": rel_posix(stdlib_runner, root),
            "runner_exists": stdlib_runner.exists(),
        },
        "language": {
            "positive_count": len(lang_pos),
            "negative_count": len(lang_neg),
            "total_count": len(lang_pos) + len(lang_neg),
            "positive_lines": sum(count_lines(p) for p in lang_pos),
            "negative_lines": sum(count_lines(p) for p in lang_neg),
            "lines": sum(count_lines(p) for p in lang_pos) + sum(count_lines(p) for p in lang_neg),
            "runner": rel_posix(lang_runner, root),
            "runner_exists": lang_runner.exists(),
        },
    }


def collect_compiler_source(root: pathlib.Path) -> dict[str, Any]:
    # Recursive so nested dune modules (lib/driver, lib/ir, lib/support) are
    # counted alongside the top-level compiler/lib and compiler/bin files.
    lib_files = sorted((root / "compiler" / "lib").rglob("*.ml"))
    bin_files = sorted((root / "compiler" / "bin").rglob("*.ml"))
    files: list[dict[str, Any]] = []
    for path in lib_files + bin_files:
        files.append(
            {
                "path": rel_posix(path, root),
                "lines": count_lines(path),
                "bytes": path.stat().st_size if path.exists() else 0,
            }
        )
    explicit = {"runtime_source.ml", "unicode_data.ml"}
    frontend = [f for f in files if pathlib.Path(f["path"]).name not in explicit]
    runtime = [f for f in files if pathlib.Path(f["path"]).name in explicit]
    return {
        "files": files,
        "file_count": len(files),
        "lines": sum(f["lines"] for f in files),
        "frontend_lines": sum(f["lines"] for f in frontend),
        "runtime_lines": sum(f["lines"] for f in runtime),
    }


def collect_compiler_tests(root: pathlib.Path) -> dict[str, Any]:
    base = root / "compiler" / "tests"
    info: dict[str, Any] = {
        "path": rel_posix(base, root),
        "exists": base.exists() and base.is_dir(),
        "suites": [],
        "fixtures_x": 0,
        "fixtures_lines": 0,
    }
    if not info["exists"]:
        return info
    for child in sorted(base.iterdir()):
        if not child.is_dir():
            continue
        runner = child / "run.py"
        xs = sorted(child.rglob("*.x"))
        info["suites"].append(
            {
                "name": child.name,
                "runner": rel_posix(runner, root) if runner.exists() else None,
                "has_runner": runner.exists() and runner.is_file(),
                "x_files": len(xs),
                "x_lines": sum(count_lines(p) for p in xs),
            }
        )
    all_x = sorted(base.rglob("*.x"))
    info["fixtures_x"] = len(all_x)
    info["fixtures_lines"] = sum(count_lines(p) for p in all_x)
    return info


def analyze_closure(
    root: pathlib.Path,
    stdlib: dict[str, Any],
    all_files: list[pathlib.Path],
) -> dict[str, Any]:
    by_stem: dict[str, pathlib.Path] = {}
    for path in all_files:
        by_stem.setdefault(path.stem, path)

    seen: set[str] = set()
    order: list[str] = []
    missing: list[str] = []
    cycle_hits: list[list[str]] = []
    duplicates = stdlib["duplicate_basenames"]

    def visit(name: str, stack: list[str]) -> None:
        if name in stack:
            cycle_hits.append(stack + [name])
            return
        if name in seen:
            return
        if name not in by_stem:
            missing.append(name)
            return
        if name in duplicates:
            # The loader rejects ambiguous basenames; keep the first for
            # reporting but record the ambiguity as a failure condition.
            pass
        seen.add(name)
        stack.append(name)
        for dep in import_basenames(read_text(by_stem[name])):
            visit(dep, stack)
        stack.pop()
        order.append(name)

    for seed in SEED_MODULES:
        visit(seed, [])

    module_stats: dict[str, dict[str, Any]] = {}
    closure_counter: collections.Counter[str] = collections.Counter()
    closure_raw_counter: collections.Counter[str] = collections.Counter()
    for name in sorted(seen):
        path = by_stem[name]
        text = read_text(path)
        counter = primitive_counter([text])
        raw_counter = primitive_counter([text], graph=False)
        closure_counter.update(counter)
        closure_raw_counter.update(raw_counter)
        module_stats[name] = {
            "path": rel_posix(path, root),
            "lines": count_lines(path),
            "kinds": len(counter),
            "calls": sum(counter.values()),
            "raw_kinds": len(raw_counter),
            "raw_calls": sum(raw_counter.values()),
            "primitives": dict(sorted(counter.items())),
            "imports": import_basenames(text),
        }

    # Topological order from the DFS postorder is deterministic given the
    # sorted seed order; keep the exact order for the design document.
    all_stdlib_counter: collections.Counter[str] = collections.Counter()
    all_stdlib_raw: collections.Counter[str] = collections.Counter()
    for path in all_files:
        text = read_text(path)
        all_stdlib_counter.update(primitive_counter([text]))
        all_stdlib_raw.update(primitive_counter([text], graph=False))

    return {
        "seeds": list(SEED_MODULES),
        "modules": sorted(seen),
        "module_count": len(seen),
        "extra_modules": sorted(set(seen) - set(SEED_MODULES)),
        "order": order,
        "missing": sorted(set(missing)),
        "cycles": cycle_hits,
        "duplicates_in_closure": {k: v for k, v in duplicates.items() if k in seen},
        "module_stats": module_stats,
        "primitives": dict(sorted(closure_counter.items())),
        "kinds": len(closure_counter),
        "calls": sum(closure_counter.values()),
        "raw_kinds": len(closure_raw_counter),
        "raw_calls": sum(closure_raw_counter.values()),
        "categories": summarize_counter(closure_counter),
        "all_stdlib_primitives": dict(sorted(all_stdlib_counter.items())),
        "all_stdlib_kinds": len(all_stdlib_counter),
        "all_stdlib_calls": sum(all_stdlib_counter.values()),
        "all_stdlib_raw_kinds": len(all_stdlib_raw),
        "all_stdlib_raw_calls": sum(all_stdlib_raw.values()),
        "all_stdlib_categories": summarize_counter(all_stdlib_counter),
    }


def forbidden_report(
    root: pathlib.Path,
    all_files: list[pathlib.Path],
    closure_modules: set[str],
    closure_counter: collections.Counter[str],
) -> dict[str, Any]:
    counts = {prefix: 0 for prefix in FORBIDDEN_PREFIXES}
    closure_counts = {prefix: 0 for prefix in FORBIDDEN_PREFIXES}
    locations: dict[str, list[dict[str, Any]]] = {prefix: [] for prefix in FORBIDDEN_PREFIXES}

    for name, calls in closure_counter.items():
        for prefix in FORBIDDEN_PREFIXES:
            if name.startswith(prefix):
                closure_counts[prefix] += calls

    for path in all_files:
        text = read_text(path)
        source = code_only(text)
        names = PRIMITIVE_RE.findall(source)
        if not names:
            continue
        rel = rel_posix(path, root)
        for prefix in FORBIDDEN_PREFIXES:
            hits = [n for n in names if n.startswith(prefix)]
            if hits:
                counts[prefix] += len(hits)
                locations[prefix].append({"module": path.stem, "path": rel, "count": len(hits)})

    return {
        "prefixes": list(FORBIDDEN_PREFIXES),
        "counts": counts,
        "closure_counts": closure_counts,
        "locations": locations,
        "any_violation": any(v > 0 for v in counts.values()),
    }


# ---------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------


def check_compiler_binary(root: pathlib.Path) -> dict[str, Any]:
    compiler = find_compiler(root)
    info: dict[str, Any] = {
        "path": None,
        "exists": False,
        "version": None,
        "sha256": None,
        "size": None,
        "error": None,
    }
    if compiler is None:
        info["error"] = "compiler binary not found (build compiler/ with dune build or set X_BIN)"
        return info
    info["path"] = rel_posix(compiler, root)
    info["exists"] = True
    try:
        data = compiler.read_bytes()
        info["sha256"] = sha256_bytes(data)
        info["size"] = len(data)
    except OSError as exc:
        info["error"] = f"cannot read compiler binary: {exc}"
    code, out, err, timed_out = run_process([str(compiler), "version"], root, timeout=60)
    if timed_out:
        info["error"] = "`x version` timed out"
    elif code == 0:
        info["version"] = out.strip() or None
    else:
        info["error"] = f"`x version` exited {code}: {err.strip()[:200]}"
    info["_path_obj"] = compiler
    return info


def emit_c_stub() -> str | None:
    if os.name == "nt":
        if shutil.which("cmd"):
            return "cmd /c exit 0"
        return None
    if shutil.which("true"):
        return "true"
    return None


def check_emit_c_determinism(
    root: pathlib.Path,
    compiler: pathlib.Path,
    timeout: int = 180,
) -> dict[str, Any]:
    stub = emit_c_stub()
    results: list[dict[str, Any]] = []
    errors: list[str] = []
    with tempfile.TemporaryDirectory(prefix="x_stage0_check_") as td:
        tmp = pathlib.Path(td)
        for name, source in FIXTURES:
            src_path = tmp / f"{name}.x"
            src_path.write_text(source, encoding="utf-8", newline="\n")
            runs: list[dict[str, Any]] = []
            for run_index in (1, 2):
                c_path = tmp / f"{name}_{run_index}.c"
                exe_path = tmp / f"{name}_{run_index}.exe"
                args = [
                    str(compiler),
                    "build",
                    str(src_path),
                    "--emit-c",
                    str(c_path),
                    "-o",
                    str(exe_path),
                ]
                if stub:
                    args.extend(["--cc", stub])
                code, out, err, timed_out = run_process(args, root, timeout=timeout)
                exists = c_path.exists()
                data = c_path.read_bytes() if exists else b""
                runs.append(
                    {
                        "run": run_index,
                        "exit": code,
                        "timed_out": timed_out,
                        "exists": exists,
                        "bytes": len(data),
                        "sha256": sha256_bytes(data) if data else None,
                        "stderr": err.strip()[:400] if err.strip() else None,
                        "stdout": out.strip()[:400] if out.strip() else None,
                        "ok": code == 0 and exists and len(data) > 0,
                    }
                )
            first, second = runs
            identical = (
                first["ok"]
                and second["ok"]
                and first["bytes"] > 0
                and second["bytes"] > 0
                and first["sha256"] == second["sha256"]
                and first["bytes"] == second["bytes"]
            )
            fixture_result: dict[str, Any] = {
                "name": name,
                "source_bytes": len(source.encode("utf-8")),
                "runs": runs,
                "bytes": first["bytes"],
                "sha256": first["sha256"],
                "identical": identical,
                "ok": identical,
            }
            results.append(fixture_result)
            if not identical:
                if not first["ok"] or not second["ok"]:
                    bad = first if not first["ok"] else second
                    errors.append(
                        f"emit-c fixture `{name}` failed on run {bad['run']} "
                        f"(exit {bad['exit']}, bytes {bad['bytes']}): "
                        f"{(bad['stderr'] or bad['stdout'] or 'no output').strip()[:200]}"
                    )
                else:
                    errors.append(
                        f"emit-c fixture `{name}` is non-deterministic: "
                        f"run1 {first['bytes']}B {first['sha256']} vs "
                        f"run2 {second['bytes']}B {second['sha256']}"
                    )
    return {
        "enabled": True,
        "stub_cc": stub or "(default C compiler)",
        "fixtures": results,
        "ok": not errors,
        "errors": errors,
    }


def check_smoke(root: pathlib.Path, compiler: pathlib.Path) -> dict[str, Any]:
    info: dict[str, Any] = {"enabled": True, "checks": [], "ok": True, "errors": []}

    core_test = root / "test" / "stdlib" / "core_test.x"
    core_entry: dict[str, Any] = {
        "name": "core_test",
        "command": [str(compiler), "run", str(core_test)],
        "ok": False,
    }
    if not core_test.exists():
        core_entry["error"] = f"missing test file: {rel_posix(core_test, root)}"
        info["errors"].append(core_entry["error"])
    else:
        code, out, err, timed_out = run_process(core_entry["command"], root, timeout=600)
        core_entry.update(
            {
                "exit": code,
                "timed_out": timed_out,
                "stdout_tail": out.strip().splitlines()[-5:],
                "stderr_tail": err.strip().splitlines()[-5:],
                "ok": code == 0 and not timed_out and "core ok" in out,
            }
        )
        if not core_entry["ok"]:
            info["errors"].append(
                f"core_test smoke failed (exit {code}, timed_out={timed_out}): "
                f"{(err.strip() or out.strip())[:300]}"
            )
    info["checks"].append(core_entry)

    language_runner = root / "test" / "language" / "run.py"
    lang_entry: dict[str, Any] = {
        "name": "language_tests",
        "command": [sys.executable, "-I", str(language_runner)],
        "ok": False,
    }
    if not language_runner.exists():
        lang_entry["error"] = f"missing runner: {rel_posix(language_runner, root)}"
        info["errors"].append(lang_entry["error"])
    else:
        code, out, err, timed_out = run_process(lang_entry["command"], root, timeout=1200)
        match = re.search(r"(\d+)/(\d+) language tests passed", out)
        passed = int(match.group(1)) if match else None
        total = int(match.group(2)) if match else None
        lang_entry.update(
            {
                "exit": code,
                "timed_out": timed_out,
                "passed": passed,
                "total": total,
                "summary": match.group(0) if match else None,
                "stdout_tail": out.strip().splitlines()[-12:],
                "stderr_tail": err.strip().splitlines()[-5:],
                "ok": (
                    code == 0
                    and not timed_out
                    and match is not None
                    and total is not None
                    and total > 0
                    and passed == total
                ),
            }
        )
        if not lang_entry["ok"]:
            info["errors"].append(
                f"language tests smoke failed (exit {code}, timed_out={timed_out}, "
                f"summary={lang_entry['summary']!r}): {(err.strip() or out.strip())[-300:]}"
            )
    info["checks"].append(lang_entry)
    info["ok"] = not info["errors"]
    return info


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------


def build_result(root: pathlib.Path, args: argparse.Namespace) -> dict[str, Any]:
    failures: list[str] = []
    warnings: list[str] = []

    compiler_info = check_compiler_binary(root)
    compiler_path: pathlib.Path | None = compiler_info.pop("_path_obj", None)
    if not compiler_info["exists"]:
        failures.append(compiler_info["error"] or "compiler binary missing")
    elif compiler_info.get("error"):
        failures.append(compiler_info["error"])

    stdlib = collect_stdlib(root)
    if stdlib["total"] == 0:
        failures.append(f"no stdlib modules found under {rel_posix(root / 'stdlib', root)}")
    if stdlib["duplicate_basenames"]:
        warnings.append(
            "duplicate stdlib module basenames (ambiguous imports): "
            + ", ".join(sorted(stdlib["duplicate_basenames"]))
        )

    tests = collect_tests(root, stdlib["files"])
    compiler_source = collect_compiler_source(root)
    compiler_tests = collect_compiler_tests(root)

    closure = analyze_closure(root, stdlib, stdlib["files"])
    if closure["missing"]:
        failures.append("closure references missing stdlib modules: " + ", ".join(closure["missing"]))
    if closure["cycles"]:
        failures.append("closure import cycle detected: " + repr(closure["cycles"]))
    if closure["duplicates_in_closure"]:
        failures.append(
            "ambiguous module basename in closure: "
            + ", ".join(sorted(closure["duplicates_in_closure"]))
        )

    forbidden = forbidden_report(
        root,
        stdlib["files"],
        set(closure["modules"]),
        collections.Counter(closure["primitives"]),
    )
    if forbidden["any_violation"]:
        bad = ", ".join(
            f"{prefix}={count}" for prefix, count in forbidden["counts"].items() if count > 0
        )
        failures.append(f"forbidden high-level primitive families present in stdlib: {bad}")

    budget_within = closure["kinds"] <= BUDGET_KINDS and closure["calls"] <= BUDGET_CALLS
    budget = {
        "kinds_limit": BUDGET_KINDS,
        "calls_limit": BUDGET_CALLS,
        "kinds": closure["kinds"],
        "calls": closure["calls"],
        "within": budget_within,
        "allow_budget_change": bool(args.allow_budget_change),
    }
    if not budget_within:
        detail = (
            f"closure primitive budget exceeded: kinds {closure['kinds']} (limit {BUDGET_KINDS}), "
            f"calls {closure['calls']} (limit {BUDGET_CALLS})"
        )
        if args.allow_budget_change:
            warnings.append(detail + " [allowed by --allow-budget-change]")
        else:
            failures.append(detail)

    if not compiler_tests["exists"]:
        warnings.append("compiler/tests/ directory does not exist yet")
    elif not compiler_tests["suites"]:
        warnings.append("compiler/tests/ exists but has no sub-suite directories")
    elif not any(s["has_runner"] for s in compiler_tests["suites"]):
        warnings.append("compiler/tests/ sub-suites exist but none has a run.py runner")

    emit_c_info: dict[str, Any] | None = None
    if args.emit_c_determinism:
        if compiler_path is None:
            emit_c_info = {
                "enabled": True,
                "ok": False,
                "errors": ["compiler binary missing; cannot run emit-c determinism check"],
                "fixtures": [],
                "stub_cc": emit_c_stub(),
            }
            failures.append(emit_c_info["errors"][0])
        else:
            emit_c_info = check_emit_c_determinism(root, compiler_path, timeout=args.timeout)
            if not emit_c_info["ok"]:
                failures.append("emit-c determinism check failed: " + "; ".join(emit_c_info["errors"]))
    else:
        emit_c_info = {"enabled": False, "ok": None, "fixtures": [], "errors": [], "stub_cc": None}

    smoke_info: dict[str, Any] | None = None
    if args.smoke:
        if compiler_path is None:
            smoke_info = {
                "enabled": True,
                "ok": False,
                "checks": [],
                "errors": ["compiler binary missing; cannot run smoke tests"],
            }
            failures.append(smoke_info["errors"][0])
        else:
            smoke_info = check_smoke(root, compiler_path)
            if not smoke_info["ok"]:
                failures.append("smoke tests failed: " + "; ".join(smoke_info["errors"]))
    else:
        smoke_info = {"enabled": False, "ok": None, "checks": [], "errors": []}

    status = "PASS" if not failures else "FAIL"
    return {
        "tool": "compiler/tools/stage0_check.py",
        "timestamp_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
        "root": str(root),
        "status": status,
        "failures": failures,
        "warnings": warnings,
        "compiler": compiler_info,
        "stdlib": {
            "dir": stdlib["dir"],
            "total": stdlib["total"],
            "buckets": stdlib["buckets"],
            "bucket_lines": stdlib["bucket_lines"],
            "lines": stdlib["lines"],
            "duplicate_basenames": stdlib["duplicate_basenames"],
        },
        "tests": tests,
        "compiler_source": compiler_source,
        "compiler_tests": compiler_tests,
        "closure": {
            "seeds": closure["seeds"],
            "modules": closure["modules"],
            "module_count": closure["module_count"],
            "extra_modules": closure["extra_modules"],
            "order": closure["order"],
            "module_stats": closure["module_stats"],
            "primitives": closure["primitives"],
            "kinds": closure["kinds"],
            "calls": closure["calls"],
            "raw_kinds": closure["raw_kinds"],
            "raw_calls": closure["raw_calls"],
            "categories": closure["categories"],
            "all_stdlib_kinds": closure["all_stdlib_kinds"],
            "all_stdlib_calls": closure["all_stdlib_calls"],
            "all_stdlib_raw_kinds": closure["all_stdlib_raw_kinds"],
            "all_stdlib_raw_calls": closure["all_stdlib_raw_calls"],
            "all_stdlib_categories": closure["all_stdlib_categories"],
            "budget": budget,
            "forbidden": forbidden,
        },
        "emit_c_determinism": emit_c_info,
        "smoke": smoke_info,
    }


def render_report(result: dict[str, Any]) -> list[str]:
    lines: list[str] = []
    add = lines.append

    add("=== X stage0 就绪检查 / X stage0 readiness check ===")
    add(f"root: {result['root']}")
    comp = result["compiler"]
    add(f"compiler: {comp['path'] or '(not found)'}")
    add(f"version:  {comp['version'] or '(unavailable)'}")
    add(f"sha256:   {comp['sha256'] or '(unavailable)'}")
    if comp["size"] is not None:
        add(f"size:     {comp['size']} bytes")

    std = result["stdlib"]
    buckets = std["buckets"]
    ok_std = std["total"] > 0 and not result["closure"].get("missing")
    add(
        f"[{'OK' if ok_std else 'FAIL'}] stdlib: {std['total']} modules "
        f"(core {buckets['core']}, platform {buckets['platform']}, ext {buckets['ext']}"
        + (f", other {buckets['other']}" if buckets["other"] else "")
        + f"), {std['lines']} lines"
    )
    if std["duplicate_basenames"]:
        add(f"[WARN] duplicate stdlib module basenames: {sorted(std['duplicate_basenames'])}")

    tests = result["tests"]
    st_tests = tests["stdlib_tests"]
    lang = tests["language"]
    add(
        f"[OK] tests: stdlib {st_tests['count']} files ({st_tests['lines']} lines, "
        f"runner={'yes' if st_tests['runner_exists'] else 'no'}); "
        f"language {lang['total_count']} files "
        f"(positive {lang['positive_count']}, negative {lang['negative_count']}, "
        f"{lang['lines']} lines, runner={'yes' if lang['runner_exists'] else 'no'})"
    )

    src = result["compiler_source"]
    add(
        f"[OK] compiler source: {src['file_count']} OCaml files, {src['lines']} lines "
        f"(frontend+driver {src['frontend_lines']}, embedded runtime+unicode {src['runtime_lines']})"
    )

    ct = result["compiler_tests"]
    if not ct["exists"]:
        add("[WARN] compiler/tests/: missing (no compiler-level test suites yet)")
    else:
        suite_text = ", ".join(
            f"{s['name']}({'runner' if s['has_runner'] else 'no runner'}, {s['x_files']} .x)"
            for s in ct["suites"]
        ) or "(no sub-suites)"
        add(
            f"[OK] compiler/tests/: {len(ct['suites'])} sub-suites "
            f"[{suite_text}], {ct['fixtures_x']} fixtures / {ct['fixtures_lines']} lines"
        )

    closure = result["closure"]
    budget = closure["budget"]
    cats = closure["categories"]["categories"]
    pref = closure["categories"]["prefixes"]
    add("")
    add(
        "--- 闭包原语统计 / closure primitive statistics ---"
    )
    add(
        f"  modules: {closure['module_count']} "
        f"(seeds {len(closure['seeds'])} + pure-X deps {closure['extra_modules']})"
    )
    add(f"  modules list: {', '.join(closure['modules'])}")
    add(
        f"  kinds: {closure['kinds']} (budget <= {budget['kinds_limit']}), "
        f"calls: {closure['calls']} (budget <= {budget['calls_limit']})"
    )
    if budget["within"]:
        add(f"  [OK] primitive budget within limits (kinds<= {budget['kinds_limit']}, calls<= {budget['calls_limit']})")
    else:
        tag = "WARN" if budget["allow_budget_change"] else "FAIL"
        add(
            f"  [{tag}] primitive budget exceeded: kinds {closure['kinds']}/{budget['kinds_limit']}, "
            f"calls {closure['calls']}/{budget['calls_limit']}"
        )
    add(
        "  split by category (kinds / calls): "
        + ", ".join(
            f"{name} {cats[name]['kinds']}/{cats[name]['calls']}"
            for name in ("platform_abi", "bytes", "fail", "thread", "other")
        )
    )
    add(
        "  split by prefix (kinds / calls): "
        + ", ".join(
            f"{name} {pref[name]['kinds']}/{pref[name]['calls']}"
            for name in sorted(pref)
        )
    )
    add(
        f"  whole stdlib: {closure['all_stdlib_kinds']} kinds / {closure['all_stdlib_calls']} calls "
        f"(code-only); {closure['all_stdlib_raw_kinds']}/{closure['all_stdlib_raw_calls']} raw"
    )

    forbidden = closure["forbidden"]
    if forbidden["any_violation"]:
        add(
            "[FAIL] forbidden primitive families present: "
            + ", ".join(f"{k}={v}" for k, v in forbidden["counts"].items() if v > 0)
        )
    else:
        add(
            "[OK] forbidden primitive families = 0: "
            + ", ".join(forbidden["prefixes"])
        )
    add(
        "  closure per-module (kinds/calls): "
        + ", ".join(
            f"{name} {stat['kinds']}/{stat['calls']}"
            for name, stat in sorted(
                closure["module_stats"].items(), key=lambda kv: (-kv[1]["calls"], kv[0])
            )
        )
    )

    add("")
    emit = result["emit_c_determinism"]
    if emit["enabled"]:
        if emit["ok"]:
            add(f"[OK] emit-c determinism: {len(emit['fixtures'])} fixtures identical (stub cc: {emit['stub_cc']})")
        else:
            add(f"[FAIL] emit-c determinism: {'; '.join(emit['errors'])}")
        for fixture in emit["fixtures"]:
            state = "OK" if fixture["identical"] else "FAIL"
            add(
                f"  {state} {fixture['name']}: {fixture['bytes']} bytes, sha256 {fixture['sha256']}"
            )
    else:
        add("[SKIP] emit-c determinism check disabled (--no-emit-c-determinism)")

    smoke = result["smoke"]
    add("")
    if smoke["enabled"]:
        for check in smoke["checks"]:
            state = "OK" if check["ok"] else "FAIL"
            extra = ""
            if check.get("passed") is not None and check.get("total") is not None:
                extra = f" ({check['passed']}/{check['total']} passed)"
            add(f"[{state}] smoke {check['name']}: exit {check.get('exit')}{extra}")
        if not smoke["ok"]:
            add(f"[FAIL] smoke: {'; '.join(smoke['errors'])}")
    else:
        add("[SKIP] smoke tests disabled (pass --smoke to enable)")

    add("")
    if result["warnings"]:
        for warning in result["warnings"]:
            add(f"[WARN] {warning}")
    if result["failures"]:
        for failure in result["failures"]:
            add(f"[FAIL] {failure}")
    add(f"RESULT: {result['status']}")
    return lines


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="X stage0 maturity readiness check (zero third-party deps, run with python -I)."
    )
    parser.add_argument(
        "--root",
        default=None,
        help="repository root (default: two levels above this script)",
    )
    parser.add_argument(
        "--json",
        default=None,
        metavar="OUT",
        help="write the full JSON result to OUT",
    )
    parser.add_argument(
        "--smoke",
        action="store_true",
        help="also run test/stdlib/core_test.x and test/language/run.py",
    )
    parser.add_argument(
        "--emit-c-determinism",
        dest="emit_c_determinism",
        action="store_true",
        default=True,
        help="check emit-c byte determinism on two fixtures (default: enabled)",
    )
    parser.add_argument(
        "--no-emit-c-determinism",
        dest="emit_c_determinism",
        action="store_false",
        help="skip the emit-c determinism check",
    )
    parser.add_argument(
        "--allow-budget-change",
        action="store_true",
        help="downgrade primitive budget overruns from FAIL to WARN",
    )
    parser.add_argument(
        "--timeout",
        type=int,
        default=180,
        help="per emit-c invocation timeout in seconds (default 180)",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    configure_streams()
    args = parse_args(sys.argv[1:] if argv is None else argv)
    if args.root:
        root = pathlib.Path(args.root).resolve()
    else:
        root = pathlib.Path(__file__).resolve().parents[2]
    if not root.exists():
        print(f"root does not exist: {root}", file=sys.stderr)
        return 2

    result = build_result(root, args)
    for line in render_report(result):
        print(line)

    if args.json:
        out_path = pathlib.Path(args.json)
        if out_path.parent and not out_path.parent.exists():
            out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(
            json.dumps(result, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
            newline="\n",
        )
        print(f"json written: {out_path}")

    return 0 if result["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
