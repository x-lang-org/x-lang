#!/usr/bin/env python3
"""Run X language feature tests with the in-tree compiler.

Usage (from anywhere):
    python -I test/language/run.py

Positive tests are test/language/*_test.x and are compared against the
matching .out file.  Negative tests live in test/language/negative/ and are
expected to fail; their file name is mapped to the error text that must appear
on stderr.
"""

import os
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
HERE = pathlib.Path(__file__).resolve().parent

NEGATIVE = {
    "send_only_receive.x": "cannot receive from a send-only",
    "receive_only_send.x": "cannot send on a receive-only",
    "unhandled_throw.x": "unhandled throw",
}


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


def run_one(compiler: pathlib.Path, source: pathlib.Path):
    try:
        return subprocess.run(
            [str(compiler), "run", str(source)],
            cwd=str(ROOT),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=60,
        )
    except subprocess.TimeoutExpired:
        return None


def main() -> int:
    compiler = find_compiler()
    tests = sorted(HERE.glob("*_test.x"))
    if not tests:
        print("no language tests found")
        return 1
    failed = []
    passed = 0
    for test in tests:
        out_path = test.with_suffix(".out")
        expected = out_path.read_text(encoding="utf-8")
        result = run_one(compiler, test)
        if result is None:
            failed.append(test.name)
            print("FAIL", test.name, "(timed out)")
            continue
        actual = result.stdout.replace("\r\n", "\n")
        if result.returncode == 0 and actual == expected:
            passed += 1
            print("PASS", test.name)
        else:
            failed.append(test.name)
            print("FAIL", test.name, f"(exit {result.returncode})")
            if actual != expected:
                print("expected:\n" + expected + "actual:\n" + actual)
            if result.stderr:
                print(result.stderr.rstrip())
    negative_dir = HERE / "negative"
    for name, needle in sorted(NEGATIVE.items()):
        source = negative_dir / name
        result = run_one(compiler, source)
        if result is None:
            failed.append("negative/" + name)
            print("FAIL negative/" + name, "(timed out)")
            continue
        combined = result.stdout + "\n" + result.stderr
        if result.returncode != 0 and needle in combined:
            passed += 1
            print("PASS negative/" + name)
        else:
            failed.append("negative/" + name)
            print("FAIL negative/" + name, f"(exit {result.returncode})")
            print(combined.rstrip())
    total = len(tests) + len(NEGATIVE)
    print(f"{passed}/{total} language tests passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
