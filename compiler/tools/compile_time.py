#!/usr/bin/env python3
"""Measure X compiler emit-C and `x run` timings for representative inputs.

Run with:  python -I compiler/tools/compile_time.py [--repeats N]

The "emit-c" timing runs `x build --emit-c` with a stub C compiler so it
measures the OCaml frontend + XIR lowering + C codegen + writing the C file.
The "x run" timing measures the full compile + real C compile + program run.
Every timing is the median of --repeats runs (default 3).
"""

from __future__ import annotations

import argparse
import ctypes
import hashlib
import os
import pathlib
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parents[2]
COMPILER = ROOT / "compiler" / "_build" / "default" / "bin" / "x.exe"
RUNTIME_SOURCE = ROOT / "compiler" / "lib" / "runtime_source.ml"
UNICODE_DATA = ROOT / "compiler" / "lib" / "unicode_data.ml"

HELLO_SOURCE = 'function main() {\n    print("hello")\n}\n'

INPUTS = [
    ("hello", None),
    ("core_test", ROOT / "test" / "stdlib" / "core_test.x"),
    ("api_extensions_test", ROOT / "test" / "stdlib" / "api_extensions_test.x"),
    ("closures_test", ROOT / "test" / "language" / "closures_test.x"),
]


def embedded_c(path: pathlib.Path) -> str:
    """Return the C source embedded in an OCaml `{xc|...|xc}` literal."""
    text = path.read_text(encoding="utf-8")
    start = text.index("{xc|") + len("{xc|")
    end = text.index("|xc}")
    return text[start:end]


def format_path_arg(path: pathlib.Path) -> str:
    """Return an absolute path usable as a single argv string on Windows."""
    return str(path.resolve())


def short_path(path: str) -> str:
    """Return a space-free Windows path for the compiler's naive --cc splitter."""
    if os.name != "nt" or " " not in path:
        return path
    buf = ctypes.create_unicode_buffer(260)
    if ctypes.windll.kernel32.GetShortPathNameW(path, buf, len(buf)):
        return buf.value
    raise SystemExit(f"cannot obtain a space-free path for {path!r}")


def run_cmd(args: list[str], *, timeout: int = 300) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        args,
        cwd=str(ROOT),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )


def measure_emit_c(
    input_path: pathlib.Path,
    tmp: pathlib.Path,
    stub_cc: str,
    repeats: int,
) -> tuple[list[float], int, int, str]:
    times: list[float] = []
    c_bytes = 0
    c_lines = 0
    digest = ""
    for i in range(repeats):
        out_c = tmp / f"emit_{input_path.stem}_{i}.c"
        out_exe = tmp / f"emit_{input_path.stem}_{i}.out"
        args = [
            str(COMPILER),
            "build",
            str(input_path),
            "--emit-c",
            str(out_c),
            "-o",
            str(out_exe),
            "--cc",
            stub_cc,
        ]
        t0 = time.perf_counter()
        res = run_cmd(args)
        t1 = time.perf_counter()
        if res.returncode != 0:
            raise SystemExit(
                f"emit-c failed for {input_path} (exit {res.returncode}):\n"
                f"{res.stdout}{res.stderr}"
            )
        data = out_c.read_bytes()
        times.append((t1 - t0) * 1000.0)
        c_bytes = len(data)
        c_lines = data.count(b"\n")
        cur = hashlib.sha256(data).hexdigest()
        if digest and cur != digest:
            raise SystemExit(f"non-deterministic C output for {input_path}")
        digest = cur
        for p in (out_c, out_exe, pathlib.Path(str(out_exe) + ".exe")):
            try:
                p.unlink()
            except FileNotFoundError:
                pass
    return times, c_bytes, c_lines, digest


def measure_run(input_path: pathlib.Path, repeats: int) -> list[float]:
    times: list[float] = []
    for _ in range(repeats):
        args = [str(COMPILER), "run", str(input_path)]
        t0 = time.perf_counter()
        res = run_cmd(args)
        t1 = time.perf_counter()
        if res.returncode != 0:
            raise SystemExit(
                f"x run failed for {input_path} (exit {res.returncode}):\n"
                f"{res.stdout}{res.stderr}"
            )
        times.append((t1 - t0) * 1000.0)
    return times


def median(values: list[float]) -> float:
    return statistics.median(values)


def percent(part: int, whole: int) -> float:
    return 100.0 * part / whole if whole else 0.0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repeats", type=int, default=3, help="runs per measurement (median)")
    ns = parser.parse_args()
    repeats = max(1, ns.repeats)

    if not COMPILER.exists():
        raise SystemExit(f"compiler binary not found: {COMPILER}")

    runtime_c = embedded_c(RUNTIME_SOURCE)
    unicode_c = embedded_c(UNICODE_DATA)
    runtime_bytes = len(runtime_c.encode("utf-8"))
    runtime_lines = runtime_c.count("\n")
    unicode_bytes = len(unicode_c.encode("utf-8"))
    unicode_lines = unicode_c.count("\n")

    with tempfile.TemporaryDirectory(prefix="x_compile_time_") as td:
        tmp = pathlib.Path(td)
        hello = tmp / "hello.x"
        hello.write_text(HELLO_SOURCE, encoding="utf-8")
        stub_py = tmp / "fake_cc.py"
        stub_py.write_text("import sys\nsys.exit(0)\n", encoding="utf-8")
        python_exe = short_path(sys.executable)
        stub_cc = f"{python_exe} {short_path(format_path_arg(stub_py))}"

        rows = []
        for name, path in INPUTS:
            input_path = hello if path is None else path
            if not input_path.exists():
                print(f"skip missing input: {input_path}", file=sys.stderr)
                continue
            emit_times, c_bytes, c_lines, digest = measure_emit_c(
                input_path, tmp, stub_cc, repeats
            )
            run_times = measure_run(input_path, repeats)
            rows.append((name, emit_times, c_bytes, c_lines, run_times, digest))

    header = (
        f"{'input':<22} {'emit-c med ms':>13} {'x run med ms':>13} "
        f"{'C bytes':>10} {'C lines':>9} {'runtime %':>9} {'unicode %':>9} {'sha256':>12}"
    )
    print(header)
    print("-" * len(header))
    for name, emit_times, c_bytes, c_lines, run_times, digest in rows:
        print(
            f"{name:<22} {median(emit_times):>13.1f} {median(run_times):>13.1f} "
            f"{c_bytes:>10} {c_lines:>9} "
            f"{percent(runtime_bytes, c_bytes):>8.1f}% "
            f"{percent(unicode_bytes, c_bytes):>8.1f}% "
            f"{digest[:12]:>12}"
        )
        print(
            f"  emit-c runs (ms): {', '.join(f'{v:.1f}' for v in emit_times)} | "
            f"x run runs (ms): {', '.join(f'{v:.1f}' for v in run_times)}"
        )
    print()
    print(
        f"runtime_source embedded C: {runtime_bytes} bytes, {runtime_lines} lines "
        f"({percent(runtime_bytes, runtime_bytes + unicode_bytes):.1f}% of embedded runtime tables)"
    )
    print(f"unicode_data embedded C:   {unicode_bytes} bytes, {unicode_lines} lines")
    return 0


if __name__ == "__main__":
    sys.exit(main())
