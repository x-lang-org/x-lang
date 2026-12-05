#!/usr/bin/env python3
"""Scaled performance comparison: X backends vs the C reference implementations.

The TOMLs in this directory use "repo-sized" (smoke) parameters where process
start-up dominates, so timing them says nothing about code quality. This
script rewrites the scale constants of *both* the X source and the C reference
to the same larger workload, verifies that every X backend produces
byte-identical output, and only then reports timings.

All scaled sources are written to a temp directory; nothing in the repo is
modified.

Examples
--------
    python tests/benchmarks_game/bench.py                    # scaled, 3 runs
    python tests/benchmarks_game/bench.py --scale smoke      # original sizes
    python tests/benchmarks_game/bench.py --backends zig     # one backend
    python tests/benchmarks_game/bench.py --enforce 2.0      # exit 1 if a ratio exceeds 2
    python tests/benchmarks_game/bench.py --json out.json
"""
from __future__ import annotations

import argparse
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time
import tomllib

ROOT = pathlib.Path(__file__).resolve().parents[2]
TOML_DIR = pathlib.Path(__file__).resolve().parent
C_DIR = TOML_DIR / "c"
DEFAULT_CLI = ROOT / "tools" / "target" / "release" / ("x.exe" if sys.platform == "win32" else "x")
EXE_SUFFIX = ".exe" if sys.platform == "win32" else ""

# Per-benchmark scaling.
#   x        : (old, new) substitutions applied to the X source
#   c_defines: -D macros passed to the C compiler
#   stdin_kind: how to synthesise the input file for the stdin benchmarks
# ``smoke`` leaves everything at the TOML defaults.
SCALES = {
    "smoke": {},
    "scaled": {
        "spectral-norm": dict(x=[("let n = 100", "let n = 1000")], c_defines=["N=1000"]),
        "n-body": dict(x=[("while i < 1000 {", "while i < 20000 {")], c_defines=["STEPS=20000"]),
        "binary-trees": dict(x=[("let max_depth = 10", "let max_depth = 16")], c_defines=["MAX_DEPTH=16"]),
        "fannkuch-redux": dict(
            x=[("fannkuch(7)", "fannkuch(10)"), ("Pfannkuchen(7)", "Pfannkuchen(10)")],
            c_defines=["N=10"],
        ),
        "mandelbrot": dict(
            x=[
                ("while y < 40 {", "while y < 400 {"),
                ("while x < 40 {", "while x < 400 {"),
                ("2.5 / 39.0", "2.5 / 399.0"),
            ],
            c_defines=["SIZE=400"],
        ),
        "fasta": dict(
            x=[
                ("alu, 1000)", "alu, 2500)"),
                ("iub_probs, 1000", "iub_probs, 2500"),
                ("homo_probs, 1000", "homo_probs, 2500"),
            ],
            c_defines=["N_BASES=2500"],
        ),
        # stdin-driven: values are (num sequence lines, chars per line).
        "k-nucleotide": dict(stdin=(5000, 60)),
        "reverse-complement": dict(stdin=(1000, 60)),
        "regex-redux": dict(stdin=(2000, 60)),
        "pidigits": dict(x=[("let n = 27", "let n = 2000")], c_defines=["N_DIGITS=2000"]),
    },
}

BENCHMARKS = [
    "binary-trees", "fannkuch-redux", "fasta", "k-nucleotide",
    "mandelbrot", "n-body", "pidigits", "regex-redux",
    "reverse-complement", "spectral-norm",
]

BACKENDS = ("zig", "native")


def fatal(msg: str) -> "NoReturn":
    print(f"bench.py: {msg}", file=sys.stderr)
    raise SystemExit(2)


def have(cmd: str) -> bool:
    return shutil.which(cmd) is not None


def run(cmd, *, stdin=None, timeout=900, cwd=None):
    t0 = time.perf_counter()
    try:
        r = subprocess.run(
            cmd, capture_output=True, text=True, input=stdin,
            timeout=timeout, cwd=cwd,
            encoding="utf-8", errors="replace",
        )
        return time.perf_counter() - t0, r.returncode, r.stdout, r.stderr
    except subprocess.TimeoutExpired:
        return time.perf_counter() - t0, 124, "", "timeout"


def best_of(exe: pathlib.Path, stdin, repeat: int, timeout: int):
    """Return (best_seconds, failure_or_None, stdout_of_best_run)."""
    best = float("inf")
    out = ""
    for _ in range(max(1, repeat)):
        t, rc, o, e = run([str(exe)], stdin=stdin, timeout=timeout)
        best = min(best, t)
        out = o
        if rc != 0:
            return best, f"rc={rc} stderr={e[-300:]!r}", o
    return best, None, out


def make_stdin(lines: int, width: int = 60, seed: int = 42) -> str:
    """Deterministic FASTA-like input shared by the stdin-driven benchmarks.

    The C references stop reading at a blank line (as the Benchmarks Game
    inputs do), so no blank lines are emitted; record headers are inserted
    every 500 lines so reverse-complement also exercises record handling.
    """
    st = [seed]
    kinds = "ACGT"

    def nxt() -> int:
        st[0] = (st[0] * 3877 + 29573) % 139968
        return st[0]

    rows = [">THREE Homo sapiens frequency"]
    for i in range(lines):
        if i and i % 500 == 0:
            rows.append(f">record{i}")
        rows.append("".join(kinds[(nxt() * 4) // 139968] for _ in range(width)))
    return "\n".join(rows) + "\n"


def load_toml(name: str) -> dict:
    with open(TOML_DIR / f"{name}.toml", "rb") as f:
        return tomllib.load(f)


def scaled_source(name: str, scale: str) -> str:
    data = load_toml(name)
    src = data["source"]
    for old, new in SCALES[scale].get(name, {}).get("x", []):
        if old not in src:
            fatal(f"{name}: scale substitution {old!r} not found (benchmark changed?)")
        src = src.replace(old, new)
    return src


def stdin_for(name: str, scale: str):
    """TOML stdin for smoke; synthesised deterministic input for scaled."""
    data = load_toml(name)
    if scale == "smoke":
        return data.get("stdin")
    spec = SCALES[scale].get(name, {})
    if "stdin" in spec and spec["stdin"]:
        lines, width = spec["stdin"]
        return make_stdin(lines, width)
    return data.get("stdin")


def build_c(name: str, scale: str, td: pathlib.Path) -> pathlib.Path:
    cc = ["zig", "cc"] if have("zig") else ["cc"]
    defines = SCALES[scale].get(name, {}).get("c_defines", [])
    src = C_DIR / f"{name}.c"
    exe = td / f"{name}_c{EXE_SUFFIX}"
    cmd = [*cc, "-O2", "-w", str(src), "-o", str(exe), "-lm", *[f"-D{d}" for d in defines]]
    _, rc, _, err = run(cmd)
    if rc != 0:
        fatal(f"{name}: C build failed:\n{err[-600:]}")
    return exe


def build_x(name: str, backend: str, scale: str, td: pathlib.Path, cli: pathlib.Path) -> pathlib.Path:
    src = td / f"{name}.x"
    src.write_text(scaled_source(name, scale), encoding="utf-8")
    out = td / f"{name}_{backend}"
    _, rc, _, err = run([str(cli), "compile", str(src), "-o", str(out), "--target", backend])
    if rc != 0:
        fatal(f"{name}/{backend}: X compile failed:\n{err[-600:]}")
    exe = pathlib.Path(str(out) + EXE_SUFFIX)
    return exe if exe.exists() else out


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--scale", choices=sorted(SCALES), default="scaled")
    ap.add_argument("--backends", nargs="+", default=list(BACKENDS), choices=list(BACKENDS))
    ap.add_argument("--benchmarks", nargs="*", default=BENCHMARKS, choices=BENCHMARKS)
    ap.add_argument("--repeat", type=int, default=3, help="best-of-N timing runs (default 3)")
    ap.add_argument("--timeout", type=int, default=900)
    ap.add_argument("--cli", default=str(DEFAULT_CLI))
    ap.add_argument("--json", metavar="PATH", help="write machine-readable results")
    ap.add_argument("--enforce", type=float, metavar="RATIO",
                    help="exit 1 if any backend exceeds this multiple of C")
    args = ap.parse_args()

    cli = pathlib.Path(args.cli)
    if not cli.exists():
        fatal(f"CLI not found at {cli}; build with: cd tools/x-cli && cargo build --release")
    if not have("zig"):
        fatal("zig is required (C reference builds and the zig backend link step)")

    results: dict[str, dict] = {}
    failures = 0
    print(f"{'benchmark':22}{'C(ms)':>10}" + "".join(f"{b:>18}" for b in args.backends) + "  outputs")
    print("-" * (32 + 18 * len(args.backends) + 10))

    with tempfile.TemporaryDirectory(prefix="xbench-") as td_raw:
        td = pathlib.Path(td_raw)
        for name in args.benchmarks:
            data = load_toml(name)
            stdin = stdin_for(name, args.scale)
            cexe = build_c(name, args.scale, td)
            cbest, cerr, cout = best_of(cexe, stdin, args.repeat, args.timeout)
            if cerr:
                print(f"{name:22} C run failed: {cerr}")
                failures += 1
                continue

            row: dict = {"scale": args.scale, "c_ms": round(cbest * 1000, 2), "backends": {}}
            cells = f"{cbest * 1000:10.1f}"
            matches = []
            for backend in args.backends:
                try:
                    exe = build_x(name, backend, args.scale, td, cli)
                except SystemExit:
                    row["backends"][backend] = {"failed": "compile"}
                    cells += f"{'FAIL(compile)':>18}"
                    failures += 1
                    continue
                xbest, xerr, xout = best_of(exe, stdin, args.repeat, args.timeout)
                if xerr:
                    row["backends"][backend] = {"failed": "run", "detail": xerr}
                    cells += f"{'FAIL(run)':>18}"
                    failures += 1
                    continue
                match = xout == cout
                ratio = xbest / cbest if cbest else 0.0
                row["backends"][backend] = {
                    "ms": round(xbest * 1000, 2),
                    "ratio": round(ratio, 3),
                    "output_match": match,
                }
                cells += f"{xbest * 1000:10.1f}({ratio:4.2f}x)"
                matches.append(f"{backend}:{'ok' if match else 'MISMATCH'}")
                if not match:
                    failures += 1
            results[name] = row
            print(f"{name:22}{cells}  {' '.join(matches)}")
            sys.stdout.flush()

    if args.json:
        pathlib.Path(args.json).write_text(json.dumps(results, indent=2), encoding="utf-8")
        print(f"\nresults written to {args.json}")

    # Markdown summary
    print("\n| benchmark | C (ms) | " + " | ".join(f"{b} (x C)" for b in args.backends) + " |")
    print("|---|---|" + "---|" * len(args.backends))
    for name, row in results.items():
        c = f"{row['c_ms']:.1f}"
        cells = []
        for backend in args.backends:
            b = row["backends"].get(backend, {})
            cells.append(f"{b['ratio']:.2f}x" if b.get("ratio") is not None else "FAIL")
        print(f"| {name} | {c} | " + " | ".join(cells) + " |")

    if args.enforce is not None:
        over = [
            (name, backend, b["ratio"])
            for name, row in results.items()
            for backend, b in row["backends"].items()
            if b.get("ratio") is not None and b["ratio"] > args.enforce
        ]
        for name, backend, ratio in over:
            print(f"ENFORCE: {name}/{backend} = {ratio:.2f}x > {args.enforce}x", file=sys.stderr)
        if over:
            failures += len(over)

    if failures:
        print(f"\n{failures} failure(s)", file=sys.stderr)
        return 1
    print("\nall outputs match the C reference")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
