#!/usr/bin/env python3
"""Round 4 stage1 module unit-test runner (52 new modules, pure X).

Usage (from anywhere, standard library only, run with ``python -I``):

    python -I compiler/stage1/tests/run_stage1_modules_test.py
    python -I compiler/stage1/tests/run_stage1_modules_test.py --json <tmp>/r4.json
    python -I compiler/stage1/tests/run_stage1_modules_test.py --filter ir
    python -I compiler/stage1/tests/run_stage1_modules_test.py --x-bin <path-to-x>

What it runs (every row reports PASS, FAIL or SKIP):

* ``test_r4_ir.x``       pure-X unit tests for the IR / optimiser / pipeline /
                         cache modules: stage1_hir, stage1_hir_lower,
                         stage1_mir, stage1_mir_lower, stage1_mir_opt,
                         stage1_mir_ssa, stage1_mir_ssa_lower,
                         stage1_mir_ssa_opt, stage1_lir, stage1_opt,
                         stage1_pipeline, stage1_cache;
* ``test_r4_backend.x``  pure-X unit tests for the backend / emitter modules:
                         stage1_emit_llvm, stage1_emit_pe, stage1_emit_coff,
                         stage1_emit_elf, stage1_emit_elf_obj,
                         stage1_x64_asm, stage1_native, stage1_native_gc,
                         stage1_native_link, stage1_native_link_elf,
                         stage1_native_obj, stage1_native_obj_link (plus the
                         stage1_jit / stage1_backend_api facade and the
                         toolchain helpers);
* ``test_r4_xrt_gc.x``   pure-X unit tests for the runtime and GC modules:
                         stage1_xrt, stage1_xrt_alloc, stage1_xrt_binary,
                         stage1_xrt_bits, stage1_xrt_bytes_api,
                         stage1_xrt_bytes_primitives, stage1_xrt_datas,
                         stage1_xrt_encoding, stage1_xrt_fenv,
                         stage1_xrt_float, stage1_xrt_fmt, stage1_xrt_fs,
                         stage1_xrt_gc, stage1_xrt_gc_facade,
                         stage1_xrt_greentea, stage1_xrt_io, stage1_xrt_list,
                         stage1_xrt_lxr, stage1_xrt_map, stage1_xrt_math,
                         stage1_xrt_mem, stage1_xrt_os, stage1_xrt_path,
                         stage1_xrt_stackmaps, stage1_xrt_sync,
                         stage1_xrt_time, stage1_xrt_unicode, stage1_xrt_zgc.

Plus two hard checks that do not depend on the test files' own assertions:

* ``coverage``      every one of the 52 new modules is (a) imported by at
                    least one ``test_r4_*.x`` file and (b) actually called
                    through a module-qualified reference (``mod.fn(...)``),
                    so a module cannot silently drop out of the suite;
* ``default_gc``    the pure-X GC selection layer defaults to LXR:
                    ``selfhost_fixtures/gc_default_probe.x`` must print
                    ``default_gc=lxr`` and list all four collectors
                    (lxr, zgc, greentea, datas) as available.

The test files run in module mode with ``X_STDLIB=compiler/stage1/src`` (the
same way ``stage0_verify.py`` and ``run_selfhost_suite.py`` run stage1 tests).
Only temporary files are written; the repository is not modified.

Exit status: 0 when every check passed, 1 on any FAIL, 2 on usage errors.
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import subprocess
import sys
import time
from typing import Any

HERE = pathlib.Path(__file__).resolve().parent
STAGE1 = HERE.parent
ROOT = STAGE1.parents[1]
SRC = STAGE1 / "src"
FIXTURES = HERE / "selfhost_fixtures"
DEFAULT_TIMEOUT = 1800

# The 52 new stage1 modules from the Round 4 integration tree (relative to the
# pre-Round-4 baseline of 13 modules).  Grouped by the test file that must
# cover them.
R4_MODULE_GROUPS: dict[str, list[str]] = {
    "ir": [
        "stage1_hir",
        "stage1_hir_lower",
        "stage1_mir",
        "stage1_mir_lower",
        "stage1_mir_opt",
        "stage1_mir_ssa",
        "stage1_mir_ssa_lower",
        "stage1_mir_ssa_opt",
        "stage1_lir",
        "stage1_opt",
        "stage1_pipeline",
        "stage1_cache",
    ],
    "backend": [
        "stage1_emit_llvm",
        "stage1_emit_pe",
        "stage1_emit_coff",
        "stage1_emit_elf",
        "stage1_emit_elf_obj",
        "stage1_x64_asm",
        "stage1_native",
        "stage1_native_gc",
        "stage1_native_link",
        "stage1_native_link_elf",
        "stage1_native_obj",
        "stage1_native_obj_link",
    ],
    "xrt_gc": [
        "stage1_xrt",
        "stage1_xrt_alloc",
        "stage1_xrt_binary",
        "stage1_xrt_bits",
        "stage1_xrt_bytes_api",
        "stage1_xrt_bytes_primitives",
        "stage1_xrt_datas",
        "stage1_xrt_encoding",
        "stage1_xrt_fenv",
        "stage1_xrt_float",
        "stage1_xrt_fmt",
        "stage1_xrt_fs",
        "stage1_xrt_gc",
        "stage1_xrt_gc_facade",
        "stage1_xrt_greentea",
        "stage1_xrt_io",
        "stage1_xrt_list",
        "stage1_xrt_lxr",
        "stage1_xrt_map",
        "stage1_xrt_math",
        "stage1_xrt_mem",
        "stage1_xrt_os",
        "stage1_xrt_path",
        "stage1_xrt_stackmaps",
        "stage1_xrt_sync",
        "stage1_xrt_time",
        "stage1_xrt_unicode",
        "stage1_xrt_zgc",
    ],
}

TEST_FILES: dict[str, str] = {
    "ir": "test_r4_ir.x",
    "backend": "test_r4_backend.x",
    "xrt_gc": "test_r4_xrt_gc.x",
}

PASS_MARKER = "all checks passed"


def all_r4_modules() -> list[str]:
    out: list[str] = []
    for group in ("ir", "backend", "xrt_gc"):
        out.extend(R4_MODULE_GROUPS[group])
    return out


def find_compiler() -> pathlib.Path:
    env = os.environ.get("X_BIN")
    if env:
        path = pathlib.Path(env)
        if not path.exists():
            raise SystemExit(f"X_BIN points at a missing compiler: {path}")
        return path
    for candidate in (
        ROOT / "compiler" / "_build" / "default" / "bin" / "x.exe",
        ROOT / "compiler" / "_build" / "default" / "bin" / "x",
    ):
        if candidate.exists():
            return candidate
    raise SystemExit("cannot find X compiler; build compiler/ (dune build) or set X_BIN")


def module_mode_env() -> dict[str, str]:
    env = dict(os.environ)
    env["X_STDLIB"] = str(SRC)
    return env


def run_process(argv: list[str], timeout: int, env: dict[str, str] | None = None) -> dict[str, Any]:
    started = time.perf_counter()
    try:
        proc = subprocess.run(
            argv,
            cwd=str(ROOT),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
        )
        return {
            "returncode": proc.returncode,
            "stdout": proc.stdout,
            "stderr": proc.stderr,
            "elapsed": time.perf_counter() - started,
            "timed_out": False,
        }
    except subprocess.TimeoutExpired:
        return {
            "returncode": -1,
            "stdout": "",
            "stderr": "",
            "elapsed": time.perf_counter() - started,
            "timed_out": True,
        }


def tail(text: str, limit: int = 400) -> str:
    text = text.replace("\r\n", "\n").replace("\r", "\n").strip()
    return text[-limit:] if len(text) > limit else text


# ---------------------------------------------------------------------------
# static coverage audit
# ---------------------------------------------------------------------------


def _module_declared_functions(mod: str) -> list[str]:
    """Function names declared in compiler/stage1/src/<mod>.x."""
    path = SRC / f"{mod}.x"
    if not path.is_file():
        return []
    text = path.read_text(encoding="utf-8", errors="replace")
    return sorted(set(re.findall(r"^function\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(", text, re.M)))


def audit_coverage() -> dict[str, Any]:
    """Every one of the 52 modules must be imported and called by a test file.

    For each module we require:
      * an ``import <module>`` line in the matching ``test_r4_*.x`` file;
      * at least one call to a function declared by that module's source, in
        either spelling the X loader accepts: the module-qualified form
        ``<module>.<fn>(`` or the declared (prefixed) name ``<decl_fn>(``
        (``stage1_x64_asm`` declares ``stage1_x64_*`` functions, so its calls
        use the declared spelling);
      * the module source file exists.
    Returns a structured per-module report plus a list of problems.
    """
    contents: dict[str, str] = {}
    for group, name in TEST_FILES.items():
        path = HERE / name
        contents[group] = path.read_text(encoding="utf-8", errors="replace") if path.is_file() else ""

    modules: list[dict[str, Any]] = []
    problems: list[str] = []
    for group, names in R4_MODULE_GROUPS.items():
        text = contents[group]
        for mod in names:
            imported = re.search(r"^\s*import\s+" + re.escape(mod) + r"\s*$", text, re.M) is not None
            declared = _module_declared_functions(mod)
            # module-qualified function call, e.g. stage1_xrt_gc.default_kind(
            qualified = re.findall(r"\b" + re.escape(mod) + r"\.([A-Za-z_][A-Za-z0-9_]*)\s*\(", text)
            # calls to declared names (covers modules whose functions use a
            # different prefix, e.g. stage1_x64_asm -> stage1_x64_*)
            declared_hits: list[str] = []
            for fn in declared:
                if re.search(r"(?<![A-Za-z0-9_])" + re.escape(fn) + r"\s*\(", text):
                    declared_hits.append(fn)
            src_exists = (SRC / f"{mod}.x").is_file()
            called = len(qualified) > 0 or len(declared_hits) > 0
            ok = imported and called and src_exists
            if not imported:
                problems.append(f"{mod}: not imported by {TEST_FILES[group]}")
            if not called:
                problems.append(f"{mod}: imported but never called via module-qualified or declared function name")
            if not src_exists:
                problems.append(f"{mod}: source compiler/stage1/src/{mod}.x is missing")
            modules.append(
                {
                    "module": mod,
                    "group": group,
                    "test_file": TEST_FILES[group],
                    "imported": imported,
                    "qualified_calls": len(qualified),
                    "declared_calls": len(declared_hits),
                    "distinct_callees": sorted(set(qualified) | set(declared_hits)),
                    "ok": ok,
                }
            )
    return {
        "total": len(modules),
        "covered": sum(1 for m in modules if m["ok"]),
        "problems": problems,
        "modules": modules,
    }


# ---------------------------------------------------------------------------
# test file runs
# ---------------------------------------------------------------------------


def run_test_file(x: pathlib.Path, group: str, timeout: int) -> dict[str, Any]:
    name = TEST_FILES[group]
    path = HERE / name
    if not path.is_file():
        return {"group": group, "file": name, "status": "FAIL", "detail": "test file missing", "returncode": -1}
    proc = run_process([str(x), "run", str(path)], timeout, module_mode_env())
    stdout = proc["stdout"].replace("\r\n", "\n")
    fail_lines = [ln for ln in stdout.splitlines() if ln.startswith("FAIL")]
    ok = (
        proc["returncode"] == 0
        and not proc["timed_out"]
        and PASS_MARKER in stdout
        and not fail_lines
    )
    if proc["timed_out"]:
        status, detail = "FAIL", f"timed out after {timeout}s"
    elif ok:
        status = "PASS"
        # last progress line is the "all checks passed" marker
        detail = "exit 0; " + PASS_MARKER
    else:
        status = "FAIL"
        detail = f"exit {proc['returncode']}: " + tail(proc["stderr"] or stdout, 300)
    return {
        "group": group,
        "file": name,
        "status": status,
        "returncode": proc["returncode"],
        "elapsed": round(proc["elapsed"], 2),
        "detail": detail,
        "stdout_tail": stdout.splitlines()[-12:],
        "stderr_tail": proc["stderr"].replace("\r\n", "\n").splitlines()[-12:],
    }


# ---------------------------------------------------------------------------
# hard check: default GC is LXR
# ---------------------------------------------------------------------------


def run_default_gc_check(x: pathlib.Path, timeout: int) -> dict[str, Any]:
    probe = FIXTURES / "gc_default_probe.x"
    if not probe.is_file():
        return {"name": "default_gc", "status": "SKIP", "detail": f"fixture missing: {probe}"}
    proc = run_process([str(x), "run", str(probe)], timeout, module_mode_env())
    text = proc["stdout"].replace("\r\n", "\n")
    lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
    default_line = next((ln for ln in lines if ln.startswith("default_gc=")), "")
    avail = next((ln for ln in lines if ln.startswith("available=")), "")
    has4 = all(k in avail for k in ("lxr", "zgc", "greentea", "datas"))
    ok = proc["returncode"] == 0 and default_line == "default_gc=lxr" and has4
    return {
        "name": "default_gc",
        "status": "PASS" if ok else "FAIL",
        "returncode": proc["returncode"],
        "elapsed": round(proc["elapsed"], 2),
        "detail": f"{default_line or '(no default_gc line)'}; {avail or '(no available line)'}",
        "stdout_tail": lines[-8:],
    }


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Round 4 stage1 module unit-test runner (52 new modules, pure X)",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--json", default=None, metavar="OUT", help="write a machine-readable JSON report to OUT")
    parser.add_argument("--filter", action="append", default=[], metavar="GROUP",
                        help="run only the listed groups (repeatable): ir, backend, xrt_gc, coverage, default_gc")
    parser.add_argument("--x-bin", default=None, metavar="PATH", help="compiler binary to use (overrides X_BIN)")
    parser.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT,
                        help=f"per-process timeout in seconds (default {DEFAULT_TIMEOUT})")
    parser.add_argument("--list", action="store_true", help="list the test groups and the 52 modules, then exit")
    parser.add_argument("--coverage-only", action="store_true", help="run only the static coverage audit")
    args = parser.parse_args(argv)

    if args.list:
        print("groups:")
        for group in ("ir", "backend", "xrt_gc"):
            print(f"  {group}: {TEST_FILES[group]} ({len(R4_MODULE_GROUPS[group])} modules)")
            for mod in R4_MODULE_GROUPS[group]:
                print(f"    - {mod}")
        print(f"total modules: {len(all_r4_modules())}")
        return 0

    if args.x_bin:
        os.environ["X_BIN"] = str(pathlib.Path(args.x_bin).resolve())

    known = ["ir", "backend", "xrt_gc", "coverage", "default_gc"]
    selected = [g.strip() for g in args.filter if g.strip()] or list(known)
    for group in selected:
        if group not in known:
            parser.error(f"unknown group: {group} (known: {', '.join(known)})")
    if args.coverage_only:
        selected = ["coverage"]

    started = time.perf_counter()
    print("=== X stage1 Round 4 module unit tests (52 modules) ===")
    print(f"root: {ROOT}")
    print(f"groups: {', '.join(selected)}")
    print("")

    rows: list[dict[str, Any]] = []
    report: dict[str, Any] = {
        "tool": "compiler/stage1/tests/run_stage1_modules_test.py",
        "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "root": str(ROOT),
        "groups": selected,
        "rows": [],
        "modules": [],
    }

    # Static coverage audit first (cheap, no compiler needed).
    coverage: dict[str, Any] | None = None
    coverage = audit_coverage()
    report["coverage"] = {
        "total": coverage["total"],
        "covered": coverage["covered"],
        "problems": coverage["problems"],
    }
    report["modules"] = coverage["modules"]
    if "coverage" in selected:
        status = "PASS" if not coverage["problems"] else "FAIL"
        rows.append({"group": "coverage", "status": status,
                     "detail": f"{coverage['covered']}/{coverage['total']} modules imported + called",
                     "problems": coverage["problems"]})
        print(f"[{status}] coverage: {coverage['covered']}/{coverage['total']} modules imported + called", flush=True)

    x: pathlib.Path | None = None
    run_groups = [g for g in selected if g in ("ir", "backend", "xrt_gc", "default_gc")]
    if run_groups:
        x = find_compiler()
        print(f"compiler: {x}")
        print(f"X_STDLIB: {SRC}")
        print("")

    for group in run_groups:
        if group == "default_gc":
            row = run_default_gc_check(x, args.timeout)
            rows.append(row)
            print(f"[{row['status']}] default_gc: {row['detail']}", flush=True)
            continue
        row = run_test_file(x, group, args.timeout)
        rows.append(row)
        print(f"[{row['status']}] {row['file']} ({row['elapsed']}s): {row['detail']}", flush=True)

    for row in rows:
        if row.get("group") == "coverage" and row["status"] == "FAIL":
            print("coverage problems:")
            for problem in row["problems"]:
                print("  - " + problem)

    elapsed = round(time.perf_counter() - started, 2)
    passed = sum(1 for r in rows if r["status"] == "PASS")
    failed = sum(1 for r in rows if r["status"] == "FAIL")
    skipped = sum(1 for r in rows if r["status"] == "SKIP")
    print("")
    print("=== summary ===")
    print(f"checks: {len(rows)} total, {passed} PASS, {failed} FAIL, {skipped} SKIP  ({elapsed}s)")
    if coverage is not None:
        print(f"module coverage: {coverage['covered']}/{coverage['total']} (imported + module-qualified call)")
    result = "PASS" if failed == 0 else "FAIL"
    print(f"RESULT: {result}")

    report.update({
        "counts": {"PASS": passed, "FAIL": failed, "SKIP": skipped, "total": len(rows)},
        "rows": rows,
        "elapsed_seconds": elapsed,
        "status": result,
    })
    if args.json:
        pathlib.Path(args.json).write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        print(f"JSON written to {args.json}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
