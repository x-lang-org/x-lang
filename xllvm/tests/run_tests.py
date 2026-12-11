#!/usr/bin/env python3
"""xllvm test driver.

Runs, in order:

1. frontend/codegen regression programs (tests/t_*.x) with expected stdout,
2. the Benchmarks Game checks (tests/run_benchmarks.py),
3. the full tests/benchmarks_game TOML suite
   (tests/run_benchmarks_game.py: all 10 programs, stdout substrings),
4. the voxel TOML smoke tests (tests/run_voxel_toml.py),
5. the NAS NPB class S kernels (tests/npb/run.py), verified against
   the official NPB 3.3.1 reference RMS norms,
6. the LangArena tasks (tests/langarena/run.py),
7. the Project Euler problems (tests/euler/run.py),
8. the SPEC CPU 2026 driver (tests/spec_cpu2026/run.py), which reports
   "0 benchmarks" until a licensed SPEC tree has been ported (see that
   directory's README for the licensing terms).

The full 28-kernel voxel checksum suite (checksums compared with the C and
Zig references) is driven from the suite itself:

    python tests/benchmarks_voxel/bench.py --xllvm-only --scale smoke
"""
from __future__ import annotations

import pathlib
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
XLLVM_DIR = HERE.parent
EXE = ".exe" if sys.platform == "win32" else ""
XLLVM = XLLVM_DIR / "bazel-bin" / f"xllvm{EXE}"

# Sources whose stdout is fixed by the language/runtime ABI.
CASES: dict[str, str] = {
    "t_hex.x": "117901063\n7\n",
    "t_mix.x": "1\n-4658895280553007687\n"
               "-4658895221043754982\n6238072750845405662\n6238072747940578789\n",
    "t_rng.x": "0\n6238072747940578789\n6873671191729682568\n"
               "6506989335521479861\n0.54110711812973022\n",
    "t_ifret.x": "6\n6\n4\n-9\n",
    "t_parse_int.x": "123\n49\n50\n51\n1\n",
    "t_field.x": "2\n",
    "t_array.x": "17\n16\n1.25\n2.5\nfirst\nthird\n",
    "t_text.x": "abcd\nright\nleft\nab\ncd\n\n\n\ntrue\nfalse\nfalse\ntrue\n",
    "t_map.x": "-1\n-1\n11\n22\n38\n22\n",
    "t_pi.x": "\n\n3\n314159265358979323846264338327950288419716939937510"
              "5820974944592307816406286208998628034825342117067\n",
    "t_process.x": "2\n\nargument with spaces\n\n",
    "t_input.x": "3\n0\n150\n-1\n2.5\n",
    "t_format.x": "-9223372036854775808\n1.25\ntrue\n4294967295\n1.250\n1.250000\n",
    "t_regex.x": "6\n2\n1\nXYXYXY\nbb\n\n",
    "t_clock.x": "true\ntrue\n",
    "t_task.x": "0\n2\n2\n4\n4\n5\n",
    "t_node.x": "0\n1\n3\n",
}


def run_case(name: str, expected: str, work: pathlib.Path) -> bool:
    exe = work / (name.removesuffix(".x") + EXE)
    c = subprocess.run([str(XLLVM), "compile", str(HERE / name), "-o", str(exe)],
                       capture_output=True, text=True)
    if c.returncode != 0:
        print(f"FAIL {name}: compile\n{c.stderr[-800:]}")
        return False
    args = ["argument with spaces"] if name == "t_process.x" else []
    stdin = "abc\r\n\n" + ("x" * 150) if name == "t_input.x" else None
    r = subprocess.run([str(exe), *args], input=stdin, capture_output=True, text=True, timeout=300)
    if r.returncode != 0:
        print(f"FAIL {name}: exit {r.returncode}")
        return False
    if r.stdout != expected:
        print(f"FAIL {name}: stdout {r.stdout!r} != {expected!r}")
        return False
    print(f"ok   {name}")
    return True


def run_library_case(work: pathlib.Path) -> bool:
    source = work / "library.x"
    source.write_text(
        "function helper() -> integer { 42 }\n"
        "function libx_probe() -> integer { helper() }\n",
        encoding="utf-8",
    )
    ir = work / "library.ll"
    result = subprocess.run(
        [str(XLLVM), "compile", str(source), "--emit-library",
         "--library-export", "libx_probe", "-o", str(work / "library")],
        capture_output=True, text=True, timeout=60,
    )
    if result.returncode != 0:
        print(f"FAIL library IR: {result.stderr}")
        return False
    llvm = ir.read_text(encoding="utf-8")
    if "define i64 @libx_probe(" not in llvm or "define internal i64 @helper(" not in llvm or any(
        name in llvm for name in ("@main(", "@x_top_level_init(", "@x_runtime_init(")
    ):
        print("FAIL library IR: unexpected symbols")
        return False
    print("ok   library IR")
    return True


def run_suite(script: str, *args: str) -> bool:
    r = subprocess.run([sys.executable, str(HERE / script), *args],
                       capture_output=True, text=True, timeout=3600)
    ok = r.returncode == 0
    print(("ok   " if ok else "FAIL ") + script)
    if not ok:
        print((r.stdout + r.stderr)[-1500:])
    return ok


def main() -> int:
    if not XLLVM.exists():
        print(f"error: {XLLVM} not found; build with: cd xllvm && bazel build //:xllvm",
              file=sys.stderr)
        return 2
    failures = 0
    with tempfile.TemporaryDirectory(prefix="xllvm-tests-") as td:
        work = pathlib.Path(td)
        if not run_library_case(work):
            failures += 1
        for name, expected in CASES.items():
            if not run_case(name, expected, work):
                failures += 1
    if not run_suite("run_benchmarks.py"):
        failures += 1
    if not run_suite("run_benchmarks_game.py"):
        failures += 1
    if not run_suite("run_voxel_toml.py"):
        failures += 1
    if not run_suite("npb/run.py"):
        failures += 1
    if not run_suite("langarena/run.py"):
        failures += 1
    if not run_suite("euler/run.py"):
        failures += 1
    if not run_suite("spec_cpu2026/run.py"):
        failures += 1
    if failures:
        print(f"\n{failures} test group(s) failed", file=sys.stderr)
        return 1
    print("\nall xllvm test groups passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
