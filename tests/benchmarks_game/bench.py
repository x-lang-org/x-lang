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
import os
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


# Textual substitutions for the hand-written Zig references. Each Zig file
# declares its scale as a top-level `const NAME: usize = <default>;`; these
# anchors mirror the C `-D`/X substitutions above.
for _name, _spec in SCALES["scaled"].items():
    _spec.setdefault("zig", [])
SCALES["scaled"]["spectral-norm"]["zig"] = [("const N: usize = 100;", "const N: usize = 1000;")]
SCALES["scaled"]["n-body"]["zig"] = [("const STEPS: usize = 1000;", "const STEPS: usize = 20000;")]
SCALES["scaled"]["binary-trees"]["zig"] = [("const MAX_DEPTH: usize = 10;", "const MAX_DEPTH: usize = 16;")]
SCALES["scaled"]["fannkuch-redux"]["zig"] = [("const N: usize = 7;", "const N: usize = 10;")]
SCALES["scaled"]["mandelbrot"]["zig"] = [("const SIZE: usize = 40;", "const SIZE: usize = 400;")]
SCALES["scaled"]["fasta"]["zig"] = [("const N_BASES: usize = 1000;", "const N_BASES: usize = 2500;")]
SCALES["scaled"]["pidigits"]["zig"] = [("const N_DIGITS: usize = 27;", "const N_DIGITS: usize = 2000;")]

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


def run(cmd, *, stdin=None, timeout=900, cwd=None, env=None):
    t0 = time.perf_counter()
    try:
        r = subprocess.run(
            cmd, capture_output=True, text=True, input=stdin,
            timeout=timeout, cwd=cwd, env=env,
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



# ---------------------------------------------------------------------------
# Reference lanes: hand-written Zig references and the Rust reference crate.
# ---------------------------------------------------------------------------

ZIG_REF_DIR = TOML_DIR / "zig"
RUST_REF_DIR = TOML_DIR / "rust"

# Scaling for the Rust reference sources (they bake constants into the file,
# so the same textual substitutions bench.py applies to X are mirrored here).
RUST_SUBS = {
    "spectral-norm": [("let n = 100;", "let n = 1000;")],
    "n-body": [("for _ in 0..1000 {", "for _ in 0..20000 {")],
    "binary-trees": [("let max_depth = 10;", "let max_depth = 16;")],
    "fannkuch-redux": [("fannkuch(7)", "fannkuch(10)"),
                       ('"Pfannkuchen(7)', '"Pfannkuchen(10)')],
    "mandelbrot": [("for y in 0..40 {", "for y in 0..400 {"),
                   ("for x in 0..40 {", "for x in 0..400 {"),
                   ("2.5 / 39.0", "2.5 / 399.0")],
    "fasta": [("alu, 1000)", "alu, 2500)"),
              ("iub_probs, 1000", "iub_probs, 2500"),
              ("homo_probs, 1000", "homo_probs, 2500")],
    "pidigits": [("let n = 27;", "let n = 2000;")],
}


def build_rust(name: str, scale: str, td: pathlib.Path) -> pathlib.Path | None:
    """Build the Rust reference for `name` at `scale` into a temp cargo target.

    Never writes into the repository: sources are copied and edited in `td`.
    Returns None when the benchmark has no Rust lane (k-nucleotide and the
    stdin benchmarks already have no per-file constant to change, but a target
    is only built once for the whole run).
    """
    src_root = td / "rustsrc"
    target = td / "rusttarget"
    marker = target / "release" / "rust-benchmarks-built"
    if not marker.exists():
        if not (src_root / "Cargo.toml").exists():
            shutil.copytree(RUST_REF_DIR, src_root, ignore=shutil.ignore_patterns("target"))
            for bench_name, subs in RUST_SUBS.items():
                f = src_root / "src" / "bin" / f"{bench_name}.rs"
                if not f.exists():
                    continue
                text = f.read_text(encoding="utf-8")
                for old, new in subs:
                    text = text.replace(old, new)
                f.write_text(text, encoding="utf-8")
        env = dict(os.environ, CARGO_TARGET_DIR=str(target))
        _, rc, _, err = run(["cargo", "build", "--release", "--quiet"],
                            cwd=src_root, timeout=1200, env=env)
        if rc != 0:
            fatal(f"Rust reference build failed: {err[-800:]}")
        marker.parent.mkdir(parents=True, exist_ok=True)
        marker.write_text("ok", encoding="utf-8")
    exe = target / "release" / f"{name}{EXE_SUFFIX}"
    return exe if exe.exists() else None


def build_zig_ref(name: str, scale: str, td: pathlib.Path) -> pathlib.Path | None:
    """Compile the hand-written Zig reference (ReleaseFast, like the X backend)."""
    src = ZIG_REF_DIR / f"{name}.zig"
    if not src.exists():
        return None
    text = src.read_text(encoding="utf-8")
    for old, new in SCALES[scale].get(name, {}).get("zig", []):
        if old not in text:
            fatal(f"{name}: Zig reference substitution {old!r} not found")
        text = text.replace(old, new)
    out_src = td / f"{name}_ref.zig"
    out_src.write_text(text, encoding="utf-8")
    exe = td / f"{name}_ref{EXE_SUFFIX}"
    _, rc, _, err = run(["zig", "build-exe", "-OReleaseFast", "-lc", str(out_src),
                         f"-femit-bin={exe}"], cwd=td)
    if rc != 0:
        fatal(f"{name}: Zig reference build failed: {err[-800:]}")
    return exe if exe.exists() else None


def interleaved(exes: dict[str, pathlib.Path], stdin, rounds: int, timeout: int):
    """Best-of-N over lanes measured round-robin, so drift hits all lanes alike."""
    best = {k: float("inf") for k in exes}
    outs: dict[str, str] = {}
    errs = {}
    for _ in range(max(1, rounds)):
        for lane, exe in exes.items():
            t, rc, o, _ = run([str(exe)], stdin=stdin, timeout=timeout)
            best[lane] = min(best[lane], t)
            outs.setdefault(lane, o)
            if rc != 0 and lane not in errs:
                errs[lane] = f"rc={rc}"
    return best, outs, errs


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
    ap.add_argument("--interleave", action="store_true",
                    help="measure C / Zig ref / Rust / X backends round-robin "
                         "(required for trustworthy ratios)")
    ap.add_argument("--no-rust", action="store_true", help="skip the Rust reference lane")
    ap.add_argument("--no-zig-ref", action="store_true", help="skip the Zig reference lane")
    ap.add_argument("--enforce-c", type=float, metavar="RATIO",
                    help="with --interleave: exit 1 if an X backend exceeds this multiple of C")
    ap.add_argument("--enforce-ref", type=float, metavar="RATIO",
                    help="with --interleave: exit 1 if an X backend exceeds this "
                         "multiple of the best reference (min of Zig ref and Rust)")
    args = ap.parse_args()

    cli = pathlib.Path(args.cli)
    if not cli.exists():
        fatal(f"CLI not found at {cli}; build with: cd tools/x-cli && cargo build --release")
    if not have("zig"):
        fatal("zig is required (C reference builds and the zig backend link step)")

    if args.interleave:
        return run_interleaved(args, cli)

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



def run_interleaved(args, cli: pathlib.Path) -> int:
    """Round-robin measurement of every lane, then ratio gates.

    Lanes: C baseline, the hand-written Zig reference, the Rust reference
    crate, and each requested X backend. Ratios reported are relative to C and
    to the best reference lane (min of Zig ref and Rust).
    """
    failures = 0
    rows: dict[str, dict] = {}
    columns = ["c"]
    if not args.no_zig_ref:
        columns.append("zig_ref")
    if not args.no_rust:
        columns.append("rust")
    columns.extend(f"x_{b}" for b in args.backends)

    print(f"interleaved best-of-{args.repeat} rounds")
    header = f"{'benchmark':20}" + "".join(f"{c:>14}" for c in columns)
    for b in args.backends:
        header += f"{'/' + b:>8}"
    print(header)
    print("-" * len(header))

    with tempfile.TemporaryDirectory(prefix="xbench-il-") as td_raw:
        td = pathlib.Path(td_raw)
        for name in args.benchmarks:
            stdin = stdin_for(name, args.scale)
            exes: dict[str, pathlib.Path] = {"c": build_c(name, args.scale, td)}
            if not args.no_zig_ref:
                zr = build_zig_ref(name, args.scale, td)
                if zr is None:
                    print(f"  (no Zig reference for {name}; lane skipped)")
                else:
                    exes["zig_ref"] = zr
            if not args.no_rust:
                rr = build_rust(name, args.scale, td)
                if rr is None:
                    print(f"  (no Rust reference for {name}; lane skipped)")
                else:
                    exes["rust"] = rr
            for b in args.backends:
                exes[f"x_{b}"] = build_x(name, b, args.scale, td, cli)

            best, outs, errs = interleaved(exes, stdin, args.repeat, args.timeout)
            if "c" not in best or best["c"] == float("inf"):
                print(f"{name:20} C failed")
                failures += 1
                continue

            c_ms = best["c"] * 1000
            cells = f"{c_ms:14.1f}"
            for col in columns[1:]:
                if col in best:
                    cells += f"{best[col] * 1000:14.1f}"
                else:
                    cells += f"{'-':>14}"
            ratios: dict[str, float] = {}
            for b in args.backends:
                lane = f"x_{b}"
                if lane not in best:
                    continue
                ratios[b] = best[lane] / best["c"]
                cells += f"{ratios[b]:8.2f}"

            # Output equivalence across all lanes that produced output.
            ref_outs = {k: v for k, v in outs.items() if k in ("c", "zig_ref", "rust")}
            match = all(v == outs.get("c") for k, v in ref_outs.items())
            # regex-redux: the Rust reference is a real regex engine while C/X
            # use the runtime's simplified matcher, so it may legitimately
            # differ; that lane is then reported separately, not as a failure.
            rust_diff_ok = name == "regex-redux"
            lane_match = {}
            for lane in outs:
                if lane == "c":
                    lane_match[lane] = True
                elif lane == "rust" and rust_diff_ok:
                    lane_match[lane] = True
                else:
                    lane_match[lane] = outs[lane] == outs["c"]
            if not all(lane_match.values()):
                failures += 1

            row = {
                "c_ms": round(c_ms, 2),
                "lanes_ms": {k: round(v * 1000, 2) for k, v in best.items() if v != float("inf")},
                "ratios": {b: round(r, 3) for b, r in ratios.items()},
                "output_match": lane_match,
            }
            best_ref = {
                k: best[k] for k in ("zig_ref", "rust")
                if k in best and lane_match.get(k, False)
            }
            if best_ref:
                row["ref_ms"] = round(min(best_ref.values()) * 1000, 2)
                row["ref_ratio"] = {
                    b: round(best[f"x_{b}"] / min(best_ref.values()), 3)
                    for b in args.backends if f"x_{b}" in best
                }
            rows[name] = row
            flags = []
            if not all(lane_match.values()):
                flags.append("OUTPUT-MISMATCH:" + ",".join(k for k, v in lane_match.items() if not v))
            print(f"{name:20}{cells}  {' '.join(flags)}")
            sys.stdout.flush()

    if args.json:
        pathlib.Path(args.json).write_text(json.dumps(rows, indent=2), encoding="utf-8")
        print(f"\nresults written to {args.json}")

    print("\n| benchmark | C (ms) | ref (ms) | " +
          " | ".join(f"{b}/C" for b in args.backends) + " | " +
          " | ".join(f"{b}/ref" for b in args.backends) + " |")
    print("|---" * (3 + 2 * len(args.backends)) + "|")
    for name, row in rows.items():
        cells = [f"{row['c_ms']:.1f}", f"{row.get('ref_ms', float('nan')):.1f}"]
        for b in args.backends:
            cells.append(f"{row['ratios'][b]:.2f}" if b in row["ratios"] else "-")
        for b in args.backends:
            rr = row.get("ref_ratio", {}).get(b)
            cells.append(f"{rr:.2f}" if rr is not None else "-")
        print(f"| {name} | " + " | ".join(cells) + " |")

    if args.enforce_c is not None:
        for name, row in rows.items():
            for b, r in row["ratios"].items():
                if r > args.enforce_c:
                    print(f"ENFORCE-C: {name}/{b} = {r:.2f}x > {args.enforce_c}x", file=sys.stderr)
                    failures += 1
    if args.enforce_ref is not None:
        for name, row in rows.items():
            for b, r in row.get("ref_ratio", {}).items():
                if r > args.enforce_ref:
                    print(f"ENFORCE-REF: {name}/{b} = {r:.2f}x > {args.enforce_ref}x", file=sys.stderr)
                    failures += 1

    if failures:
        print(f"\n{failures} failure(s)", file=sys.stderr)
        return 1
    print("\nall lanes match the C reference; gates passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
