#!/usr/bin/env python3
"""Run the complete X toolchain coverage audit pipeline.

Usage:
    python -I compiler/tools/toolchain_coverage/run_all.py
    python -I compiler/tools/toolchain_coverage/run_all.py --skip-inventory

Steps (each as a separate ``python -I`` subprocess with a timeout):
  inventory_c.py, inventory_go.py, inventory_zig.py, inventory_rust.py
  gen_tables.py
  verify_tables.py
  core_loop_audit.py
Exit status 0 only when every step succeeds.
"""

from __future__ import annotations

import argparse
import pathlib
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
STEPS = [
    ("inventory_c.py", False),
    ("inventory_go.py", False),
    ("inventory_zig.py", False),
    ("inventory_rust.py", False),
    ("gen_tables.py", True),
    ("verify_tables.py", True),
    ("core_loop_audit.py", True),
]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skip-inventory", action="store_true", help="reuse existing data/*_inventory.json")
    parser.add_argument("--timeout", type=int, default=600)
    args = parser.parse_args()

    failed = 0
    for script, always in STEPS:
        if args.skip_inventory and not always:
            print(f"[SKIP] {script}")
            continue
        cmd = [sys.executable, "-I", str(HERE / script)]
        try:
            proc = subprocess.run(
                cmd,
                cwd=str(ROOT),
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=args.timeout,
            )
        except subprocess.TimeoutExpired:
            print(f"[TIMEOUT] {script} after {args.timeout}s")
            failed += 1
            break
        output = proc.stdout or ""
        if proc.returncode != 0:
            print(f"[FAIL] {script} (exit {proc.returncode})")
            tail = "\n".join(output.splitlines()[-30:])
            if tail:
                print(tail)
            failed += 1
            break
        summary = ""
        for line in output.splitlines():
            if line.strip():
                summary = line.strip()
        print(f"[PASS] {script}: {summary[:160]}")
    if failed:
        print("RESULT: FAIL")
        return 1
    print("RESULT: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
