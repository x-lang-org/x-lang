#!/usr/bin/env python3
"""Round 5 adversarial regression checks (P0-1 .. P1-7).

Usage (from anywhere, standard library only, run with ``python -I``):

    python -I compiler/tests/toolchain_cli/round5_adversarial_check.py \
        --stage1-bin <path-to-stage1>
    python -I compiler/tests/toolchain_cli/round5_adversarial_check.py
    X_STAGE1_BIN=<path-to-stage1> python -I compiler/tests/toolchain_cli/round5_adversarial_check.py

When ``--stage1-bin`` (or ``X_STAGE1_BIN``) is not given, a zero-C stage1
executable is built from ``compiler/stage1/src/stage1_main.x`` into a
temporary directory with the stage0 compiler's native backend.

What it checks:

* ``p0_1/language_release_llvm``   all six positive language tests build and
                                   run under stage1 ``--release`` (LLVM, zero C)
                                   with LF-normalised stdout byte-identical to
                                   the ``.out`` reference;
* ``p0_1/language_debug_native``   closures_test.x and where_constraints_test.x
                                   build and run under stage1 ``--debug``
                                   (Native, zero C) with byte-identical output;
* ``p0_2/unhandled_throw_main_xval``
                                   an uncaught ``throw "bad"`` exits 1 with
                                   stderr containing ``unhandled throw`` on
                                   both the LLVM main emitter path and the
                                   XVal emitter path (a ``_runtime_mem_alloc``
                                   call forces the XVal backend, verified from
                                   the emitted ``.ll`` header);
* ``p0_2/stage0_runtime_selftest_release``
                                   stage0_runtime_selftest.x built by stage1
                                   ``--release`` exits 0 with exactly 168
                                   output lines ending in the completion marker
                                   ``stage0 runtime selftest: all checks passed``;
* ``p0_3/xval_mem_alloc_inline_asm``
                                   the XVal ``_runtime_mem_alloc`` + inline asm
                                   ``addq`` probe prints ``42`` and ``after``;
* ``p1_4/binarytrees_gc_variants``  binarytrees.x under ``--gc=lxr|zgc|
                                   greentea|datas`` yields four distinct SHA-256
                                   ``.ll`` files and four distinct SHA-256 PE
                                   images, the default is lxr, and ``X_GC``
                                   runtime switching works;
* ``p1_5/zero_c_object_asm``       stage0 and stage1 ``-c`` emit real COFF
                                   objects (magic bytes 64 86) without appending
                                   ``.exe``; ``-S`` emits real text assembly;
* ``p1_5/stage0_release_unsupported_error``
                                   stage0 ``--release`` on an input the LLVM
                                   backend cannot lower exits 1 with an explicit
                                   error and no fallback executable;
* ``p1_6/isolated_cc_preprocessor`` with an empty PATH and every ``X_*``
                                   environment variable removed, ``x cc -E
                                   -DOFFSET=1`` really expands the macro and the
                                   compiled program exits 42 (stage0 + stage1);
* ``p1_6/isolated_cargo_bench``    under the same isolation ``x cargo bench``
                                   reports a measured ``ns/iter (+/- sd)`` line,
                                   not a hard-coded ``1 ns/iter (+/- 0)``;
* ``p1_7/jobs_scheduler``          with ``X_JOBS=4``, ``--jobs 1`` and
                                   ``--jobs 8`` produce facts scheduler fields
                                   ``workers/parallel/executed_threads`` of
                                   ``1/false/1`` and ``8/true/8``;
* ``p1_7/artifact_cache``          ``--cache -v`` walks miss/store -> hit ->
                                   forced ``-a`` miss/store -> hit, and the
                                   cached payload is a Native PE image / LLVM
                                   IR text (never generated C23 text).

Exit status: 0 when every check passed, 1 on any FAIL.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
STAGE1_SRC = ROOT / "compiler" / "stage1" / "src"
MAIN_SRC = STAGE1_SRC / "stage1_main.x"
STDLIB = ROOT / "stdlib"
HELLO = HERE / "fixtures" / "hello.x"
LANGUAGE_DIR = ROOT / "test" / "language"
BINARYTREES = ROOT / "benchmarks" / "clbg" / "X" / "binarytrees.x"
RUNTIME_SELFTEST = ROOT / "compiler" / "stage0_runtime" / "stage0_runtime_selftest.x"
EXE_SUFFIX = ".exe" if os.name == "nt" else ""

POSITIVE_LANGUAGE_TESTS = [
    "closures_test",
    "concurrency_test",
    "control_flow_test",
    "exceptions_test",
    "runtime_primitives_test",
    "where_constraints_test",
]
DEBUG_NATIVE_LANGUAGE_TESTS = ["closures_test", "where_constraints_test"]
GC_KINDS = ["lxr", "zgc", "greentea", "datas"]

THROW_MAIN_SOURCE = 'function main() {\n    throw "bad"\n}\n'
THROW_XVAL_SOURCE = (
    "function main() {\n"
    "    let p = _runtime_mem_alloc(8)\n"
    "    if p != 0 then {\n"
    "        _runtime_mem_free(p)\n"
    "    }\n"
    '    throw "bad"\n'
    "}\n"
)
MIX_SOURCE = (
    "function main() {\n"
    "    let p = _runtime_mem_alloc(8)\n"
    "    let mutable total = 10\n"
    "    asm(`addq %1, %0`, outputs: [[\"+r\", total]], inputs: [[\"r\", 32]])\n"
    '    print("{total}")\n'
    '    print("after")\n'
    "    if p != 0 then {\n"
    "        _runtime_mem_free(p)\n"
    "    }\n"
    "}\n"
)
SCALAR_SOURCE = (
    "function main() -> integer {\n"
    "    let a = 40\n"
    "    let b = 2\n"
    "    return a + b\n"
    "}\n"
)
BENCH_MAIN_RS = (
    "fn add(a: i64, b: i64) -> i64 {\n"
    "    return a + b;\n"
    "}\n\n"
    "fn main() {\n"
    '    println!("Hello, world!");\n'
    "}\n\n"
    "#[bench]\n"
    "fn bench_add(b: &mut Bencher) {\n"
    "    let _x = add(1, 2);\n"
    "}\n"
)
XVAl_HEADER = "uniform XVal full-program backend"


class Failure(Exception):
    pass


def expect(cond, msg):
    if not cond:
        raise Failure(msg)


def expect_eq(got, want, msg):
    if got != want:
        raise Failure(f"{msg}: expected {want!r}, got {got!r}")


def find_compiler() -> pathlib.Path:
    env = os.environ.get("X_BIN")
    if env:
        p = pathlib.Path(env)
        if p.exists():
            return p
    for cand in (
        ROOT / "compiler" / "_build" / "default" / "bin" / "x.exe",
        ROOT / "compiler" / "_build" / "default" / "bin" / "x",
    ):
        if cand.exists():
            return cand
    raise SystemExit("stage0 compiler binary not found (build with dune build in compiler/)")


def clean_env() -> dict:
    env = {}
    for key, value in os.environ.items():
        if key.startswith("X_"):
            continue
        env[key] = value
    env["PYTHONUTF8"] = "1"
    env["PYTHONIOENCODING"] = "utf-8"
    return env


def stage1_env(work: pathlib.Path) -> dict:
    env = clean_env()
    env["X_STDLIB"] = str(STDLIB)
    env["X_CC"] = "disabled_no_c_allowed"
    env["X_CACHE"] = str(work / "xcache")
    return env


def run(exe, args, cwd, env, timeout=300):
    return subprocess.run(
        [str(exe)] + [str(a) for a in args],
        cwd=str(cwd),
        env=env,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )


def run_bytes(exe, args, cwd, env, timeout=300):
    return subprocess.run(
        [str(exe)] + [str(a) for a in args],
        cwd=str(cwd),
        env=env,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=timeout,
    )


def norm_lf(data: bytes) -> bytes:
    return data.replace(b"\r\n", b"\n").replace(b"\r", b"\n")


def sha256_file(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(1 << 20)
            if not chunk:
                break
            digest.update(chunk)
    return digest.hexdigest()


def write_source(path: pathlib.Path, text: str) -> None:
    path.write_text(text, encoding="utf-8", newline="\n")


def _extract_cache_key(text: str, prefix: str):
    for line in text.replace("\r\n", "\n").splitlines():
        if line.startswith(prefix):
            return line[len(prefix):].strip()
    return None


# ---------------------------------------------------------------------------
# P0-1: positive language tests under stage1 --release / --debug (zero C)
# ---------------------------------------------------------------------------


def check_p0_1_language_release(ctx, work):
    env = stage1_env(work)
    for stem in POSITIVE_LANGUAGE_TESTS:
        source = LANGUAGE_DIR / f"{stem}.x"
        expected = (LANGUAGE_DIR / f"{stem}.out").read_bytes()
        exe = work / f"{stem}_release{EXE_SUFFIX}"
        r = run(ctx.stage1, ["build", source, "--release", "-o", exe], ROOT, env, timeout=300)
        expect_eq(r.returncode, 0, f"stage1 --release build {stem} ({r.stderr[:240]!r})")
        expect(exe.is_file(), f"stage1 --release executable missing for {stem}")
        p = run_bytes(exe, [], ROOT, env, timeout=180)
        expect_eq(p.returncode, 0, f"stage1 --release run {stem} exit")
        expect_eq(norm_lf(p.stdout), norm_lf(expected), f"stage1 --release stdout byte match {stem}")
    return "PASS"


def check_p0_1_language_debug(ctx, work):
    env = stage1_env(work)
    for stem in DEBUG_NATIVE_LANGUAGE_TESTS:
        source = LANGUAGE_DIR / f"{stem}.x"
        expected = (LANGUAGE_DIR / f"{stem}.out").read_bytes()
        exe = work / f"{stem}_debug{EXE_SUFFIX}"
        r = run(ctx.stage1, ["build", source, "--debug", "-o", exe], ROOT, env, timeout=300)
        expect_eq(r.returncode, 0, f"stage1 --debug build {stem} ({r.stderr[:240]!r})")
        expect(exe.is_file(), f"stage1 --debug executable missing for {stem}")
        p = run_bytes(exe, [], ROOT, env, timeout=180)
        expect_eq(p.returncode, 0, f"stage1 --debug run {stem} exit")
        expect_eq(norm_lf(p.stdout), norm_lf(expected), f"stage1 --debug stdout byte match {stem}")
    return "PASS"


# ---------------------------------------------------------------------------
# P0-2: uncaught throw (LLVM main + XVal) and stage0 runtime selftest
# ---------------------------------------------------------------------------


def check_p0_2_unhandled_throw(ctx, work):
    env = stage1_env(work)
    for name, source_text, want_xval in (
        ("main", THROW_MAIN_SOURCE, False),
        ("xval", THROW_XVAL_SOURCE, True),
    ):
        source = work / f"throw_{name}.x"
        write_source(source, source_text)
        ll = work / f"throw_{name}.ll"
        r = run(ctx.stage1, ["build", source, "--release", "--emit-llvm", ll], ROOT, env, timeout=180)
        expect_eq(r.returncode, 0, f"throw {name} --emit-llvm exit ({r.stderr[:200]!r})")
        ll_text = ll.read_text(encoding="utf-8", errors="replace")
        header = ll_text.splitlines()[0] if ll_text else ""
        is_xval = XVAl_HEADER in header
        expect_eq(is_xval, want_xval, f"throw {name} backend selection header={header[:80]!r}")
        exe = work / f"throw_{name}{EXE_SUFFIX}"
        r = run(ctx.stage1, ["build", source, "--release", "-o", exe], ROOT, env, timeout=180)
        expect_eq(r.returncode, 0, f"throw {name} build exit ({r.stderr[:200]!r})")
        p = run(exe, [], work, env, timeout=120)
        expect_eq(p.returncode, 1, f"throw {name} process exit code")
        expect(
            "unhandled throw" in (p.stderr or ""),
            f"throw {name} stderr missing 'unhandled throw': {(p.stderr or '')[:200]!r}",
        )
    return "PASS"


def check_p0_2_stage0_runtime_selftest(ctx, work):
    env = stage1_env(work)
    exe = work / f"stage0_runtime_selftest{EXE_SUFFIX}"
    r = run(ctx.stage1, ["build", RUNTIME_SELFTEST, "--release", "-o", exe], ROOT, env, timeout=600)
    expect_eq(r.returncode, 0, f"stage0_runtime_selftest release build ({r.stderr[:240]!r})")
    p = run(exe, [], work, env, timeout=300)
    expect_eq(p.returncode, 0, f"stage0_runtime_selftest release run exit ({p.stderr[:200]!r})")
    lines = p.stdout.replace("\r\n", "\n").splitlines()
    expect_eq(len(lines), 168, "stage0_runtime_selftest output line count")
    expect_eq(
        lines[-1],
        "stage0 runtime selftest: all checks passed",
        "stage0_runtime_selftest completion marker",
    )
    return "PASS"


# ---------------------------------------------------------------------------
# P0-3: XVal mixed _runtime_mem_alloc + inline asm addq probe
# ---------------------------------------------------------------------------


def check_p0_3_xval_mixed(ctx, work):
    env = stage1_env(work)
    source = work / "mix.x"
    write_source(source, MIX_SOURCE)
    ll = work / "mix.ll"
    r = run(ctx.stage1, ["build", source, "--release", "--emit-llvm", ll], ROOT, env, timeout=180)
    expect_eq(r.returncode, 0, f"mix --emit-llvm exit ({r.stderr[:200]!r})")
    header = ll.read_text(encoding="utf-8", errors="replace").splitlines()[0]
    expect(XVAl_HEADER in header, f"mix probe must select the XVal backend, got {header[:80]!r}")
    exe = work / f"mix{EXE_SUFFIX}"
    r = run(ctx.stage1, ["build", source, "--release", "-o", exe], ROOT, env, timeout=180)
    expect_eq(r.returncode, 0, f"mix build exit ({r.stderr[:200]!r})")
    p = run(exe, [], work, env, timeout=60)
    expect_eq(p.returncode, 0, f"mix run exit ({p.stderr[:200]!r})")
    expect_eq(p.stdout.replace("\r\n", "\n"), "42\nafter\n", "mix probe stdout")
    return "PASS"


# ---------------------------------------------------------------------------
# P1-4: binarytrees per-GC LLVM/PE variants and X_GC switching
# ---------------------------------------------------------------------------


def check_p1_4_binarytrees_gc(ctx, work):
    env = stage1_env(work)
    ll_hashes = {}
    exe_hashes = {}
    for mode, gc in enumerate(GC_KINDS):
        ll = work / f"binarytrees_{gc}.ll"
        exe = work / f"binarytrees_{gc}{EXE_SUFFIX}"
        r = run(
            ctx.stage1,
            ["build", BINARYTREES, "--release", f"--gc={gc}", "--emit-llvm", ll],
            ROOT, env, timeout=300,
        )
        expect_eq(r.returncode, 0, f"binarytrees --gc={gc} --emit-llvm exit ({r.stderr[:200]!r})")
        text = ll.read_text(encoding="utf-8", errors="replace")
        expect(f"; gc: default={gc} mode={mode} " in text, f"binarytrees --gc={gc} GC header marker")
        expect(
            f"@x_gc_default_mode = internal global i32 {mode}" in text,
            f"binarytrees --gc={gc} embedded default mode global",
        )
        ll_hashes[gc] = sha256_file(ll)
        r = run(
            ctx.stage1,
            ["build", BINARYTREES, "--release", f"--gc={gc}", "-o", exe],
            ROOT, env, timeout=300,
        )
        expect_eq(r.returncode, 0, f"binarytrees --gc={gc} build exit ({r.stderr[:200]!r})")
        exe_hashes[gc] = sha256_file(exe)
    expect_eq(len(set(ll_hashes.values())), 4, f"four distinct .ll SHA-256 values: {ll_hashes}")
    expect_eq(len(set(exe_hashes.values())), 4, f"four distinct PE SHA-256 values: {exe_hashes}")

    default_ll = work / "binarytrees_default.ll"
    r = run(ctx.stage1, ["build", BINARYTREES, "--release", "--emit-llvm", default_ll], ROOT, env, timeout=300)
    expect_eq(r.returncode, 0, "binarytrees default --emit-llvm exit")
    expect(
        "; gc: default=lxr mode=0 " in default_ll.read_text(encoding="utf-8", errors="replace"),
        "binarytrees default GC must be lxr",
    )
    default_exe = work / f"binarytrees_default{EXE_SUFFIX}"
    r = run(ctx.stage1, ["build", BINARYTREES, "--release", "-o", default_exe], ROOT, env, timeout=300)
    expect_eq(r.returncode, 0, "binarytrees default build exit")

    base_env = stage1_env(work)
    base_env.pop("X_GC", None)
    outputs = {}
    for gc in [None] + GC_KINDS:
        run_env = dict(base_env)
        if gc is not None:
            run_env["X_GC"] = gc
        p = run(default_exe, ["6"], work, run_env, timeout=120)
        expect_eq(p.returncode, 0, f"binarytrees X_GC={gc} run exit ({p.stderr[:200]!r})")
        expect("stretch tree of depth 7" in p.stdout, f"binarytrees X_GC={gc} output")
        outputs[gc] = p.stdout.replace("\r\n", "\n")
    expect_eq(len(set(outputs.values())), 1, "binarytrees X_GC switching outputs identical")
    override_env = dict(base_env)
    override_env["X_GC"] = "lxr"
    p = run(work / f"binarytrees_zgc{EXE_SUFFIX}", ["6"], work, override_env, timeout=120)
    expect_eq(p.returncode, 0, "binarytrees zgc-built PE with X_GC=lxr exit")
    expect_eq(p.stdout.replace("\r\n", "\n"), outputs[None], "binarytrees zgc-built PE with X_GC=lxr output")
    return "PASS"


# ---------------------------------------------------------------------------
# P1-5: zero-C -c COFF objects, -S text assembly, stage0 --release error
# ---------------------------------------------------------------------------


def _expect_coff_object(exe, build_args, out_path, label, cwd, env):
    if out_path.exists():
        out_path.unlink()
    r = run(exe, ["build"] + build_args + ["-o", out_path], cwd, env, timeout=240)
    expect_eq(r.returncode, 0, f"{label} exit ({r.stderr[:200]!r})")
    expect(out_path.is_file(), f"{label} output missing at {out_path.name}")
    expect(
        not pathlib.Path(str(out_path) + ".exe").exists(),
        f"{label} must not append .exe to the object path",
    )
    data = out_path.read_bytes()
    expect(data[:2] == b"\x64\x86", f"{label} COFF magic must be 6486, got {data[:2].hex()}")
    return data


def _expect_text_asm(exe, build_args, out_path, label, cwd, env):
    if out_path.exists():
        out_path.unlink()
    r = run(exe, ["build"] + build_args + ["-o", out_path], cwd, env, timeout=240)
    expect_eq(r.returncode, 0, f"{label} exit ({r.stderr[:200]!r})")
    expect(out_path.is_file(), f"{label} output missing at {out_path.name}")
    expect(
        not pathlib.Path(str(out_path) + ".exe").exists(),
        f"{label} must not append .exe to the assembly path",
    )
    raw = out_path.read_bytes()
    expect(len(raw) > 200, f"{label} assembly too small: {len(raw)} bytes")
    text = raw.decode("utf-8", errors="replace")
    expect(".text" in text and ".globl" in text, f"{label} output is not text assembly")


def check_p1_5_zero_c_object_asm(ctx, work):
    scalar = work / "scalar.x"
    write_source(scalar, SCALAR_SOURCE)
    s1_env = stage1_env(work)
    s0_env = clean_env()

    # Stage 0 -c / -S (zero-C native backend + pure object writer)
    _expect_coff_object(ctx.stage0, [scalar, "-c"], work / "stage0_obj", "stage0 -c object", work, s0_env)
    _expect_text_asm(ctx.stage0, [scalar, "-S"], work / "stage0_asm", "stage0 -S assembly", work, s0_env)

    # Stage 1 -c / -S for both --debug (Native) and --release (LLVM), zero C
    for mode in ("debug", "release"):
        _expect_coff_object(
            ctx.stage1, [scalar, f"--{mode}", "-c"], work / f"stage1_{mode}_obj",
            f"stage1 --{mode} -c object", work, s1_env,
        )
        _expect_text_asm(
            ctx.stage1, [scalar, f"--{mode}", "-S"], work / f"stage1_{mode}_asm",
            f"stage1 --{mode} -S assembly", work, s1_env,
        )

    # Default output naming for -c: <stem>.o, never <stem>.exe
    for label, exe, env in (("stage0", ctx.stage0, s0_env), ("stage1", ctx.stage1, s1_env)):
        sub = work / f"default_{label}"
        sub.mkdir()
        write_source(sub / "scalar.x", SCALAR_SOURCE)
        r = run(exe, ["build", "scalar.x", "-c"], sub, env, timeout=240)
        expect_eq(r.returncode, 0, f"{label} default -c exit ({r.stderr[:200]!r})")
        obj = sub / "scalar.o"
        expect(obj.is_file(), f"{label} default -c must create scalar.o")
        expect(not (sub / "scalar.exe").exists(), f"{label} default -c must not create scalar.exe")
        expect(obj.read_bytes()[:2] == b"\x64\x86", f"{label} default -c COFF magic 6486")
    return "PASS"


def check_p1_5_release_unsupported(ctx, work):
    env = clean_env()
    out = work / f"unsupported{EXE_SUFFIX}"
    r = run(
        ctx.stage0,
        ["build", LANGUAGE_DIR / "closures_test.x", "--release", "-o", out],
        ROOT, env, timeout=180,
    )
    expect_eq(r.returncode, 1, "stage0 --release unsupported input exit status")
    expect(
        "LLVM backend failed to lower" in (r.stderr or "")
        and "to LLVM IR (release=true)" in (r.stderr or ""),
        f"stage0 --release unsupported error text: {(r.stderr or '')[:240]!r}",
    )
    expect(not out.exists(), "stage0 --release must not silently fall back to an executable")
    return "PASS"


# ---------------------------------------------------------------------------
# P1-6: empty-PATH + cleared X_* isolation for x cc -E and x cargo bench
# ---------------------------------------------------------------------------


def _isolated_env(work: pathlib.Path) -> dict:
    empty_bin = work / "empty_bin"
    empty_bin.mkdir(exist_ok=True)
    env = clean_env()
    env["PATH"] = str(empty_bin)
    return env


def _c_preprocessor_probe(exe, work, iso_env, label):
    cwork = work / "cwork"
    cwork.mkdir()
    write_source(cwork / "probe.c", "int main(void) { return 41 + OFFSET; }\n")
    r = run(exe, ["cc", "-E", "-DOFFSET=1", "probe.c"], cwork, iso_env, timeout=120)
    expect_eq(r.returncode, 0, f"{label} x cc -E exit ({r.stderr[:200]!r})")
    expect("OFFSET" not in r.stdout, f"{label} x cc -E did not expand OFFSET: {r.stdout[:160]!r}")
    expect("41 + 1" in r.stdout, f"{label} x cc -E expansion value: {r.stdout[:160]!r}")
    r = run(exe, ["cc", "-DOFFSET=1", "probe.c", "-o", "probe.exe"], cwork, iso_env, timeout=240)
    expect_eq(r.returncode, 0, f"{label} x cc build exit ({r.stderr[:200]!r})")
    p = run(cwork / "probe.exe", [], cwork, iso_env, timeout=60)
    expect_eq(p.returncode, 42, f"{label} x cc -DOFFSET=1 program exit code")


def check_p1_6_isolated_cc_preprocessor(ctx, work):
    for label, exe in (("stage1", ctx.stage1), ("stage0", ctx.stage0)):
        w = work / label
        w.mkdir()
        _c_preprocessor_probe(exe, w, _isolated_env(w), label)
    return "PASS"


def check_p1_6_isolated_cargo_bench(ctx, work):
    for label, exe in (("stage1", ctx.stage1), ("stage0", ctx.stage0)):
        w = work / label
        w.mkdir()
        iso_env = _isolated_env(w)
        r = run(exe, ["cargo", "new", "benchproj"], w, iso_env, timeout=120)
        expect_eq(r.returncode, 0, f"{label} x cargo new exit ({r.stderr[:200]!r})")
        pkg = w / "benchproj"
        write_source(pkg / "src" / "main.rs", BENCH_MAIN_RS)
        r = run(exe, ["cargo", "bench"], pkg, iso_env, timeout=240)
        expect_eq(r.returncode, 0, f"{label} x cargo bench exit ({r.stderr[:200]!r})")
        out = r.stdout.replace("\r\n", "\n")
        match = re.search(r"test bench_add \.\.\. bench: (\d+) ns/iter \(\+/- (\d+)\)", out)
        expect(match is not None, f"{label} x cargo bench missing timing line: {out[-200:]!r}")
        expect("1 ns/iter (+/- 0)" not in out, f"{label} x cargo bench hard-coded 1 ns/iter (+/- 0)")
        mean, sd = int(match.group(1)), int(match.group(2))
        expect(not (mean == 1 and sd == 0), f"{label} x cargo bench hard-coded-like timing {mean}/{sd}")
    return "PASS"


# ---------------------------------------------------------------------------
# P1-7: --jobs scheduler facts and backend artifact cache behaviour
# ---------------------------------------------------------------------------


def _write_jobs_program(path: pathlib.Path) -> None:
    lines = []
    for i in range(12):
        body = " + ".join(f"(x * {i + 1} + {j})" for j in range(1, 4))
        lines.append(f"function f{i}(x: integer) -> integer {{ return {body} }}")
    lines.append("function main() {")
    lines.append("    let mutable s = 0")
    for i in range(12):
        lines.append(f"    s += f{i}({i + 1})")
    lines.append('    print("{s}")')
    lines.append("}")
    write_source(path, "\n".join(lines) + "\n")


def check_p1_7_jobs_scheduler(ctx, work):
    env = stage1_env(work)
    env["X_JOBS"] = "4"
    program = work / "jobs_prog.x"
    _write_jobs_program(program)
    schedules = {}
    for jobs in (1, 8):
        facts = work / f"facts_{jobs}.json"
        exe = work / f"jobs_{jobs}{EXE_SUFFIX}"
        r = run(
            ctx.stage1,
            ["build", program, "--release", "--facts", facts, "--jobs", str(jobs), "-o", exe],
            ROOT, env, timeout=300,
        )
        expect_eq(r.returncode, 0, f"--jobs {jobs} build exit ({r.stderr[:200]!r})")
        doc = json.loads(facts.read_text(encoding="utf-8"))
        scheduler = doc.get("scheduler", {})
        expect(scheduler.get("partitions", 0) >= 8, f"--jobs {jobs} partitions: {scheduler.get('partitions')}")
        schedules[jobs] = scheduler
    one, eight = schedules[1], schedules[8]
    expect_eq(one.get("workers"), 1, "--jobs 1 workers")
    expect_eq(one.get("parallel"), False, "--jobs 1 parallel")
    expect_eq(one.get("executed_threads"), 1, "--jobs 1 executed_threads")
    expect_eq(eight.get("workers"), 8, "--jobs 8 workers")
    expect_eq(eight.get("parallel"), True, "--jobs 8 parallel")
    expect_eq(eight.get("executed_threads"), 8, "--jobs 8 executed_threads")
    return "PASS"


def check_p1_7_artifact_cache(ctx, work):
    # ---- stage1 content-addressed artifact cache -------------------------
    w1 = work / "stage1"
    w1.mkdir()
    env = stage1_env(w1)
    cache_root = w1 / "xcache_native"
    env["X_CACHE"] = str(cache_root)
    exe = w1 / f"hello{EXE_SUFFIX}"

    def s1_build(extra, build_env=env):
        return run(ctx.stage1, ["build", HELLO, "--cache", "-v"] + extra + ["-o", exe], ROOT, build_env, timeout=240)

    r = s1_build([])
    expect_eq(r.returncode, 0, f"stage1 cache miss build exit ({r.stderr[:200]!r})")
    out = r.stdout.replace("\r\n", "\n")
    expect("cache: miss " in out and "cache: store " in out and "cache: hit " not in out,
           f"stage1 cache first run miss/store: {out[:240]!r}")
    miss_key = _extract_cache_key(out, "cache: miss ")
    store_key = _extract_cache_key(out, "cache: store ")
    expect_eq(miss_key, store_key, "stage1 cache miss/store key")

    r = s1_build([])
    expect_eq(r.returncode, 0, "stage1 cache hit build exit")
    out = r.stdout.replace("\r\n", "\n")
    expect("cache: hit " in out and "cache: store " not in out, f"stage1 cache second run hit: {out[:240]!r}")
    expect_eq(_extract_cache_key(out, "cache: hit "), miss_key, "stage1 cache hit key")

    r = s1_build(["-a"])
    expect_eq(r.returncode, 0, "stage1 cache -a build exit")
    out = r.stdout.replace("\r\n", "\n")
    expect("cache: miss " in out and "cache: store " in out and "cache: hit " not in out,
           f"stage1 cache -a forced refresh: {out[:240]!r}")

    r = s1_build([])
    expect("cache: hit " in r.stdout.replace("\r\n", "\n"), f"stage1 cache should hit after -a: {r.stdout[:240]!r}")
    p = run(exe, [], w1, env, timeout=60)
    expect_eq(p.returncode, 0, "stage1 cached native exe run exit")
    expect("hello, X!" in p.stdout, "stage1 cached native exe output")

    native_contents = sorted(cache_root.rglob("content.bin"))
    expect(len(native_contents) >= 1, "stage1 native cache content.bin missing")
    expect(any(f.parent.parent.name == "stage1-native-artifact" for f in native_contents),
           "stage1 native cache kind directory missing")
    for f in native_contents:
        data = f.read_bytes()
        expect(data[:2] == b"MZ", f"stage1 native cached artifact must be a PE image, got {data[:4].hex()}")
        expect(not data.startswith(b"/* Generated by the X compiler"),
               "stage1 native cache must not store generated C23 text")

    rel_env = stage1_env(w1)
    rel_cache = w1 / "xcache_llvm"
    rel_env["X_CACHE"] = str(rel_cache)
    rel_exe = w1 / f"hello_rel{EXE_SUFFIX}"
    r = run(ctx.stage1, ["build", HELLO, "--release", "--cache", "-v", "-o", rel_exe], ROOT, rel_env, timeout=240)
    expect_eq(r.returncode, 0, f"stage1 release cache miss exit ({r.stderr[:200]!r})")
    out = r.stdout.replace("\r\n", "\n")
    expect("cache: miss " in out and "cache: store " in out, f"stage1 release cache miss/store: {out[:240]!r}")
    r = run(ctx.stage1, ["build", HELLO, "--release", "--cache", "-v", "-o", rel_exe], ROOT, rel_env, timeout=240)
    expect("cache: hit " in r.stdout.replace("\r\n", "\n"), f"stage1 release cache second run hit: {r.stdout[:240]!r}")
    llvm_contents = sorted(rel_cache.rglob("content.bin"))
    expect(len(llvm_contents) >= 1, "stage1 llvm cache content.bin missing")
    expect(any(f.parent.parent.name == "stage1-llvm-artifact" for f in llvm_contents),
           "stage1 llvm cache kind directory missing")
    for f in llvm_contents:
        data = f.read_bytes()
        expect(b"; stage1_emit_llvm" in data[:200], f"stage1 llvm cached artifact is not LLVM IR: {data[:60]!r}")
        expect(not data.startswith(b"/* Generated by the X compiler"),
               "stage1 llvm cache must not store generated C23 text")

    # ---- stage0 cache (same miss/store -> hit -> forced -a contract) -----
    w0 = work / "stage0"
    w0.mkdir()
    env0 = clean_env()
    cache0 = w0 / "xcache_native"
    env0["X_CACHE"] = str(cache0)
    out0 = w0 / f"hello{EXE_SUFFIX}"

    r = run(ctx.stage0, ["build", HELLO, "--cache", "-v", "-o", out0], ROOT, env0, timeout=240)
    expect_eq(r.returncode, 0, f"stage0 cache miss build exit ({r.stderr[:200]!r})")
    out = r.stdout.replace("\r\n", "\n")
    expect("cache: miss " in out and "cache: store " in out and "cache: hit " not in out,
           f"stage0 cache first run miss/store: {out[:240]!r}")
    r = run(ctx.stage0, ["build", HELLO, "--cache", "-v", "-o", out0], ROOT, env0, timeout=240)
    expect_eq(r.returncode, 0, "stage0 cache hit build exit")
    out = r.stdout.replace("\r\n", "\n")
    expect("cache: hit " in out and "cache: store " not in out, f"stage0 cache second run hit: {out[:240]!r}")
    r = run(ctx.stage0, ["build", HELLO, "--cache", "-v", "-a", "-o", out0], ROOT, env0, timeout=240)
    expect_eq(r.returncode, 0, "stage0 cache -a build exit")
    out = r.stdout.replace("\r\n", "\n")
    expect("cache: store " in out and "cache: hit " not in out, f"stage0 cache -a forced refresh: {out[:240]!r}")
    r = run(ctx.stage0, ["build", HELLO, "--cache", "-v", "-o", out0], ROOT, env0, timeout=240)
    expect("cache: hit " in r.stdout.replace("\r\n", "\n"), f"stage0 cache post -a hit: {r.stdout[:240]!r}")
    arts = sorted(cache0.rglob("artifact.bin"))
    expect(len(arts) >= 1, "stage0 cache artifact.bin missing")
    for f in arts:
        data = f.read_bytes()
        expect(not data.startswith(b"/* Generated by the X compiler"),
               "stage0 native cache must not store generated C23 text")
        expect(data[:2] == b"MZ", f"stage0 native cached artifact must be a PE image, got {data[:4].hex()}")
    p = run(out0, [], w0, env0, timeout=60)
    expect_eq(p.returncode, 0, "stage0 cached native exe run exit")
    expect("hello, X!" in p.stdout, "stage0 cached native exe output")

    rel_env0 = clean_env()
    cache0_rel = w0 / "xcache_llvm"
    rel_env0["X_CACHE"] = str(cache0_rel)
    rel_out0 = w0 / f"hello_rel{EXE_SUFFIX}"
    r = run(ctx.stage0, ["build", HELLO, "--release", "--cache", "-v", "-o", rel_out0], ROOT, rel_env0, timeout=240)
    expect_eq(r.returncode, 0, f"stage0 release cache exit ({r.stderr[:200]!r})")
    out = r.stdout.replace("\r\n", "\n")
    expect("cache: miss " in out and "cache: store " in out, f"stage0 release cache miss/store: {out[:240]!r}")
    r = run(ctx.stage0, ["build", HELLO, "--release", "--cache", "-v", "-o", rel_out0], ROOT, rel_env0, timeout=240)
    expect("cache: hit " in r.stdout.replace("\r\n", "\n"), f"stage0 release cache second run hit: {r.stdout[:240]!r}")
    arts_rel = sorted(cache0_rel.rglob("artifact.bin"))
    expect(len(arts_rel) >= 1, "stage0 release cache artifact.bin missing")
    for f in arts_rel:
        data = f.read_bytes()
        expect(not data.startswith(b"/* Generated by the X compiler"),
               "stage0 llvm cache must not store generated C23 text")
        expect(b"emit_llvm" in data[:200] or b"LLVM" in data[:200],
               f"stage0 llvm cached artifact is not LLVM IR: {data[:80]!r}")
    return "PASS"


CHECKS = [
    ("p0_1/language_release_llvm", check_p0_1_language_release),
    ("p0_1/language_debug_native", check_p0_1_language_debug),
    ("p0_2/unhandled_throw_main_xval", check_p0_2_unhandled_throw),
    ("p0_2/stage0_runtime_selftest_release", check_p0_2_stage0_runtime_selftest),
    ("p0_3/xval_mem_alloc_inline_asm", check_p0_3_xval_mixed),
    ("p1_4/binarytrees_gc_variants", check_p1_4_binarytrees_gc),
    ("p1_5/zero_c_object_asm", check_p1_5_zero_c_object_asm),
    ("p1_5/stage0_release_unsupported_error", check_p1_5_release_unsupported),
    ("p1_6/isolated_cc_preprocessor", check_p1_6_isolated_cc_preprocessor),
    ("p1_6/isolated_cargo_bench", check_p1_6_isolated_cargo_bench),
    ("p1_7/jobs_scheduler", check_p1_7_jobs_scheduler),
    ("p1_7/artifact_cache", check_p1_7_artifact_cache),
]


class Context:
    def __init__(self, stage1: pathlib.Path, stage0: pathlib.Path):
        self.stage1 = stage1
        self.stage0 = stage0


def build_stage1(stage0: pathlib.Path, out_path: pathlib.Path) -> None:
    env = clean_env()
    env["X_STDLIB"] = str(STAGE1_SRC)
    env["X_CC"] = "disabled_no_c_allowed"
    r = subprocess.run(
        [str(stage0), "build", str(MAIN_SRC), "-o", str(out_path)],
        cwd=str(ROOT),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=600,
    )
    if r.returncode != 0 or not out_path.is_file():
        raise SystemExit(f"failed to build zero-C stage1 (rc={r.returncode}):\n{r.stderr[-2000:]}")


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage1-bin", default=None, help="stage1 executable to test")
    parser.add_argument("--stage0-bin", default=None, help="stage0 executable (default: in-tree build)")
    args = parser.parse_args(argv)

    stage0 = pathlib.Path(args.stage0_bin) if args.stage0_bin else find_compiler()
    if not stage0.exists():
        raise SystemExit(f"--stage0-bin points at a missing file: {stage0}")

    with tempfile.TemporaryDirectory(prefix="x_round5_adv_") as td:
        tmp = pathlib.Path(td)
        stage1_arg = args.stage1_bin or os.environ.get("X_STAGE1_BIN")
        if stage1_arg:
            stage1 = pathlib.Path(stage1_arg)
            if not stage1.exists():
                raise SystemExit(f"--stage1-bin points at a missing file: {stage1}")
        else:
            stage1 = tmp / ("stage1" + EXE_SUFFIX)
            print(f"building zero-C stage1 with stage0 -> {stage1} ...", flush=True)
            build_stage1(stage0, stage1)
            print("stage1 build OK", flush=True)
        ctx = Context(stage1, stage0)
        passed = 0
        failed = 0
        failures = []
        for name, func in CHECKS:
            work = tmp / name.replace("/", "_")
            work.mkdir()
            try:
                status = func(ctx, work)
            except Failure as exc:
                failed += 1
                failures.append(name)
                print(f"FAIL {name}: {exc}", flush=True)
            except Exception as exc:  # one ASCII line, like the other suites
                failed += 1
                failures.append(name)
                print(f"FAIL {name}: {type(exc).__name__}: {exc}", flush=True)
            else:
                passed += 1
                print(f"PASS {name}", flush=True)
        total = passed + failed
        print(f"{passed}/{total} round5 adversarial checks passed", flush=True)
        if failures:
            print("failed: " + ", ".join(failures), flush=True)
        return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
