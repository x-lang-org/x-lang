#!/usr/bin/env python3
"""Benchmarks Game harness across ALL OCaml-compiler backends.

For every backend and every benchmark in tests/benchmarks_game/*.toml:

  1. run the program with the FIR interpreter (semantic oracle),
  2. compile it with `x_cli compile --backend <B> --no-link`,
  3. build (when needed) and run the generated program,
  4. require byte-identical outputs between (1) and (3), and require the
     TOML suite's expected output substrings in the native output.

Backends: c, x86, llvm, js, ts, zig, rust, python, java, csharp, swift,
erlang.  A backend whose toolchain is missing on this host is reported
as SKIP (its emission is still checked to produce a file); install the
toolchain to turn SKIP into PASS/FAIL.

Usage:  python3 benchmarks/run_backends.py [--only BENCH ...]
                                          [--backends B ...] [--timeout N]
Env:    X_CLI=/path/to/x_cli[.exe]
Build the compiler first:  dune build   (in compiler-ocaml/)
"""

import argparse
import os
import platform
import shutil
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

WIN = platform.system() == "Windows"
EXE = ".exe" if WIN else ""


def find_x_cli() -> Path:
    env = os.environ.get("X_CLI")
    candidates = []
    if env:
        candidates.append(Path(env))
    candidates += [
        ROOT / "_build" / "default" / "bin" / f"x_cli{EXE}",
        ROOT / "bin" / f"x_cli{EXE}",
    ]
    for c in candidates:
        if c.exists():
            return c
    raise SystemExit(
        "x_cli not found; build first with `dune build` in compiler-ocaml/ "
        f"(looked in {[str(c) for c in candidates]})"
    )


def run_cmd(cmd, inp: bytes, timeout: int, cwd=None):
    start = time.time()
    proc = subprocess.run(
        cmd,
        input=inp,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=timeout,
        cwd=cwd,
    )
    return proc.returncode, proc.stdout, proc.stderr, time.time() - start


def which(*names):
    for n in names:
        p = shutil.which(n)
        if p:
            return p
    return None


def win_to_wsl_path(p: Path) -> str:
    s = str(p).replace("\\", "/")
    if len(s) >= 2 and s[1] == ":":
        return "/mnt/" + s[0].lower() + s[2:]
    return s


def compile_x86_and_run(name, base, stdin_data, timeout):
    # the x86 backend emits a finished static ELF executable
    exe = base
    if WIN:
        wsl_exe = win_to_wsl_path(exe)
        script = f"install -m 755 {wsl_exe} /tmp/xb_{name} && /tmp/xb_{name}"
        return run_cmd(["wsl.exe", "-d", "Ubuntu", "--", "bash", "-lc", script],
                       stdin_data, timeout)
    os.chmod(exe, 0o755)
    return run_cmd([str(exe)], stdin_data, timeout)


# Each backend: (artifact suffix after --no-link -o BASE, toolchain probe,
# build+run function(base, stdin, timeout, tmp) -> (rc, out, err, secs))
def runner_c(name, base, stdin_data, timeout, tmp):
    src = Path(str(base) + ".c")
    exe = Path(str(base) + "_bin")
    cc = which("cc", "gcc", "x86_64-w64-mingw32-gcc") or "cc"
    rc, _o, err, t = run_cmd([cc, "-O2", "-o", str(exe), str(src), "-lm"], b"", timeout)
    if rc != 0:
        return rc, b"", err, t
    return run_cmd([str(exe)], stdin_data, timeout)


def runner_x86(name, base, stdin_data, timeout, tmp):
    return compile_x86_and_run(name, base, stdin_data, timeout)


def runner_llvm(name, base, stdin_data, timeout, tmp):
    src = Path(str(base) + ".ll")
    exe = Path(str(base) + "_bin")
    rt = Path(str(base) + ".xruntime.c")
    rc, _o, err, t = run_cmd(
        ["zig", "cc", "-O2", "-o", str(exe), str(src), str(rt), "-lm"],
        b"", timeout)
    if rc != 0:
        return rc, b"", err, t
    return run_cmd([str(exe)], stdin_data, timeout)


def runner_js(name, base, stdin_data, timeout, tmp):
    return run_cmd(["node", str(base) + ".js"], stdin_data, timeout)


def runner_ts(name, base, stdin_data, timeout, tmp):
    return run_cmd(["bun", "run", str(base) + ".ts"], stdin_data, timeout)


def runner_python(name, base, stdin_data, timeout, tmp):
    return run_cmd(["python3", str(base) + ".py"], stdin_data, timeout)


def runner_rust(name, base, stdin_data, timeout, tmp):
    exe = Path(str(base) + "_bin")
    rc, _o, err, t = run_cmd(
        ["rustc", "-O", str(base) + ".rs", "-o", str(exe), "--edition", "2021"],
        b"", timeout)
    if rc != 0:
        return rc, b"", err, t
    return run_cmd([str(exe)], stdin_data, timeout)


def runner_zig(name, base, stdin_data, timeout, tmp):
    rc, _o, err, t = run_cmd(
        ["zig", "build-exe", str(base) + ".zig", "-O", "ReleaseFast",
         "-femit-bin=" + str(base) + "_bin"],
        b"", timeout, cwd=str(tmp))
    if rc != 0:
        return rc, b"", err, t
    return run_cmd([str(base) + "_bin"], stdin_data, timeout)


def runner_java(name, base, stdin_data, timeout, tmp):
    src = Path(str(base) + ".java")
    exe_src = tmp / "Main.java"
    shutil.copyfile(src, exe_src)
    rc, _o, err, t = run_cmd(["javac", "-d", str(tmp), str(exe_src)], b"", timeout)
    if rc != 0:
        return rc, b"", err, t
    return run_cmd(["java", "-cp", str(tmp), "Main"], stdin_data, timeout)


def runner_csharp(name, base, stdin_data, timeout, tmp):
    proj = tmp / "csproj_run"
    proj.mkdir(exist_ok=True)
    shutil.copyfile(Path(str(base) + ".cs"), proj / "Program.cs")
    csproj = proj / "xprog.csproj"
    csproj.write_text(
        '<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup>'
        "<OutputType>Exe</OutputType><TargetFramework>net10.0</TargetFramework>"
        "<Nullable>disable</Nullable><ImplicitUsings>disable</ImplicitUsings>"
        "</PropertyGroup></Project>")
    rc, _o, err, t = run_cmd(
        ["dotnet", "run", "--project", str(csproj), "-c", "Release"],
        stdin_data, timeout)
    return rc, _o, err, t


def runner_swift(name, base, stdin_data, timeout, tmp):
    src = Path(str(base) + ".swift")
    swift = which("swift")
    if swift:
        return run_cmd(["swift", str(src)], stdin_data, timeout)
    if WIN:
        wsl_src = win_to_wsl_path(src)
        script = (
            "export LD_LIBRARY_PATH=/tmp/swift-root/lib/usr/libexec/swift/lib/swift/linux:"
            "/tmp/swift-root/main/usr/libexec/swift/lib/swift/linux:"
            "/tmp/swift-root/main/usr/libexec/swift/lib:"
            "/tmp/swift-root/lib/usr/libexec/swift/lib; "
            f"/tmp/swift-root/main/usr/libexec/swift/bin/swift {wsl_src}"
        )
        return run_cmd(
            ["wsl.exe", "-d", "Ubuntu", "--", "bash", "-lc", script],
            stdin_data,
            timeout,
        )
    return run_cmd(["swift", str(src)], stdin_data, timeout)


def runner_erlang(name, base, stdin_data, timeout, tmp):
    src = Path(str(base) + ".erl")
    # erlc requires the file name to match the module name (xprog)
    staged = tmp / "xprog.erl"
    shutil.copyfile(src, staged)
    rc, _o, err, t = run_cmd(["erlc", "-o", str(tmp), str(staged)], b"", timeout)
    if rc != 0:
        return rc, b"", err, t
    return run_cmd(
        ["erl", "-noshell", "-pa", str(tmp), "-s", "xprog", "main_entry",
         "-s", "init", "stop"],
        stdin_data, timeout)


BACKENDS = {
    # name: (suffix, probe_cmds, runner or None, link_cmd for driver or None)
    "c": (".c", ["cc", "gcc", "x86_64-w64-mingw32-gcc"], runner_c),
    "x86": ("", ["wsl.exe"] if WIN else [], runner_x86),
    "llvm": (".ll", ["zig"], runner_llvm),
    "js": (".js", ["node"], runner_js),
    "ts": (".ts", ["bun"], runner_ts),
    "zig": (".zig", ["zig"], runner_zig),
    "rust": (".rs", ["rustc"], runner_rust),
    "python": (".py", ["python3"], runner_python),
    "java": (".java", ["javac"], runner_java),
    "csharp": (".cs", ["dotnet"], runner_csharp),
    "swift": (".swift", ["swift"] if not WIN else ["swift", "wsl.exe"], runner_swift),
    "erlang": (".erl", ["erlc", "erl"], runner_erlang),
}


def check_case(backend, name, x_cli, timeout, tmp):
    suffix, probes, runner = BACKENDS[backend]
    toml_path = SUITE_DIR / f"{name}.toml"
    src = HERE / f"{name}.x"
    spec = tomllib.loads(toml_path.read_text())
    stdin_data = spec.get("stdin", "").encode()
    expected = spec["expect"]["runtime"]["output_contains"]

    # 1. interpreter (oracle)
    try:
        rc_i, out_i, err_i, t_i = run_cmd([str(x_cli), "run", str(src)], stdin_data, timeout)
    except subprocess.TimeoutExpired:
        return "FAIL", f"interpreter timed out after {timeout}s"
    if rc_i != 0:
        return "FAIL", f"interpreter exited {rc_i}: {err_i.decode(errors='replace')[:300]}"

    # 2. compile with the backend (x86 emits a finished executable, so it
    #    must not be asked for a link-less object)
    base = tmp / f"{backend}_{name}"
    compile_cmd = [str(x_cli), "compile", str(src), "--backend", backend,
                   "-o", str(base)]
    if backend != "x86":
        compile_cmd.insert(-2, "--no-link")
    try:
        rc_c, _oc, err_c, t_c = run_cmd(compile_cmd, b"", timeout)
    except subprocess.TimeoutExpired:
        return "FAIL", "compile timed out"
    if rc_c != 0:
        return "FAIL", f"compile failed ({rc_c}): {err_c.decode(errors='replace')[:500]}"
    artifact = Path(str(base) + suffix)
    if not artifact.exists():
        return "FAIL", f"backend did not produce {artifact}"

    # 3. toolchain probe (an empty probe list means "always available")
    if probes and not any(which(p) for p in probes):
        return "SKIP", f"emitted {artifact.name}; toolchain {probes} not on PATH"

    # 4. build + run natively
    try:
        rc_n, out_n, err_n, t_n = runner(name, base, stdin_data, timeout, tmp)
    except subprocess.TimeoutExpired:
        return "FAIL", "native build/run timed out"
    except Exception as exc:
        return "FAIL", f"exception: {exc!r}"
    if rc_n != 0:
        return "FAIL", f"native exited {rc_n}: {err_n.decode(errors='replace')[:500]}"

    # 5. differential equality + expected substrings
    out_i = out_i.replace(b"\r\n", b"\n")
    out_n = out_n.replace(b"\r\n", b"\n")
    if out_i != out_n:
        return "FAIL", (
            "interpreter/native output mismatch\n"
            f"--- interpreter ({len(out_i)} bytes) ---\n{out_i[:400]!r}\n"
            f"--- native ({len(out_n)} bytes) ---\n{out_n[:400]!r}")
    text = out_n.decode(errors="replace")
    missing = [e for e in expected if e not in text]
    if missing:
        return "FAIL", f"missing expected substrings {missing!r} in output {text[:300]!r}"
    return "PASS", f"interp {t_i:.2f}s, compile {t_c:.2f}s, native {t_n:.2f}s, {len(out_n)} bytes"


def main() -> int:
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", nargs="*", default=None)
    ap.add_argument("--backends", nargs="*", default=None)
    ap.add_argument("--timeout", type=int, default=300)
    args = ap.parse_args()

    x_cli = find_x_cli()
    cases = args.only or CASES
    backends = args.backends or list(BACKENDS.keys())
    tally = {}
    failures = 0
    with tempfile.TemporaryDirectory(prefix="x_backends_") as td:
        tmp = Path(td)
        for backend in backends:
            passed = skipped = total = 0
            for name in cases:
                total += 1
                try:
                    status, detail = check_case(backend, name, x_cli, args.timeout, tmp)
                except Exception as exc:
                    status, detail = "FAIL", f"exception: {exc!r}"
                if status == "PASS":
                    passed += 1
                elif status == "SKIP":
                    skipped += 1
                else:
                    failures += 1
                print(f"{status} [{backend}] {name}: {detail}", flush=True)
            tally[backend] = (passed, skipped, total)
            print(f"== {backend}: {passed}/{total} passed, {skipped} skipped ==",
                  flush=True)
    print("\nSummary:")
    for b, (p, s, t) in tally.items():
        print(f"  {b}: {p}/{t} passed" + (f" ({s} skipped: toolchain missing)" if s else ""))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
