#!/usr/bin/env python3
"""Run every tests/benchmarks_game/*.toml program through xllvm.

Each TOML carries the full X `source`, an optional `stdin` fixture and the
`[expect]` block (`exit_code`, `[expect.runtime].output_contains`). The
runner compiles the source with the xllvm driver, feeds stdin, then checks
the exit code and every expected output substring.
"""
from __future__ import annotations

import pathlib
import shutil
import subprocess
import sys
import tomllib

ROOT = pathlib.Path(__file__).resolve().parents[2]
TOML_DIR = ROOT / "tests" / "benchmarks_game"
WORK = pathlib.Path(__file__).resolve().parent / "bg"
XLLVM = pathlib.Path(__file__).resolve().parents[1] / "bazel-bin" / (
    "xllvm.exe" if sys.platform == "win32" else "xllvm")
EXE = ".exe" if sys.platform == "win32" else ""


def main() -> int:
    if WORK.exists():
        shutil.rmtree(WORK)
    WORK.mkdir(parents=True)

    tomls = sorted(TOML_DIR.glob("*.toml"))
    fails = 0
    for toml_path in tomls:
        data = tomllib.loads(toml_path.read_text(encoding="utf-8"))
        name = data.get("name", toml_path.stem)
        expect = data.get("expect", {})
        src = WORK / f"{toml_path.stem}.x"
        src.write_text(data["source"], encoding="utf-8")
        exe = WORK / f"{toml_path.stem}{EXE}"

        c = subprocess.run([str(XLLVM), "compile", str(src), "-o", str(exe)],
                           capture_output=True, text=True)
        if c.returncode != 0:
            if not expect.get("compile", True):
                print(f"ok   {name}: compile-fail as expected")
                continue
            print(f"FAIL {name}: compile\n{c.stderr[-800:]}")
            fails += 1
            continue
        if not expect.get("compile", True):
            print(f"FAIL {name}: compiled but a compile error was expected")
            fails += 1
            continue

        want_rc = expect.get("exit_code", 0)
        want_substr = expect.get("runtime", {}).get("output_contains", [])
        stdin_text = data.get("stdin")
        r = subprocess.run([str(exe)], input=stdin_text,
                           capture_output=True, text=True, timeout=600)
        ok = True
        if r.returncode != want_rc:
            print(f"FAIL {name}: exit {r.returncode} != {want_rc}")
            ok = False
        for needle in want_substr:
            if needle not in r.stdout:
                print(f"FAIL {name}: missing output {needle!r}")
                ok = False
        if ok:
            print(f"ok   {name}")
        else:
            if r.stderr:
                print(f"  stderr: {r.stderr[-400:]}")
            fails += 1

    print(f"\n{len(tomls) - fails} passed, {fails} failed")
    return 1 if fails else 0


if __name__ == "__main__":
    raise SystemExit(main())
