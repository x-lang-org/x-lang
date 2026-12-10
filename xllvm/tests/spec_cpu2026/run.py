#!/usr/bin/env python3
"""SPEC CPU 2026 acceptance tests (requires a licensed SPEC tree).

This driver mirrors ``../npb/run.py``: every ``src/<benchmark>.x`` is
compiled with ``bazel-bin/xllvm``, run on the reference input, and its
validator-visible output is compared with the values SPEC's own validator
expects, recorded in ``expected/<benchmark>.txt``.

Neither the benchmark sources nor SPEC's expected answers can be shipped
here — both are covered by SPEC's license.  See ``README.md``.  With no
licensed data present this driver reports ``0 benchmarks`` and exits 0.

Expected-value file format (``expected/<benchmark>.txt``)::

    # comment
    line <regex>                     # must match somewhere in stdout
    # value "<label>" == <float> tol <rel>   (quotes optional for one-word labels)
    value <label> == <float> tol <rel>
    value_int <label> == <int>
    exit <code>

``<label>`` may be quoted to contain spaces; the checker matches it on
stdout and takes the first number that follows.

``value`` looks for ``<name>`` followed by a number on stdout, e.g.
``value zeta == 8.5971775078648 tol 1e-12`` matches ``Zeta is 8.597...``.

Usage:
    python xllvm/tests/spec_cpu2026/run.py [--only 801.xz_s,854.graph500_s]
"""
from __future__ import annotations

import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
XLLVM = ROOT.parents[1] / "bazel-bin" / ("xllvm.exe" if sys.platform == "win32" else "xllvm")


def parse_expected(path: Path) -> tuple[list, list, list, int]:
    lines: list[str] = []
    values: list[tuple[str, float, float]] = []
    ints: list[tuple[str, int]] = []
    exit_code = 0
    for raw in path.read_text(encoding="utf-8").splitlines():
        s = raw.strip()
        if not s or s.startswith("#"):
            continue
        head, _, rest = s.partition(" ")
        if head == "line":
            lines.append(rest)
        elif head == "value":
            m = re.fullmatch(r'(?:"([^"]*)"|(\S+)) == (\S+) tol (\S+)', rest)
            if not m:
                raise SystemExit(f"{path}: bad value line: {s}")
            values.append((m.group(1) or m.group(2), float(m.group(3)), float(m.group(4))))
        elif head == "value_int":
            m = re.fullmatch(r'(?:"([^"]*)"|(\S+)) == (-?\d+)', rest)
            if not m:
                raise SystemExit(f"{path}: bad value_int line: {s}")
            ints.append((m.group(1) or m.group(2), int(m.group(3))))
        elif head == "exit":
            exit_code = int(rest)
        else:
            raise SystemExit(f"{path}: unknown directive {head!r}")
    return lines, values, ints, exit_code


def check(bench: str, out: str, expected: Path, fails: list) -> None:
    lines, values, ints, _ = parse_expected(expected)
    for pat in lines:
        if not re.search(pat, out):
            fails.append(f"{bench}: no line matching {pat!r}")
    for name, want, tol in values:
        m = re.search(rf"{re.escape(name)}\D{{0,40}}?([-+]?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)", out)
        if not m:
            fails.append(f"{bench}: no value for {name!r}")
            continue
        got = float(m.group(1))
        err = 0.0 if got == want else abs(got - want) / abs(want)
        if err > tol:
            fails.append(f"{bench}: {name} {got!r} != {want!r} (rel {err:.3g} > {tol:g})")
    for name, want in ints:
        m = re.search(rf"{re.escape(name)}\D{{0,40}}?(-?\d+)", out)
        if not m:
            fails.append(f"{bench}: no integer for {name!r}")
        elif int(m.group(1)) != want:
            fails.append(f"{bench}: {name} {m.group(1)} != {want}")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="", help="only these benchmarks (comma separated)")
    args = ap.parse_args()
    only = {x.strip() for x in args.only.split(",") if x.strip()} if args.only else None

    srcs = sorted((ROOT / "src").glob("*.x")) if (ROOT / "src").is_dir() else []
    if only is not None:
        srcs = [p for p in srcs if p.stem in only]
    if not srcs:
        print("0 benchmarks (no licensed SPEC CPU 2026 port present; see README.md)")
        return 0
    if not XLLVM.exists():
        print(f"error: {XLLVM} not found; build with: cd xllvm && bazel build //:xllvm",
              file=sys.stderr)
        return 2

    passed = failed = 0
    with tempfile.TemporaryDirectory(prefix="spec26-") as tmp:
        tmpdir = Path(tmp)
        for src in srcs:
            name = src.stem
            expected = ROOT / "expected" / f"{name}.txt"
            if not expected.is_file():
                print(f"FAIL {name}: missing expected/{name}.txt")
                failed += 1
                continue
            exe = tmpdir / (name + (".exe" if sys.platform == "win32" else ""))
            comp = subprocess.run([str(XLLVM), "compile", str(src), "-o", str(exe)],
                                  capture_output=True, text=True)
            if comp.returncode != 0:
                print(f"FAIL {name}: compile error")
                print((comp.stdout + comp.stderr)[-2000:])
                failed += 1
                continue
            run = subprocess.run([str(exe)], capture_output=True, text=True, timeout=3600)
            out = run.stdout + run.stderr
            fails: list = []
            want_exit = parse_expected(expected)[3]
            if run.returncode != want_exit:
                fails.append(f"exit {run.returncode} != {want_exit}")
            check(name, out, expected, fails)
            if fails:
                print(f"FAIL {name}: " + "; ".join(fails))
                failed += 1
            else:
                print(f"PASS {name}")
                passed += 1

    print(f"\n{passed} passed, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
