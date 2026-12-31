#!/usr/bin/env python3
"""Run X language feature tests with the in-tree compiler.

Usage (from anywhere):
    python -I test/language/run.py

Positive tests are test/language/*_test.x and are compared against the
matching .out file.  Negative tests live in test/language/negative/ and are
expected to fail; their file name is mapped to the error text that must appear
on stderr.

CLI behaviour cases cover the Round 4 compiler flags on the in-tree compiler:
`--debug` / `--release` (run output parity and the C compiler `-g` flag in a
build dry run) and `--gc=lxr|zgc|greentea|datas` (accepted by `run`/`build`,
unknown names and missing values rejected with exit 2, `--gc <name>` space
form, a `--gc=zgc` build that runs, and help text naming lxr as the default).

Round 5 additions verify the zero-C Stage 1 compiler (`X_CC=disabled_no_c`):
all positive language tests build and run under Stage 1 `--release` (LLVM)
and `closures_test.x` / `where_constraints_test.x` also under Stage 1
`--debug` (Native), each with stdout byte-identical to its `.out` reference.
When `X_STAGE1_BIN` is not set, a stage1 executable is built into a temporary
directory from `compiler/stage1/src/stage1_main.x` with the in-tree stage0
compiler's zero-C native backend.
"""

import os
import pathlib
import re
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
HERE = pathlib.Path(__file__).resolve().parent

STAGE1_SRC = ROOT / "compiler" / "stage1" / "src"
STAGE1_MAIN = STAGE1_SRC / "stage1_main.x"
STAGE1_RELEASE_STEMS = [
    "closures_test",
    "concurrency_test",
    "control_flow_test",
    "exceptions_test",
    "runtime_primitives_test",
    "where_constraints_test",
]
STAGE1_DEBUG_NATIVE_STEMS = ["closures_test", "where_constraints_test"]

NEGATIVE = {
    "send_only_receive.x": "cannot receive from a send-only",
    "receive_only_send.x": "cannot send on a receive-only",
    "unhandled_throw.x": "unhandled throw",
    # Round 4: `where` generic constraint diagnostics.
    "where_unknown_param.x": "not one of its type parameters",
    "where_duplicate.x": "more than one `where` constraint",
    "where_infer_bound.x": "no bound type",
    "where_bad_bound.x": "constraint bound must be",
    "where_conflict.x": "conflicting with",
    "where_call_violation.x": "does not satisfy `where T: integer`",
    "where_interface_violation.x": "does not satisfy `where T: Printable`",
    "where_record_violation.x": "does not satisfy `where T: integer`",
}

GC_KINDS = ["lxr", "zgc", "greentea", "datas"]
CLI_SOURCE = "control_flow_test.x"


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
            [str(compiler), "run", "--legacy-c", str(source)],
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


def run_cli(compiler: pathlib.Path, args, timeout=120):
    """Run the compiler with explicit CLI arguments (no implicit `run`)."""
    try:
        return subprocess.run(
            [str(compiler)] + [str(a) for a in args],
            cwd=str(ROOT),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
        )
    except subprocess.TimeoutExpired:
        return None


def _norm(text: str) -> str:
    return text.replace("\r\n", "\n").replace("\r", "\n")


def _combined(result) -> str:
    return _norm(result.stdout) + "\n" + _norm(result.stderr)


def cli_cases(compiler: pathlib.Path):
    """Yield (name, ok, detail) for each Round 4 CLI behaviour case."""
    source = HERE / CLI_SOURCE
    expected = _norm(source.with_suffix(".out").read_text(encoding="utf-8"))

    # ---- --debug / --release: run output parity -------------------------
    for flag in ("--debug", "--release"):
        result = run_cli(compiler, ["run", source, flag])
        if result is None:
            yield (f"cli/{flag.lstrip('-')}_run", False, "timed out")
        else:
            ok = result.returncode == 0 and _norm(result.stdout) == expected
            detail = "stdout matches" if ok else f"exit {result.returncode}: {_combined(result)[-200:]!r}"
            yield (f"cli/{flag.lstrip('-')}_run", ok, detail)

    # ---- --debug / --release: build dry-run C compiler argv ------------
    for flag, want_g in (("--debug", True), ("--release", False)):
        result = run_cli(compiler, ["build", source, "--legacy-c", flag, "-n"])
        if result is None:
            yield (f"cli/build_{flag.lstrip('-')}_dry_run", False, "timed out")
            continue
        text = _combined(result)
        has_g = re.search(r"(^|\s)-g(\s|$)", text) is not None
        ok = result.returncode == 0 and has_g == want_g
        detail = f"-g present={has_g}" if ok else f"exit {result.returncode} -g={has_g}: {text[-200:]!r}"
        yield (f"cli/build_{flag.lstrip('-')}_dry_run", ok, detail)

    # ---- --gc=<kind> on `x run`: accepted and runs the program ---------
    for kind in GC_KINDS:
        result = run_cli(compiler, ["run", source, f"--gc={kind}"])
        if result is None:
            yield (f"cli/gc_run_{kind}", False, "timed out")
        else:
            ok = result.returncode == 0 and _norm(result.stdout) == expected
            detail = "stdout matches" if ok else f"exit {result.returncode}: {_combined(result)[-200:]!r}"
            yield (f"cli/gc_run_{kind}", ok, detail)

    # ---- --gc <name> space form -----------------------------------------
    result = run_cli(compiler, ["run", source, "--gc", "lxr"])
    if result is None:
        yield ("cli/gc_run_space_form", False, "timed out")
    else:
        ok = result.returncode == 0 and _norm(result.stdout) == expected
        yield ("cli/gc_run_space_form", ok,
               "stdout matches" if ok else f"exit {result.returncode}: {_combined(result)[-200:]!r}")

    # ---- invalid --gc values rejected with exit 2 -----------------------
    result = run_cli(compiler, ["run", source, "--gc=bogus"])
    if result is None:
        yield ("cli/gc_run_unknown_rejected", False, "timed out")
    else:
        text = _combined(result)
        ok = result.returncode == 2 and "invalid --gc value `bogus`" in text
        yield ("cli/gc_run_unknown_rejected", ok,
               f"exit {result.returncode}" if ok else f"exit {result.returncode}: {text[-200:]!r}")

    result = run_cli(compiler, ["run", source, "--gc"])
    if result is None:
        yield ("cli/gc_run_missing_value", False, "timed out")
    else:
        text = _combined(result)
        ok = result.returncode == 2 and "requires a value" in text
        yield ("cli/gc_run_missing_value", ok,
               f"exit {result.returncode}" if ok else f"exit {result.returncode}: {text[-200:]!r}")

    result = run_cli(compiler, ["build", source, "--gc=bogus"])
    if result is None:
        yield ("cli/gc_build_unknown_rejected", False, "timed out")
    else:
        text = _combined(result)
        ok = result.returncode == 2 and "invalid --gc value `bogus`" in text
        yield ("cli/gc_build_unknown_rejected", ok,
               f"exit {result.returncode}" if ok else f"exit {result.returncode}: {text[-200:]!r}")

    # ---- build with --gc=zgc and execute the produced binary ------------
    with tempfile.TemporaryDirectory(prefix="x_lang_gc_") as td:
        exe = pathlib.Path(td) / ("gc_zgc.exe" if os.name == "nt" else "gc_zgc")
        build = run_cli(compiler, ["build", source, "--gc=zgc", "-o", exe])
        if build is None:
            yield ("cli/gc_build_zgc_runs", False, "timed out")
        elif build.returncode != 0 or not exe.exists():
            yield ("cli/gc_build_zgc_runs", False,
                   f"build exit {build.returncode}: {_combined(build)[-200:]!r}")
        else:
            try:
                run = subprocess.run(
                    [str(exe)], cwd=str(td),
                    stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                    text=True, encoding="utf-8", errors="replace", timeout=60,
                )
            except subprocess.TimeoutExpired:
                yield ("cli/gc_build_zgc_runs", False, "binary timed out")
            else:
                ok = run.returncode == 0 and _norm(run.stdout) == expected
                yield ("cli/gc_build_zgc_runs", ok,
                       "built binary stdout matches" if ok else
                       f"exit {run.returncode}: {(run.stdout + run.stderr)[-200:]!r}")

    # ---- help text: lxr documented as the default GC ---------------------
    help_ok = True
    help_detail = []
    for args in (["run", "--help"], ["build", "--help"]):
        result = run_cli(compiler, args)
        text = _combined(result) if result is not None else ""
        ok = result is not None and result.returncode == 0 and "lxr (default)" in text \
            and "--gc" in text and "--debug" in text and "--release" in text
        help_ok = help_ok and ok
        help_detail.append(f"{' '.join(args)}={'ok' if ok else 'missing'}")
    yield ("cli/help_default_gc_lxr", help_ok, ", ".join(help_detail))


def _stage1_env(tmp: pathlib.Path) -> dict:
    env = dict(os.environ)
    env["X_STDLIB"] = str(ROOT / "stdlib")
    env["X_CC"] = "disabled_no_c_allowed"
    env["X_CACHE"] = str(tmp / "xcache")
    return env


def _stage1_zero_c_env(tmp: pathlib.Path) -> dict:
    env = _stage1_env(tmp)
    env["X_STDLIB"] = str(STAGE1_SRC)
    return env


def find_or_build_stage1(compiler: pathlib.Path, tmp: pathlib.Path):
    env_bin = os.environ.get("X_STAGE1_BIN")
    if env_bin:
        path = pathlib.Path(env_bin)
        if path.exists():
            return path, None
        return None, f"X_STAGE1_BIN points at a missing file: {path}"
    exe = tmp / ("stage1.exe" if os.name == "nt" else "stage1")
    try:
        proc = subprocess.run(
            [str(compiler), "build", str(STAGE1_MAIN), "-o", str(exe)],
            cwd=str(ROOT),
            env=_stage1_zero_c_env(tmp),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=600,
        )
    except subprocess.TimeoutExpired:
        return None, "stage1 zero-C build timed out"
    if proc.returncode != 0 or not exe.exists():
        return None, f"stage1 zero-C build exit {proc.returncode}: {(proc.stderr or proc.stdout)[-200:]!r}"
    return exe, None


def stage1_cases(compiler: pathlib.Path):
    """Yield (name, ok, detail) for Round 5 Stage 1 --release/--debug checks."""
    cases = [(stem, "--release") for stem in STAGE1_RELEASE_STEMS]
    cases += [(stem, "--debug") for stem in STAGE1_DEBUG_NATIVE_STEMS]
    with tempfile.TemporaryDirectory(prefix="x_lang_stage1_") as td:
        tmp = pathlib.Path(td)
        stage1, err = find_or_build_stage1(compiler, tmp)
        if stage1 is None:
            for stem, mode in cases:
                yield (f"stage1/{mode.lstrip('-')}_{stem}", False, err or "stage1 unavailable")
            return
        env = _stage1_env(tmp)
        for stem, mode in cases:
            tag = mode.lstrip("-")
            name = f"stage1/{tag}_{stem}"
            source = HERE / f"{stem}.x"
            expected = _norm(source.with_suffix(".out").read_text(encoding="utf-8")).encode("utf-8")
            exe = tmp / f"{stem}_{tag}.exe"
            try:
                build = subprocess.run(
                    [str(stage1), "build", str(source), mode, "-o", str(exe)],
                    cwd=str(ROOT), env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                    text=True, encoding="utf-8", errors="replace", timeout=300,
                )
            except subprocess.TimeoutExpired:
                yield (name, False, "stage1 build timed out")
                continue
            if build.returncode != 0 or not exe.exists():
                yield (name, False,
                       f"stage1 build exit {build.returncode}: {_norm(build.stderr or build.stdout)[-200:]!r}")
                continue
            try:
                runp = subprocess.run(
                    [str(exe)], cwd=str(ROOT), env=env,
                    stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=180,
                )
            except subprocess.TimeoutExpired:
                yield (name, False, "stage1 program timed out")
                continue
            actual = runp.stdout.replace(b"\r\n", b"\n").replace(b"\r", b"\n")
            ok = runp.returncode == 0 and actual == expected
            detail = ("zero-C stage1 stdout byte-identical" if ok else
                      f"exit {runp.returncode}, expected {len(expected)}B got {len(actual)}B: "
                      f"{runp.stderr[-160:]!r}")
            yield (name, ok, detail)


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
    cli_total = 0
    for name, ok, detail in cli_cases(compiler):
        cli_total += 1
        if ok:
            passed += 1
            print("PASS", name)
        else:
            failed.append(name)
            print("FAIL", name, detail)
    stage1_total = 0
    for name, ok, detail in stage1_cases(compiler):
        stage1_total += 1
        if ok:
            passed += 1
            print("PASS", name)
        else:
            failed.append(name)
            print("FAIL", name, detail)
    total = len(tests) + len(NEGATIVE) + cli_total + stage1_total
    print(f"{passed}/{total} language tests passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
