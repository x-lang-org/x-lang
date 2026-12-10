#!/usr/bin/env python3
"""Voxel-engine benchmark suite: 5-lane checksum-verified comparison.

Lanes: C reference, hand-written Zig reference, Rust reference, and the two X
backends (Zig, Native). Every lane runs the same kernel and prints

    name min_ns median_ns checksum_hex

per kernel; the harness compares checksums (not text) across lanes, then
reports timing ratios from interleaved best-of-N rounds. Timing ratios are
report-only (the suite's hard contract is checksum equality and determinism).

Layout (all paths relative to this file):

    c/          C reference: shared voxel.h/harness.c/clock.c + <kernel>.c
    zig/        hand-written Zig reference: <kernel>.zig (one program each)
    rust/       cargo project emitting one binary `voxel_bench`
    x/          X sources: <kernel>.x + xlib/ (compiled by the X CLI)

Examples
--------
    python tests/benchmarks_voxel/bench.py --scale smoke --interleave
    python tests/benchmarks_voxel/bench.py --scale scaled --repeat 5 --json out.json
"""
from __future__ import annotations

import argparse
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parents[2]
TOML_DIR = pathlib.Path(__file__).resolve().parent
C_DIR = TOML_DIR / "c"
ZIG_DIR = TOML_DIR / "zig"
RUST_DIR = TOML_DIR / "rust"
X_DIR = TOML_DIR / "x"
DEFAULT_CLI = ROOT / "tools" / "target" / "release" / ("x.exe" if sys.platform == "win32" else "x")
# Parallel C23/MLIR compiler (xllvm/) that lowers to LLVM IR only.
DEFAULT_XLLVM = ROOT / "xllvm" / "bazel-bin" / ("xllvm.exe" if sys.platform == "win32" else "xllvm")
EXE = ".exe" if sys.platform == "win32" else ""

BENCHMARKS = [
    "dda", "flood", "surface", "mips", "mass", "sweep", "bvh", "islands",
    "colour", "solve", "integrate", "transform", "unproject", "decompose",
    "raycast", "boxbox", "wide", "broadphase", "gas", "world", "world4",
    "particles", "json", "anim", "ui", "slotmap", "chunkmap", "sort",
]
BACKENDS = ("zig", "native")

# Per-kernel scale substitutions. Each entry:
#   x    : (old, new) textual replacements in x/<kernel>.x
#   c    : -D macros for the C reference
#   zig  : (old, new) textual replacements in zig/<kernel>.zig
#   rust : (old, new) textual replacements in rust/src/*.rs
# ``smoke`` leaves every reference at its built-in default.
SCALES: dict[str, dict] = {
    "smoke": {},
    # A few kernels get an explicit larger driving count; the rest already
    # run at their built-in default in every lane. Each entry is per language:
    #   x    : textual (old, new) pairs applied to x/<kernel>.x
    #   c    : -D macro assignments for the C reference
    #   zig  : textual (old, new) pairs applied to zig/<kernel>.zig
    #   rust : textual pairs applied to rust/src/*.rs
    "scaled": {
        "dda": {
            "x": [("const RAYS = 100000", "const RAYS = 200000")],
            "c": ["X_RAYS=200000"],
            "zig": [("const RAYS: usize = 100000;", "const RAYS: usize = 200000;")],
            "rust": [("const RAYS: usize = 100000;", "const RAYS: usize = 200000;")],
        },
        "flood": {
            "x": [("const N = 128", "const N = 64")],
            "c": ["X_N=64"],
            "zig": [("const N: usize = 128;", "const N: usize = 64;")],
            "rust": [("const FN: usize = 128;", "const FN: usize = 64;")],
        },
        "surface": {
            "x": [("const N = 128", "const N = 64")],
            "c": ["X_N=64"],
            "zig": [("const N: usize = 128;", "const N: usize = 64;")],
            "rust": [("const SURF_N: usize = 128;", "const SURF_N: usize = 64;")],
        },
        "mips": {},
        "world": {},
        "world4": {},
    },
}

HELPERS_C = ["voxel.h", "vecmath.h", "harness.c", "clock.c", "alloc.c", "main.c"]


def have(prog: str) -> bool:
    return shutil.which(prog) is not None


def fatal(msg: str) -> None:
    print(f"error: {msg}", file=sys.stderr)
    raise SystemExit(2)


def run(cmd, *, timeout=1800, cwd=None, env=None):
    return subprocess.run(
        cmd, capture_output=True, text=True, encoding="utf-8", errors="replace",
        timeout=timeout, cwd=cwd, env=env,
    )


def scale_entry(kernel: str, scale: str) -> dict:
    return SCALES.get(scale, {}).get(kernel, {})


def substituted(text: str, subs) -> str:
    for old, new in subs:
        if old not in text:
            fatal(f"scale anchor not found: {old!r}")
        text = text.replace(old, new)
    return text


def parse_lines(stdout: str) -> dict[str, tuple[int, int, str]]:
    out: dict[str, tuple[int, int, str]] = {}
    for line in stdout.splitlines():
        parts = line.split()
        if len(parts) != 4:
            continue
        name, mn, med, checksum = parts
        out[name] = (int(mn), int(med), checksum)
    return out


def build_c(kernel: str, scale: str, td: pathlib.Path) -> pathlib.Path:
    cc = ["zig", "cc"] if have("zig") else ["cc"]
    # Compile everything from the suite's c/ directory so the shared header
    # and helpers resolve; the per-kernel source is copied there under a
    # temporary name.
    work = td / "cwork"
    work.mkdir(exist_ok=True)
    for h in HELPERS_C:
        shutil.copy(C_DIR / h, work / h)
    src = work / f"{kernel}.c"
    src.write_text((C_DIR / f"{kernel}.c").read_text(encoding="utf-8"), encoding="utf-8")
    out = td / f"{kernel}_c{EXE}"
    cmd = [*cc, "-O2", "-w", "-ffp-contract=off", "-I", str(work), f"-DKERNEL={kernel}", str(src)]
    for h in HELPERS_C:
        if h.endswith(".c"):
            cmd.append(str(work / h))
    # The C references share the runtime (timing/allocation, and the task
    # pool for world4); its arena is thread-safe and the pool is platform-
    # selected, so linking it costs nothing for the single-threaded kernels.
    cmd.append(str(RUNTIME_SRC))
    cmd.append(f"-I{ROOT / 'library' / 'runtime'}")
    cmd += ["-o", str(out), "-lm"]
    for d in scale_entry(kernel, scale).get("c", []):
        cmd.append(f"-D{d}")
    r = run(cmd, cwd=work)
    if r.returncode != 0:
        fatal(f"C build failed for {kernel}:\n{r.stderr[-800:]}")
    return out


def build_x(kernel: str, backend: str, scale: str, td: pathlib.Path, cli: pathlib.Path) -> pathlib.Path:
    xsrc = td / "xsrc"
    xsrc.mkdir(exist_ok=True)
    # `import xlib.hash` resolves to <project>/xlib/hash.x.
    libdir = xsrc / "xlib"
    libdir.mkdir(exist_ok=True)
    for f in (X_DIR / "xlib").glob("*.x"):
        shutil.copy(f, libdir / f.name)
    src = xsrc / f"{kernel}.x"
    text = substituted((X_DIR / f"{kernel}.x").read_text(encoding="utf-8"),
                       scale_entry(kernel, scale).get("x", []))
    src.write_text(text, encoding="utf-8")
    out = td / f"{kernel}_{backend}{EXE}"
    r = run([str(cli), "compile", str(src), "-o", str(out), "--target", backend])
    if r.returncode != 0:
        fatal(f"X {backend} build failed for {kernel}:\n{r.stderr[-800:]}")
    return out


RUNTIME_SRC = ROOT / "library" / "runtime" / "xrt.c"
RUNTIME_HDR_DIR = ROOT / "library" / "runtime"


def build_xllvm(kernel: str, scale: str, td: pathlib.Path, cli: pathlib.Path) -> pathlib.Path:
    """Compile the kernel with xllvm (C23 frontend -> MLIR -> LLVM IR)."""
    xsrc = td / "xsrc"
    xsrc.mkdir(exist_ok=True)
    libdir = xsrc / "xlib"
    libdir.mkdir(exist_ok=True)
    for f in (X_DIR / "xlib").glob("*.x"):
        shutil.copy(f, libdir / f.name)
    src = xsrc / f"{kernel}.x"
    text = substituted((X_DIR / f"{kernel}.x").read_text(encoding="utf-8"),
                       scale_entry(kernel, scale).get("x", []))
    src.write_text(text, encoding="utf-8")
    out = td / f"{kernel}_xllvm{EXE}"
    r = run([str(cli), "compile", str(src), "-o", str(out)])
    if r.returncode != 0:
        fatal(f"xllvm build failed for {kernel}:\n{r.stderr[-800:]}")
    return out


def build_zig_ref(kernel: str, scale: str, td: pathlib.Path) -> pathlib.Path | None:
    src_path = ZIG_DIR / f"{kernel}.zig"
    if not src_path.exists():
        return None
    src = td / f"{kernel}_ref.zig"
    src.write_text(substituted(src_path.read_text(encoding="utf-8"),
                               scale_entry(kernel, scale).get("zig", [])), encoding="utf-8")
    # Shared modules (`@import("vecmath.zig")`) are copied beside the source;
    # the textual scale substitution only applies to the kernel file.
    for shared in ZIG_DIR.glob("*.zig"):
        if shared.name != f"{kernel}.zig":
            shutil.copy(shared, td / shared.name)
    out = td / f"{kernel}_zr{EXE}"
    # Zig references link the shared C runtime for allocation/timing so they
    # do not depend on Zig std APIs that move between releases.
    r = run(["zig", "build-exe", "-OReleaseFast", "-lc", str(src),
             str(RUNTIME_SRC), "-I", str(RUNTIME_HDR_DIR),
             f"-femit-bin={out}"], cwd=td)
    if r.returncode != 0:
        fatal(f"Zig reference build failed for {kernel}:\n{r.stderr[-800:]}")
    return out


def build_rust(scale: str, td: pathlib.Path) -> pathlib.Path | None:
    if not (RUST_DIR / "Cargo.toml").exists():
        return None
    src = td / "rustsrc"
    if not src.exists():
        shutil.copytree(RUST_DIR, src, ignore=shutil.ignore_patterns("target"))
        # One Rust source file serves many kernels, so file stems do not
        # name the kernel. Apply each substitution only when its anchor is
        # present in the file; anchors are unique source lines belonging to
        # exactly one kernel.
        rust_subs = [
            pair
            for entry in SCALES.get(scale, {}).values()
            for pair in entry.get("rust", [])
        ]
        for f in src.rglob("*.rs"):
            text = f.read_text(encoding="utf-8")
            for old, new in rust_subs:
                if old in text:
                    text = text.replace(old, new, 1)
            f.write_text(text, encoding="utf-8")
    target = td / "rusttarget"
    env = dict(os.environ, CARGO_TARGET_DIR=str(target))
    r = run(["cargo", "build", "--release", "--quiet"], cwd=src, env=env)
    if r.returncode != 0:
        fatal(f"Rust reference build failed:\n{r.stderr[-1200:]}")
    exe = target / "release" / f"voxel_bench{EXE}"
    return exe if exe.exists() else None


def interleaved(exes: dict[str, pathlib.Path], rounds: int, timeout: int, reps: int,
                kernel: str | None = None) -> tuple[dict, dict, dict]:
    """Round-robin best-of-N wall time plus per-lane checksums.

    Every lane is asked to run only the kernel under test (`kernel` is
    appended when it is not None) so wall times are comparable. The lanes
    that serve one kernel per executable (C, Zig reference, X) ignore the
    extra argument; the Rust binary, which serves every kernel, needs it.
    """
    best = {k: float("inf") for k in exes}
    sums: dict[str, dict] = {}
    errs: dict[str, str] = {}
    for _ in range(max(1, rounds)):
        for lane, exe in exes.items():
            argv = [str(exe), str(reps), "1"]
            if kernel is not None:
                argv.append(kernel)
            t0 = time.perf_counter()
            r = run(argv, timeout=timeout)
            t1 = time.perf_counter()
            best[lane] = min(best[lane], t1 - t0)
            if r.returncode != 0 and lane not in errs:
                errs[lane] = f"rc={r.returncode}: {r.stderr[-300:]}"
            parsed = parse_lines(r.stdout)
            if lane not in sums:
                sums[lane] = {}
            for name, (_, _, checksum) in parsed.items():
                sums[lane][name] = checksum
    return best, sums, errs


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--scale", choices=sorted(SCALES), default="scaled")
    ap.add_argument("--backends", nargs="+", default=list(BACKENDS), choices=list(BACKENDS))
    ap.add_argument("--benchmarks", nargs="*", default=BENCHMARKS)
    ap.add_argument("--repeat", type=int, default=3)
    ap.add_argument("--reps", type=int, default=5, help="kernel repetitions inside each executable")
    ap.add_argument("--timeout", type=int, default=1800)
    ap.add_argument("--cli", default=str(DEFAULT_CLI))
    ap.add_argument("--xllvm", action="store_true",
                    help="also build and run the xllvm (C23/MLIR -> LLVM) lane")
    ap.add_argument("--xllvm-only", action="store_true",
                    help="run only the xllvm X lane (implies --xllvm; skips x_zig/x_native)")
    ap.add_argument("--xllvm-cli", default=str(DEFAULT_XLLVM))
    ap.add_argument("--json", metavar="PATH")
    ap.add_argument("--interleave", action="store_true", default=True)
    ap.add_argument("--no-zig-ref", action="store_true")
    ap.add_argument("--no-rust", action="store_true")
    args = ap.parse_args()

    cli = pathlib.Path(args.cli)
    if not cli.exists():
        fatal(f"CLI not found at {cli}; build with: cd tools && cargo build --release")
    if args.xllvm_only:
        args.xllvm = True
        args.backends = []
    xllvm_cli = pathlib.Path(args.xllvm_cli)
    if args.xllvm and not xllvm_cli.exists():
        fatal(f"xllvm not found at {xllvm_cli}; build with: cd xllvm && bazel build //:xllvm")
    backends = list(args.backends) + (["xllvm"] if args.xllvm else [])
    if not have("zig"):
        fatal("zig is required")

    results: dict[str, dict] = {}
    failures = 0
    with tempfile.TemporaryDirectory(prefix="voxel-") as td_raw:
        td = pathlib.Path(td_raw)
        rust_exe = None if args.no_rust else build_rust(args.scale, td)
        for kernel in args.benchmarks:
            # Kernels still being written are skipped rather than failing the
            # run: a lane exists only when its reference source is present.
            if not (C_DIR / f"{kernel}.c").exists():
                print(f"{kernel:10} (no C reference yet; skipped)")
                continue
            # A per-kernel working directory: the C/Zig/X/Rust builders write
            # same-named intermediates (cwork/, xsrc/, <kernel>_ref.zig), and
            # the Rust cache lives at the top level.
            kdir = td / kernel
            kdir.mkdir(exist_ok=True)
            try:
                exes = {"c": build_c(kernel, args.scale, kdir)}
                if not args.no_zig_ref:
                    zr = build_zig_ref(kernel, args.scale, kdir)
                    if zr is not None:
                        exes["zig_ref"] = zr
                if rust_exe is not None:
                    exes["rust"] = rust_exe
                for b in args.backends:
                    exes[f"x_{b}"] = build_x(kernel, b, args.scale, kdir, cli)
                if args.xllvm:
                    exes["x_xllvm"] = build_xllvm(kernel, args.scale, kdir, xllvm_cli)
            except SystemExit:
                failures += 1
                continue

            best, sums, errs = interleaved(exes, args.repeat, args.timeout, args.reps, kernel)
            # A lane that has no reference for this kernel (the Rust binary
            # serves the implemented subset) simply prints nothing; it is
            # dropped from the comparison instead of counting as a mismatch.
            checks = {
                lane: sums.get(lane, {}).get(kernel)
                for lane in exes
                if kernel in sums.get(lane, {})
            }
            match = len(checks) >= 2 and len(set(checks.values())) == 1
            row = {
                "checksums": checks,
                "match": match,
                "times_ms": {k: round(v * 1000, 2) for k, v in best.items() if v != float("inf")},
                "errors": errs,
            }
            if "c" in best and best["c"] != float("inf"):
                row["ratios"] = {
                    b: round(best[f"x_{b}"] / best["c"], 3)
                    for b in backends if f"x_{b}" in best
                }
            ref = min((best[k] for k in ("zig_ref", "rust") if k in best), default=None)
            if ref is not None and ref != float("inf") and "c" in best:
                row["ref_ratio"] = {
                    b: round(best[f"x_{b}"] / ref, 3)
                    for b in backends if f"x_{b}" in best
                }
            results[kernel] = row
            if not match:
                failures += 1
            flag = "" if match else " CHECKSUM-MISMATCH"
            print(f"{kernel:10} " + " ".join(f"{k}={v}" for k, v in checks.items()) + flag)
            if errs:
                print(f"           errors: {errs}")
            sys.stdout.flush()

    if args.json:
        pathlib.Path(args.json).write_text(json.dumps(results, indent=2), encoding="utf-8")
        print(f"\nresults written to {args.json}")

    print("\n| kernel | C (ms) | " + " | ".join(f"{b}/C" for b in backends) + " | checksum |")
    print("|---" * (3 + len(backends)) + "|")
    for kernel, row in results.items():
        cells = [f"{row['times_ms'].get('c', float('nan')):.1f}"]
        for b in backends:
            cells.append(f"{row['ratios'][b]:.2f}" if b in row.get("ratios", {}) else "-")
        cells.append("match" if row["match"] else "MISMATCH")
        print(f"| {kernel} | " + " | ".join(cells) + " |")

    if failures:
        print(f"\n{failures} failure(s)", file=sys.stderr)
        return 1
    print("\nall lanes produce identical checksums")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
