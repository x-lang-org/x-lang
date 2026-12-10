#!/usr/bin/env python3
"""Project Euler acceptance tests for the xllvm compiler.

Each program in src/pNNN.x prints the answer to problem NNN; this runner
compiles it, runs it, and compares the output with the official answer
from projecteuler.net.

Usage:
    python xllvm/tests/euler/run.py [--only 1,2,3]
"""
import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
XLLVM = ROOT.parents[1] / "bazel-bin" / ("xllvm.exe" if sys.platform == "win32" else "xllvm")

# Official Project Euler answers (projecteuler.net).
ANSWERS = {
    1: 233168,
    2: 4613732,
    3: 6857,
    4: 906609,
    5: 232792560,
    6: 25164150,
    7: 104743,
    8: 23514624000,
    9: 31875000,
    10: 142913828922,
    11: 70600674,
    12: 76576500,
    13: 5537376230,
    14: 837799,
    15: 137846528820,
    16: 1366,
    17: 21124,
    18: 1074,
    19: 171,
    20: 648,
}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="", help="only these problem numbers (comma separated)")
    args = ap.parse_args()
    only = {int(x) for x in args.only.split(",") if x.strip()} if args.only else None

    passed = failed = 0
    with tempfile.TemporaryDirectory(prefix="euler-") as tmp:
        tmpdir = Path(tmp)
        for num in sorted(ANSWERS):
            if only is not None and num not in only:
                continue
            src = ROOT / "src" / f"p{num:03d}.x"
            exe = tmpdir / f"p{num:03d}.exe"
            c = subprocess.run(
                [str(XLLVM), "compile", str(src), "-o", str(exe)],
                capture_output=True, text=True,
            )
            if c.returncode != 0:
                print(f"FAIL p{num:03d}: compile error")
                print("  " + "\n  ".join(c.stderr.strip().splitlines()[-6:]))
                failed += 1
                continue
            r = subprocess.run([str(exe)], capture_output=True, text=True)
            actual = r.stdout.strip()
            want = str(ANSWERS[num])
            if r.returncode == 0 and actual == want:
                print(f"ok   p{num:03d}: {actual}")
                passed += 1
            else:
                print(f"FAIL p{num:03d}: got {actual!r} want {want} (exit {r.returncode})")
                if r.stderr.strip():
                    print("  " + r.stderr.strip().splitlines()[-1])
                failed += 1

    print(f"{passed} passed, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
