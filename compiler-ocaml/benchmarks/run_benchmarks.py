#!/usr/bin/env python3
"""Benchmarks Game harness for the OCaml compiler's x86-64 native backend.

For every benchmark in tests/benchmarks_game/*.toml (the repository's
canonical suite, mirroring https://benchmarksgame-team.pages.debian.net/benchmarksgame/):

  1. run the program with the FIR interpreter (semantic oracle),
  2. compile it with the OCaml compiler's x86-64 native backend
     (x_cli compile --backend x86: XIR -> ELF64 x86-64 object, no C
     compiler involved in code generation),
  3. link the object with cc and run the native executable
     (the x86 backend targets System V / Linux; on Windows hosts the
     link+run step happens inside WSL Ubuntu),
  4. require byte-identical outputs between (1) and (3), and require the
     TOML suite's expected output substrings in the native output.

Usage:  python3 benchmarks/run_benchmarks.py [--only NAME ...] [--timeout N]
Env:    X_CLI=/path/to/x_cli[.exe]   CC=cc
Build the compiler first:  dune build   (in compiler-ocaml/)
"""

import argparse
import os
import platform
import subprocess
import sys
import tempfile
import time
import tomllib
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent  # compiler-ocaml/
REPO = ROOT.parent  # x-lang/
SUITE_DIR = REPO / "tests" / "benchmarks_game"

CASES = [
    "binary-trees",
    "fannkuch-redux",
    "fasta",
    "k-nucleotide",
    "mandelbrot",
    "n-body",
    "pidigits",
    "regex-redux",
    "reverse-complement",
    "spectral-norm",
]


def find_x_cli() -> Path:
    env = os.environ.get("X_CLI")
    candidates = []
    if env:
        candidates.append(Path(env))
    exe = ".exe" if platform.system() == "Windows" else ""
    candidates += [
        ROOT / "_build" / "default" / "bin" / f"x_cli{exe}",
        ROOT / "bin" / f"x_cli{exe}",
    ]
    for c in candidates:
        if c.exists():
            return c
    raise SystemExit(
        "x_cli not found; build first with `dune build` in compiler-ocaml/ "
        f"(looked in {[str(c) for c in candidates]})"
    )


def win_to_wsl_path(p: Path) -> str:
    s = str(p).replace("\\", "/")
    # C:/Users/... -> /mnt/c/Users/...
    if len(s) >= 2 and s[1] == ":":
        return "/mnt/" + s[0].lower() + s[2:]
    return s


def run_cmd(cmd, inp: bytes, timeout: int):
    start = time.time()
    proc = subprocess.run(
        cmd,
        input=inp,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=timeout,
    )
    return proc.returncode, proc.stdout, proc.stderr, time.time() - start


def check_case(name: str, x_cli: Path, timeout: int, tmp: Path) -> tuple[bool, str]:
    toml_path = SUITE_DIR / f"{name}.toml"
    src = HERE / f"{name}.x"
    if not src.exists():
        return False, f"missing port {src}"
    if not toml_path.exists():
        return False, f"missing suite toml {toml_path}"
    with open(toml_path, "rb") as fh:
        spec = tomllib.load(fh)
    stdin_data = spec.get("stdin", "").encode()
    expected = spec["expect"]["runtime"]["output_contains"]

    # 1. interpreter (oracle)
    try:
        rc_i, out_i, err_i, t_i = run_cmd(
            [str(x_cli), "run", str(src)], stdin_data, timeout
        )
    except subprocess.TimeoutExpired:
        return False, f"interpreter timed out after {timeout}s"
    if rc_i != 0:
        return False, f"interpreter exited {rc_i}: {err_i.decode(errors='replace')[:400]}"

    # 2. x86-64 native compile: XIR -> ELF object (no C compiler), then
    #    link with cc. The object targets System V/Linux.
    obj_base = tmp / name
    obj = Path(str(obj_base) + ".o")
    try:
        rc_c, _out_c, err_c, t_c = run_cmd(
            [str(x_cli), "compile", str(src), "--backend", "x86",
             "--no-link", "-o", str(obj_base)],
            b"",
            timeout,
        )
    except subprocess.TimeoutExpired:
        return False, f"x86 compile timed out after {timeout}s"
    if rc_c != 0:
        return False, f"x86 compile failed ({rc_c}): {err_c.decode(errors='replace')[:600]}"
    if not obj.exists():
        return False, f"x86 backend did not produce {obj}"

    # 3. link + run natively
    try:
        if platform.system() == "Windows":
            wsl_obj = win_to_wsl_path(obj)
            script = f"gcc -o /tmp/{name} {wsl_obj} -lm && /tmp/{name}"
            rc_n, out_n, err_n, t_n = run_cmd(
                ["wsl.exe", "-d", "Ubuntu", "--", "bash", "-lc", script],
                stdin_data,
                timeout,
            )
        else:
            exe = tmp / name
            rc_l, _o, err_l, _t = run_cmd(
                ["cc", "-o", str(exe), str(obj), "-lm"], b"", timeout
            )
            if rc_l != 0:
                return False, f"x86 link failed ({rc_l}): {err_l.decode(errors='replace')[:400]}"
            rc_n, out_n, err_n, t_n = run_cmd([str(exe)], stdin_data, timeout)
    except subprocess.TimeoutExpired:
        return False, f"x86 link/run timed out after {timeout}s"
    if rc_n != 0:
        return False, f"native run exited {rc_n}: {err_n.decode(errors='replace')[:400]}"

    # 4. differential equality + expected substrings
    # (the interpreter runs on the host where stdout may be CRLF-translated
    #  on Windows; line endings are not program semantics)
    out_i = out_i.replace(b"\r\n", b"\n")
    out_n = out_n.replace(b"\r\n", b"\n")
    if out_i != out_n:
        return False, (
            "interpreter/native output mismatch\n"
            f"--- interpreter ({len(out_i)} bytes) ---\n{out_i[:500]!r}\n"
            f"--- native ({len(out_n)} bytes) ---\n{out_n[:500]!r}"
        )
    text = out_n.decode(errors="replace")
    missing = [e for e in expected if e not in text]
    if missing:
        return False, f"missing expected substrings {missing!r} in output {text[:500]!r}"
    return True, f"interp {t_i:.2f}s, compile {t_c:.2f}s, native {t_n:.2f}s, {len(out_n)} bytes"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", nargs="*", default=None)
    ap.add_argument("--timeout", type=int, default=300)
    args = ap.parse_args()

    x_cli = find_x_cli()
    cases = args.only or CASES
    failures = 0
    with tempfile.TemporaryDirectory(prefix="x_benchmarks_") as td:
        tmp = Path(td)
        for name in cases:
            try:
                ok, detail = check_case(name, x_cli, args.timeout, tmp)
            except Exception as exc:  # keep going: report every case
                ok, detail = False, f"exception: {exc!r}"
            status = "PASS" if ok else "FAIL"
            if not ok:
                failures += 1
            print(f"{status} {name}: {detail}", flush=True)
    print(f"\n{len(cases) - failures}/{len(cases)} benchmarks passed "
          f"(interpreter == native, expected substrings present)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
