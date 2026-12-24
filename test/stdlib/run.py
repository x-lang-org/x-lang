#!/usr/bin/env python3
"""Run X standard library tests with the in-tree compiler.

Usage (from anywhere):
    python -I test/stdlib/run.py

The X compiler binary can be overridden with X_BIN.  Each *_test.x file is
compiled and run from the repository root; tests use the stdlib/testing module
and fail through the runtime error path (non-zero process status).
"""

import os
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]


def find_compiler() -> pathlib.Path:
    env = os.environ.get("X_BIN")
    if env:
        return pathlib.Path(env)
    candidates = [
        ROOT / "compiler" / "_build" / "default" / "bin" / "x.exe",
        ROOT / "compiler" / "_build" / "default" / "bin" / "x",
    ]
    for candidate in candidates:
        if candidate.exists():
            return candidate
    raise SystemExit("cannot find X compiler; build compiler/ or set X_BIN")


def main() -> int:
    compiler = find_compiler()
    tests = sorted((ROOT / "test" / "stdlib").glob("*_test.x"))
    if not tests:
        print("no standard library tests found")
        return 1
    failed = []
    for test in tests:
        result = subprocess.run(
            [str(compiler), "run", str(test)],
            cwd=str(ROOT),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if result.returncode == 0:
            print("PASS", test.name)
        else:
            failed.append(test.name)
            print("FAIL", test.name)
            if result.stdout:
                print(result.stdout.rstrip())
            if result.stderr:
                print(result.stderr.rstrip())
    print(f"{len(tests) - len(failed)}/{len(tests)} standard library tests passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
