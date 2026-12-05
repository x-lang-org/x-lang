#!/usr/bin/env python3
"""Portable benchmark smoke test: compile each benchmarks_game case with a
backend, run it, verify the expected output, and print timings.

Works on Windows/macOS/Linux. Exit code is non-zero if any benchmark fails to
compile, exits non-zero, or misses an expected substring.
"""
import argparse
import pathlib
import subprocess
import sys
import tempfile
import time
import tomllib

ROOT = pathlib.Path(__file__).resolve().parents[2]
TOML_DIR = pathlib.Path(__file__).resolve().parent
DEFAULT_CLI = ROOT / "tools" / "target" / "release" / ("x.exe" if sys.platform == "win32" else "x")
BENCHMARKS = [
    "binary-trees", "fannkuch-redux", "fasta", "k-nucleotide", "mandelbrot",
    "n-body", "pidigits", "regex-redux", "reverse-complement", "spectral-norm",
]


def run(cmd, timeout, stdin=None, cwd=None):
    t0 = time.perf_counter()
    try:
        r = subprocess.run(cmd, capture_output=True, timeout=timeout, input=stdin, cwd=cwd)
        return time.perf_counter() - t0, r.returncode, r.stdout, r.stderr
    except subprocess.TimeoutExpired:
        return time.perf_counter() - t0, 124, b"", b"timeout"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cli", default=str(DEFAULT_CLI))
    ap.add_argument("--backend", default="zig")
    ap.add_argument("--benchmarks", nargs="*", default=BENCHMARKS)
    ap.add_argument("--repeat", type=int, default=1)
    ap.add_argument("--timeout", type=float, default=300)
    args = ap.parse_args()

    failures = 0
    print(f"{'benchmark':22} {'compile(s)':>10} {'run(s)':>10} {'rc':>4}  status")
    for name in args.benchmarks:
        data = tomllib.loads((TOML_DIR / f"{name}.toml").read_text(encoding="utf-8"))
        expected = data.get("expect", {}).get("runtime", {}).get("output_contains", [])
        stdin = data.get("stdin")
        stdin_b = stdin.encode() if isinstance(stdin, str) else stdin
        with tempfile.TemporaryDirectory() as td:
            td = pathlib.Path(td)
            src = td / "bench.x"
            src.write_text(data["source"], encoding="utf-8")
            out = td / "bench"
            ct, rc, _, err = run(
                [args.cli, "compile", str(src), "-o", str(out), "--target", args.backend],
                timeout=args.timeout,
            )
            if rc != 0:
                print(f"{name:22} {ct:10.2f} {'-':>10} {rc:4}  compile failed: {err[-200:]!r}")
                failures += 1
                continue
            exe = out.with_suffix(".exe") if sys.platform == "win32" else out
            if not exe.exists():
                exe = out
            best = float("inf")
            out_b = b""
            for _ in range(max(1, args.repeat)):
                rt, rc, out_b, se = run([str(exe)], timeout=args.timeout, stdin=stdin_b)
                best = min(best, rt)
                if rc != 0:
                    break
            text = out_b.decode("utf-8", "replace")
            missing = [s for s in expected if s not in text]
            ok = rc == 0 and not missing
            status = "ok" if ok else f"FAIL missing={missing!r} stderr={se[-120:]!r}"
            print(f"{name:22} {ct:10.2f} {best:10.3f} {rc:4}  {status}")
            if not ok:
                failures += 1

    if failures:
        print(f"\n{failures} benchmark(s) failed")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
