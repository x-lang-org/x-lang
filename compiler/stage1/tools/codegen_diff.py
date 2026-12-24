#!/usr/bin/env python3
"""Differential test: stage1 X codegen vs stage0 OCaml codegen.

Usage (from anywhere):
    python -I compiler/stage1/tools/codegen_diff.py
    python -I compiler/stage1/tools/codegen_diff.py --no-compile
    python -I compiler/stage1/tools/codegen_diff.py --driver <prebuilt-driver.exe>

What it does:

1. Builds compiler/stage1/tests/codegen_fixture_diff.x with the stage0
   compiler in module mode (X_STDLIB=compiler/stage1/src), producing a driver
   that runs the full stage1 pipeline (parse -> stdlib load -> interface check
   -> lower -> codegen) on one source file.
2. For every positive fixture in
   compiler/tests/lower_codegen/fixtures/positive/*.x:
     * emits C with stage0 (`x build <fixture> --emit-c <out>`);
     * emits C with the stage1 driver;
     * requires the two translation units to be byte-identical (this also
       checks the embedded runtime and Unicode payload injection);
     * compiles the stage1-emitted C with the same C compiler settings the
       stage0 compiler uses and runs it, requiring exit code 0 and stdout
       identical to the fixture's `.out` file (unless --no-compile).
3. Prints a summary and exits 0 only when every check passes.

Set X_BIN to point at another stage0 compiler.  The stage1 driver build takes
about a minute because the generated C contains the embedded runtime tables;
the fixture loop itself is fast.
"""

from __future__ import annotations

import argparse
import os
import pathlib
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
STAGE1 = HERE.parent
ROOT = STAGE1.parents[1]
SRC = STAGE1 / "src"
TESTS = STAGE1 / "tests"
DRIVER_SRC = TESTS / "codegen_fixture_diff.x"
FIXTURES = ROOT / "compiler" / "tests" / "lower_codegen" / "fixtures" / "positive"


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
    raise SystemExit("cannot find X compiler; build compiler/ or set X_BIN")


def run_cmd(argv, *, cwd=ROOT, env=None, timeout=300):
    try:
        return subprocess.run(
            [str(a) for a in argv],
            cwd=str(cwd),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=timeout,
        )
    except subprocess.TimeoutExpired as exc:
        raise SystemExit(f"timeout after {timeout}s: {argv[0]}") from exc


def tail(data: bytes, limit: int = 1200) -> str:
    text = data.decode("utf-8", errors="replace").replace("\r\n", "\n")
    return text[-limit:]


def build_driver(xbin: pathlib.Path, tmp: pathlib.Path) -> pathlib.Path:
    exe = tmp / ("codegen_fixture_diff" + (".exe" if os.name == "nt" else ""))
    c_file = tmp / "codegen_fixture_diff.c"
    env = dict(os.environ)
    env["X_STDLIB"] = str(SRC)
    proc = run_cmd(
        [xbin, "build", DRIVER_SRC, "--emit-c", c_file, "-o", exe],
        env=env,
        timeout=600,
    )
    if proc.returncode != 0 or not exe.exists():
        raise SystemExit(
            f"failed to build stage1 codegen driver (rc={proc.returncode}):\n"
            + tail(proc.stdout + proc.stderr)
        )
    return exe


def cc_command(c_file: pathlib.Path, exe: pathlib.Path) -> list[str]:
    env = os.environ
    cc = env.get("X_CC", "").strip()
    if not cc:
        cc = "zig cc" if os.name == "nt" else "cc"
    cflags = env.get("X_CFLAGS", "")
    tokens = [t for t in cc.split(" ") if t]
    if not tokens:
        tokens = ["cc"]
    if os.name == "nt":
        libs = [
            "-lm", "-lws2_32", "-lbcrypt", "-ladvapi32", "-ldbghelp",
            "-liphlpapi", "-ldnsapi", "-lcrypt32",
        ]
    else:
        libs = ["-lm", "-lpthread"]
    return (
        tokens
        + ["-std=c23", "-O3", "-ffp-contract=off"]
        + [t for t in cflags.split(" ") if t]
        + [str(c_file), "-o", str(exe)]
        + libs
    )


def first_diff(a: bytes, b: bytes) -> str:
    limit = min(len(a), len(b))
    index = next((i for i in range(limit) if a[i] != b[i]), limit)
    if index == limit and len(a) == len(b):
        return "identical"
    la = a[:index].count(b"\n") + 1
    start = max(0, index - 80)
    return (
        f"first mismatch at byte {index} (line {la}): "
        f"stage0={a[start:index + 80]!r} stage1={b[start:index + 80]!r}"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--no-compile", action="store_true",
                        help="skip compiling and running the stage1-emitted C")
    parser.add_argument("--driver", default="",
                        help="use an existing prebuilt codegen_fixture_diff executable")
    parser.add_argument("--fixtures", default="",
                        help="comma-separated fixture basenames to test (default: all)")
    args = parser.parse_args()

    xbin = find_compiler()
    if not DRIVER_SRC.exists():
        raise SystemExit(f"missing driver source: {DRIVER_SRC}")
    fixtures = sorted(FIXTURES.glob("*.x"))
    if args.fixtures:
        wanted = {name.strip() for name in args.fixtures.split(",") if name.strip()}
        fixtures = [f for f in fixtures if f.stem in wanted]
    if not fixtures:
        raise SystemExit(f"no fixtures found under {FIXTURES}")

    with tempfile.TemporaryDirectory(prefix="x-codegen-diff-") as td:
        tmp = pathlib.Path(td)
        if args.driver:
            driver = pathlib.Path(args.driver)
            if not driver.exists():
                raise SystemExit(f"--driver does not exist: {driver}")
        else:
            print("building stage1 codegen driver (takes about a minute)...", flush=True)
            driver = build_driver(xbin, tmp)

        stage1_env = dict(os.environ)
        stage1_env.pop("X_STDLIB", None)

        failures = 0
        for fixture in fixtures:
            name = fixture.stem
            print(f"[{name}]", flush=True)
            stage0_c = tmp / f"{name}_stage0.c"
            stage1_c = tmp / f"{name}_stage1.c"
            stage0_exe = tmp / (f"{name}_stage0" + (".exe" if os.name == "nt" else ""))

            proc = run_cmd(
                [xbin, "build", fixture, "--emit-c", stage0_c, "-o", stage0_exe],
                timeout=300,
            )
            if proc.returncode != 0 or not stage0_c.exists():
                print(f"  FAIL stage0 emit-c rc={proc.returncode}: {tail(proc.stdout + proc.stderr)}")
                failures += 1
                continue

            proc = run_cmd(
                [driver, fixture, stage1_c],
                env=stage1_env,
                timeout=120,
            )
            if proc.returncode != 0 or not stage1_c.exists():
                print(f"  FAIL stage1 driver rc={proc.returncode}: {tail(proc.stdout + proc.stderr)}")
                failures += 1
                continue

            stage0_bytes = stage0_c.read_bytes()
            stage1_bytes = stage1_c.read_bytes()
            if stage0_bytes != stage1_bytes:
                print(f"  FAIL emit-c mismatch {first_diff(stage0_bytes, stage1_bytes)}")
                failures += 1
                continue
            print(f"  ok emit-c byte-identical ({len(stage0_bytes)} bytes)")

            if args.no_compile:
                continue

            exe = tmp / (f"{name}_stage1" + (".exe" if os.name == "nt" else ""))
            proc = run_cmd(cc_command(stage1_c, exe), timeout=300)
            if proc.returncode != 0 or not exe.exists():
                print(f"  FAIL compile stage1 C rc={proc.returncode}: {tail(proc.stdout + proc.stderr)}")
                failures += 1
                continue
            proc = run_cmd([exe], timeout=120)
            expected = fixture.with_suffix(".out").read_bytes()
            if proc.returncode != 0 or proc.stdout != expected:
                print(
                    f"  FAIL run stage1 exe rc={proc.returncode} "
                    f"stdout={proc.stdout[:200]!r} expected={expected[:200]!r} "
                    f"stderr={tail(proc.stderr, 400)!r}"
                )
                failures += 1
                continue
            print("  ok compiled C runs with expected stdout")

        print(f"summary: {len(fixtures) - failures}/{len(fixtures)} fixtures passed")
        return 0 if failures == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
