#!/usr/bin/env python3
"""Standard-library test driver for xllvm.

For every ``<name>_test.x`` in this directory:

1. compile it with the xllvm driver (which loads ``import std.<pkg>`` from
   ``library/stdlib`` through ``xllvm_manifest.txt``),
2. run it with no arguments and empty stdin,
3. compare stdout byte-for-byte with ``<name>_test.expected``.

Exit status is 0 only when every test compiles, runs with status 0, and
prints exactly the expected bytes.  Print a unified diff for each mismatch.

Usage:
    python xllvm/tests/stdlib/run_stdlib.py [name ...]
"""
from __future__ import annotations

import difflib
import pathlib
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
XLLVM_DIR = HERE.parent.parent
EXE = ".exe" if sys.platform == "win32" else ""
XLLVM = XLLVM_DIR / "bazel-bin" / f"xllvm{EXE}"

# Test programs print non-ASCII (UTF-8); do not let the console code page
# decide whether diffs can be shown.
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")


def needs_extra_link(name: str) -> bool:
    """Packages whose host calls live outside the default C runtime.

    Winsock is the only one: Go links ws2_32 explicitly too.  The driver's
    ``--cc`` overrides the whole link command, so the default driver is
    repeated verbatim and ``-lws2_32`` appended.
    """
    return name.startswith(("net_", "socket_"))


def run_one(source: pathlib.Path, expected: pathlib.Path, work: pathlib.Path) -> bool:
    name = source.name
    exe = work / (source.stem + EXE)
    link: list[str] = []
    if needs_extra_link(name):
        link = ["--cc", "zig cc -O2 -ffp-contract=off -lws2_32"]
    try:
        c = subprocess.run([str(XLLVM), "compile", str(source), "-o", str(exe), *link],
                           capture_output=True, text=True, encoding="utf-8",
                           errors="replace", timeout=300)
    except subprocess.TimeoutExpired:
        print(f"FAIL {name}: compile timed out after 300s")
        return False
    if c.returncode != 0:
        print(f"FAIL {name}: compile\n{c.stdout[-1200:]}{c.stderr[-1200:]}")
        return False
    try:
        r = subprocess.run([str(exe)], input="", capture_output=True, text=True,
                           encoding="utf-8", errors="replace", timeout=60)
    except subprocess.TimeoutExpired:
        print(f"FAIL {name}: timed out after 60s (the program did not terminate)")
        return False
    if r.returncode != 0:
        print(f"FAIL {name}: exit {r.returncode}\n{r.stderr[-800:]}")
        return False
    want = expected.read_text(encoding="utf-8")
    if r.stdout != want:
        diff = "".join(difflib.unified_diff(
            want.splitlines(keepends=True), r.stdout.splitlines(keepends=True),
            fromfile=expected.name, tofile="stdout"))
        print(f"FAIL {name}: output mismatch\n{diff}")
        return False
    print(f"ok   {name}")
    return True

def main(argv: list[str]) -> int:
    if not XLLVM.exists():
        print(f"error: {XLLVM} not found; build with: cd xllvm && bazel build //:xllvm",
              file=sys.stderr)
        return 2
    sources = sorted(HERE.glob("*_test.x"))
    if argv:
        wanted = set(argv)
        sources = [s for s in sources if s.stem in wanted or s.name in wanted]
    if not sources:
        print("error: no matching *_test.x files", file=sys.stderr)
        return 2
    failures = 0
    with tempfile.TemporaryDirectory(prefix="xllvm-stdlib-") as td:
        work = pathlib.Path(td)
        for source in sources:
            expected = source.with_name(source.stem + ".expected")
            if not expected.exists():
                print(f"FAIL {source.name}: missing {expected.name}")
                failures += 1
                continue
            if not run_one(source, expected, work):
                failures += 1
    if failures:
        print(f"\n{failures} stdlib test(s) failed", file=sys.stderr)
        return 1
    print(f"\nall {len(sources)} stdlib test(s) passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
