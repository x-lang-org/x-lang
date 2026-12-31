#!/usr/bin/env python3
"""Bootstrap verification for the stage1 X compiler (stdlib only).

Usage (from anywhere):
    python -I compiler/stage1/tools/bootstrap_check.py
    python -I compiler/stage1/tools/bootstrap_check.py --legacy-c

Default (zero-C) mode verifies, in a temporary directory:
1. Stage 0 (`--native`, zero C) compiles `stage1_main.x` into `stage1.exe`.
2. `stage1.exe` emits `s1.xir` and `s1.ll` from `stage1_main.x` directly.
3. `clang -x ir -O3` compiles `s1.ll` into `stage2.exe` (zero C).
4. `stage2.exe` re-emits `s2.xir` and `s2.ll`; the script verifies
   `sha256(s1.xir) == sha256(s2.xir)` and `sha256(s1.ll) == sha256(s2.ll)`.

`--legacy-c` instead runs the previous C23 `emit-c` fixed-point comparison
(stage0 C vs stage1 C vs stage1' C).

The legacy C mode verifies, in a temporary directory:

1. stage0 (`compiler/_build/default/bin/x.exe`) builds
   `compiler/stage1/src/stage1_main.x` with `X_STDLIB=compiler/stage1/src`
   into a native stage1 executable, also saving stage0's `--emit-c` output.
1b. CLI parity: the stage1 executable's `version --short`, `help`, `env`,
   `check` (human and JSON, positive and negative fixtures) are compared with
   stage0's `x` command (line endings normalized to LF; plain `version` is a
   documented stage1 exception).
2. Differential emit-c: stage1's `emit-c` output is compared byte-for-byte
   with stage0's `x build --emit-c` output on all positive
   `compiler/tests/lower_codegen/fixtures/positive/*.x` fixtures and the
   `test/language/*_test.x` programs.
3. Fixed point: stage1 runs `emit-c` on `stage1_main.x` itself; the C must be
   byte-identical to stage0's C.  That C is compiled with the same C compiler
   recipe stage0 uses; the resulting stage1' executable must print `version`,
   emit byte-identical C for `stage1_main.x` (stage1 vs stage1')[1] and for
   every fixture/language program compared in step 2, and produce identical
   `xir` output to stage0 for one fixture.

[1] "stage1 vs stage1'" fixed point: `stage1_by_stage1.c` is produced by the
stage1 executable built from stage0's C; `stage1_by_stage1_again.c` is
produced by the stage1' executable built from stage1's C.  Both are compared
against stage0's C as well.

The script prints sizes, timings and SHA-256 digests, uses generous timeouts
(1800 s by default for every subprocess), and exits 0 only when every check
passes.  It does not modify the repository.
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
import time

HERE = pathlib.Path(__file__).resolve().parent
STAGE1 = HERE.parent
ROOT = STAGE1.parents[1]
SRC = STAGE1 / "src"
MAIN_SRC = SRC / "stage1_main.x"
FIXTURES = ROOT / "compiler" / "tests" / "lower_codegen" / "fixtures" / "positive"
LANGUAGE_TESTS = [
    ROOT / "test" / "language" / "closures_test.x",
    ROOT / "test" / "language" / "concurrency_test.x",
    ROOT / "test" / "language" / "control_flow_test.x",
    ROOT / "test" / "language" / "exceptions_test.x",
    ROOT / "test" / "language" / "runtime_primitives_test.x",
]
DEFAULT_TIMEOUT = 1800
EXE_SUFFIX = ".exe" if os.name == "nt" else ""
NEGATIVE_FIXTURE = FIXTURES.parent / "negative" / "unknown_name.x"
ERROR_HEADER_RE = re.compile(r"^(.*):(\d+):(\d+): error: (.*)$")
CLI_HELP_COMMANDS = ("emit-c", "xir", "check", "env", "version", "help")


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


def run_cmd(argv, *, cwd=ROOT, env=None, timeout=DEFAULT_TIMEOUT):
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
        raise SystemExit(f"timeout after {timeout}s: {argv[0]} {' '.join(str(a) for a in argv[1:3])}") from exc


def tail(data: bytes, limit: int = 1600) -> str:
    text = data.decode("utf-8", errors="replace").replace("\r\n", "\n")
    return text[-limit:]


def norm_bytes(data: bytes) -> bytes:
    return data.replace(b"\r\n", b"\n").replace(b"\r", b"\n")


def norm_text(data: bytes) -> str:
    return norm_bytes(data).decode("utf-8", errors="replace")


def parse_error_header(text: str):
    lines = text.split("\n")
    match = ERROR_HEADER_RE.match(lines[0]) if lines else None
    if match is None:
        return None
    return int(match.group(2)), int(match.group(3)), match.group(4), lines


def env_keys(data: bytes):
    keys: list[str] = []
    for line in norm_text(data).split("\n"):
        if not line:
            continue
        if "=" not in line:
            return None
        keys.append(line.split("=", 1)[0])
    return keys


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def first_diff(a: bytes, b: bytes) -> str:
    limit = min(len(a), len(b))
    index = next((i for i in range(limit) if a[i] != b[i]), limit)
    if index == limit and len(a) == len(b):
        return "identical"
    line = a[:index].count(b"\n") + 1
    start = max(0, index - 80)
    return (
        f"first mismatch at byte {index} (line {line}): "
        f"stage0={a[start:index + 80]!r} other={b[start:index + 80]!r}"
    )


def with_x_stdlib(base: dict[str, str]) -> dict[str, str]:
    env = dict(base)
    env["X_STDLIB"] = str(SRC)
    return env


def without_x_stdlib(base: dict[str, str]) -> dict[str, str]:
    env = dict(base)
    env.pop("X_STDLIB", None)
    return env


def noop_cc() -> str:
    return "cmd /c exit 0" if os.name == "nt" else "true"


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


def build_stage1_with_stage0(xbin: pathlib.Path, tmp: pathlib.Path, timeout: int):
    exe = tmp / ("stage1_by_stage0" + EXE_SUFFIX)
    c_file = tmp / "stage1_by_stage0.c"
    env = with_x_stdlib(os.environ)
    start = time.perf_counter()
    proc = run_cmd(
        [xbin, "build", "--legacy-c", MAIN_SRC, "--emit-c", c_file, "-o", exe],
        cwd=ROOT,
        env=env,
        timeout=timeout,
    )
    elapsed = time.perf_counter() - start
    if proc.returncode != 0 or not exe.exists() or not c_file.exists():
        raise SystemExit(
            f"stage0 failed to build {MAIN_SRC.name} (rc={proc.returncode}, "
            f"emit-c={c_file.exists()}, exe={exe.exists()}):\n"
            + tail(proc.stdout + proc.stderr)
        )
    c_bytes = c_file.read_bytes()
    print(
        f"  stage0 build ok in {elapsed:.2f}s: C={len(c_bytes)} bytes "
        f"(sha256 {sha256(c_bytes)[:16]}...), exe={exe.stat().st_size} bytes",
        flush=True,
    )
    return exe, c_file, c_bytes


def emit_c_with_stage0(xbin: pathlib.Path, source: pathlib.Path, out_c: pathlib.Path,
                       env: dict[str, str], timeout: int, tmp: pathlib.Path):
    stub_exe = tmp / ("stage0_noop" + EXE_SUFFIX)
    start = time.perf_counter()
    proc = run_cmd(
        [xbin, "build", "--legacy-c", source, "--emit-c", out_c, "-o", stub_exe,
         "--cc", noop_cc()],
        cwd=ROOT,
        env=env,
        timeout=timeout,
    )
    elapsed = time.perf_counter() - start
    if proc.returncode != 0 or not out_c.exists():
        return None, elapsed, tail(proc.stdout + proc.stderr)
    return out_c.read_bytes(), elapsed, ""


def emit_c_with_stage1(stage1_exe: pathlib.Path, source: pathlib.Path, out_c: pathlib.Path,
                       env: dict[str, str], timeout: int):
    start = time.perf_counter()
    proc = run_cmd(
        [stage1_exe, "emit-c", source, "-o", out_c],
        cwd=ROOT,
        env=env,
        timeout=timeout,
    )
    elapsed = time.perf_counter() - start
    if proc.returncode != 0 or not out_c.exists():
        return None, elapsed, tail(proc.stdout + proc.stderr)
    return out_c.read_bytes(), elapsed, ""


def run_cli_parity(stage1_exe: pathlib.Path, xbin: pathlib.Path,
                   env: dict[str, str], timeout: int, note_failure,
                   tmp: pathlib.Path) -> None:
    """Validate Wave 1 CLI parity of stage1 against stage0 (LF-normalized)."""

    # version --short (plain `version` is a documented stage1 exception:
    # "x 0.1.0 (stage1 X)" instead of OCaml version text).
    s0 = run_cmd([xbin, "version", "--short"], cwd=ROOT, env=env, timeout=timeout)
    s1 = run_cmd([stage1_exe, "version", "--short"], cwd=ROOT, env=env, timeout=timeout)
    if s0.returncode != 0:
        note_failure(f"stage0 version --short failed (rc={s0.returncode}): {tail(s0.stdout + s0.stderr)}")
    elif s1.returncode != 0:
        note_failure(f"stage1 version --short failed (rc={s1.returncode}): {tail(s1.stdout + s1.stderr)}")
    elif norm_bytes(s1.stdout) != norm_bytes(s0.stdout):
        note_failure(f"version --short mismatch: stage0={norm_text(s0.stdout)!r} stage1={norm_text(s1.stdout)!r}")
    else:
        print(f"  ok version --short matches stage0 ({norm_text(s1.stdout).strip()!r})", flush=True)

    # help / no-arg usage / command help topics.  Stage1 general usage is
    # aligned with stage0's `x help` (byte-for-byte); `emit-c` is a stage1
    # command topic only (stage0's general help does not list it).
    help_res = run_cmd([stage1_exe, "help"], cwd=ROOT, env=env, timeout=timeout)
    help_text = norm_text(help_res.stdout)
    help0 = run_cmd([xbin, "help"], cwd=ROOT, env=env, timeout=timeout)
    required_tokens = ["Usage:", "xir", "check", "env", "version", "help"]
    if help_res.returncode != 0:
        note_failure(f"stage1 help failed (rc={help_res.returncode}): {tail(help_res.stdout + help_res.stderr)}")
    elif help0.returncode != 0:
        note_failure(f"stage0 help failed (rc={help0.returncode}): {tail(help0.stdout + help0.stderr)}")
    elif any(token not in help_text for token in required_tokens):
        missing = [t for t in required_tokens if t not in help_text]
        note_failure(f"stage1 help missing tokens {missing}: {help_text[:200]!r}")
    elif norm_bytes(help_res.stdout) != norm_bytes(help0.stdout):
        note_failure(
            "stage1 help differs from stage0 help: "
            f"stage0={norm_text(help0.stdout)[:200]!r} stage1={help_text[:200]!r}"
        )
    else:
        print("  ok help exits 0 and matches stage0 byte-for-byte (LF-normalized)", flush=True)

    noarg = run_cmd([stage1_exe], cwd=ROOT, env=env, timeout=timeout)
    if noarg.returncode != 0 or norm_bytes(noarg.stdout) != norm_bytes(help_res.stdout):
        note_failure(
            f"stage1 no-argument usage differs from help "
            f"(rc={noarg.returncode}, stdout={tail(noarg.stdout)!r}, stderr={tail(noarg.stderr)!r})"
        )
    else:
        print("  ok no-argument usage matches help", flush=True)

    topic_ok = True
    for cmd in ("emit-c", "xir", "check", "env", "version"):
        via_help = run_cmd([stage1_exe, "help", cmd], cwd=ROOT, env=env, timeout=timeout)
        via_flag = run_cmd([stage1_exe, cmd, "--help"], cwd=ROOT, env=env, timeout=timeout)
        text = norm_text(via_help.stdout)
        if via_help.returncode != 0 or "Usage:" not in text or cmd not in text:
            note_failure(f"stage1 help {cmd} failed (rc={via_help.returncode}): {tail(via_help.stdout + via_help.stderr)}")
            topic_ok = False
        elif via_flag.returncode != 0 or norm_bytes(via_flag.stdout) != norm_bytes(via_help.stdout):
            note_failure(
                f"stage1 {cmd} --help differs from help {cmd} "
                f"(rc={via_flag.returncode}): {tail(via_flag.stdout + via_flag.stderr)}"
            )
            topic_ok = False
    help_self = run_cmd([stage1_exe, "help", "help"], cwd=ROOT, env=env, timeout=timeout)
    help_self_text = norm_text(help_self.stdout)
    if help_self.returncode != 0 or "Usage:" not in help_self_text or "x help [command]" not in help_self_text:
        note_failure(
            f"stage1 help help failed (rc={help_self.returncode}): "
            f"{tail(help_self.stdout + help_self.stderr)}"
        )
        topic_ok = False
    if topic_ok:
        print(f"  ok command help topics ({', '.join(CLI_HELP_COMMANDS)})", flush=True)

    # env: same NAME= keys in the same order as stage0 x env.
    e0 = run_cmd([xbin, "env"], cwd=ROOT, env=env, timeout=timeout)
    e1 = run_cmd([stage1_exe, "env"], cwd=ROOT, env=env, timeout=timeout)
    keys0 = env_keys(e0.stdout) if e0.returncode == 0 else None
    keys1 = env_keys(e1.stdout) if e1.returncode == 0 else None
    if keys0 is None:
        note_failure(f"stage0 env failed (rc={e0.returncode}): {tail(e0.stdout + e0.stderr)}")
    elif e1.returncode != 0:
        note_failure(f"stage1 env failed (rc={e1.returncode}): {tail(e1.stdout + e1.stderr)}")
    elif keys1 != keys0:
        note_failure(f"env keys differ: stage0={keys0!r} stage1={keys1!r}")
    else:
        print(f"  ok env keys match stage0 ({','.join(keys1 or [])})", flush=True)

    # check on a positive fixture: silent success plus JSON success string.
    positive = FIXTURES / "mutability.x"
    if not positive.exists():
        note_failure(f"missing positive check fixture: {positive}")
    else:
        chk = run_cmd([stage1_exe, "check", positive], cwd=ROOT, env=env, timeout=timeout)
        if chk.returncode != 0 or norm_bytes(chk.stdout) != b"":
            note_failure(
                f"stage1 check positive failed (rc={chk.returncode}, "
                f"stdout={norm_text(chk.stdout)!r}, stderr={tail(chk.stderr)!r})"
            )
        elif norm_bytes(chk.stderr) != b"":
            note_failure(f"stage1 check positive wrote stderr: {tail(chk.stderr)!r}")
        else:
            print(f"  ok check positive silent success ({positive.relative_to(ROOT)})", flush=True)

        j0 = run_cmd([xbin, "check", "--json", positive], cwd=ROOT, env=env, timeout=timeout)
        j1 = run_cmd([stage1_exe, "check", "--json", positive], cwd=ROOT, env=env, timeout=timeout)
        if j0.returncode != 0:
            note_failure(f"stage0 check --json positive failed (rc={j0.returncode}): {tail(j0.stdout + j0.stderr)}")
        elif j1.returncode != 0:
            note_failure(f"stage1 check --json positive failed (rc={j1.returncode}): {tail(j1.stdout + j1.stderr)}")
        elif norm_bytes(j1.stdout) != norm_bytes(j0.stdout):
            note_failure(
                f"check --json success differs: stage0={norm_text(j0.stdout)!r} "
                f"stage1={norm_text(j1.stdout)!r}"
            )
        elif norm_bytes(j1.stdout) != b'{"ok":true,"diagnostics":[]}\n':
            note_failure(f"check --json success unexpected: {norm_text(j1.stdout)!r}")
        else:
            print("  ok check --json success matches stage0 byte-for-byte (LF-normalized)", flush=True)

        fmt = run_cmd([stage1_exe, "check", positive, "--message-format=json"],
                      cwd=ROOT, env=env, timeout=timeout)
        if fmt.returncode != 0 or norm_bytes(fmt.stdout) != norm_bytes(j1.stdout):
            note_failure(
                f"check --message-format=json differs from --json "
                f"(rc={fmt.returncode}, stdout={norm_text(fmt.stdout)!r})"
            )
        else:
            print("  ok check --message-format=json matches --json", flush=True)

    # check on a negative fixture: human diagnostic and JSON diagnostic parity.
    negative = NEGATIVE_FIXTURE
    if not negative.exists():
        note_failure(f"missing negative check fixture: {negative}")
    else:
        n0 = run_cmd([xbin, "check", negative], cwd=ROOT, env=env, timeout=timeout)
        n1 = run_cmd([stage1_exe, "check", negative], cwd=ROOT, env=env, timeout=timeout)
        text0 = norm_text(n0.stderr)
        text1 = norm_text(n1.stderr)
        header0 = parse_error_header(text0)
        header1 = parse_error_header(text1)
        if n1.returncode != 1:
            note_failure(
                f"stage1 check negative exit {n1.returncode} (expected 1): "
                f"{tail(n1.stdout + n1.stderr)}"
            )
        elif norm_bytes(n1.stdout) != b"":
            note_failure(f"stage1 check negative wrote stdout: {norm_text(n1.stdout)!r}")
        elif header0 is None:
            note_failure(f"stage0 check negative diagnostic malformed: {text0[:200]!r}")
        elif header1 is None:
            note_failure(f"stage1 check negative diagnostic malformed: {text1[:200]!r}")
        elif "unknown name `does_not_exist`" not in header1[2]:
            note_failure(f"stage1 check negative missing expected message: {header1[2]!r}")
        elif (header1[0], header1[1]) != (header0[0], header0[1]):
            note_failure(
                f"check negative line:col differs: stage0={header0[0]}:{header0[1]} "
                f"stage1={header1[0]}:{header1[1]}"
            )
        elif text1 != text0:
            note_failure(
                f"check negative human stderr differs: stage0={text0!r} stage1={text1!r}"
            )
        else:
            print(
                f"  ok check negative human diagnostic matches stage0 at "
                f"{header1[0]}:{header1[1]} ({header1[2]!r})",
                flush=True,
            )

        j0 = run_cmd([xbin, "check", "--json", negative], cwd=ROOT, env=env, timeout=timeout)
        j1 = run_cmd([stage1_exe, "check", "--json", negative], cwd=ROOT, env=env, timeout=timeout)
        if j0.returncode != 1:
            note_failure(f"stage0 check --json negative exit {j0.returncode}: {tail(j0.stdout + j0.stderr)}")
        elif j1.returncode != 1:
            note_failure(f"stage1 check --json negative exit {j1.returncode}: {tail(j1.stdout + j1.stderr)}")
        elif norm_bytes(j1.stderr) != b"":
            note_failure(f"stage1 check --json negative wrote stderr: {tail(j1.stderr)!r}")
        else:
            try:
                payload0 = json.loads(norm_text(j0.stdout))
                payload1 = json.loads(norm_text(j1.stdout))
            except json.JSONDecodeError as exc:
                note_failure(f"check --json negative output is not valid JSON: {exc}")
            else:
                diags0 = payload0.get("diagnostics") or []
                diags1 = payload1.get("diagnostics") or []
                if payload1.get("ok") is not False or len(diags1) != 1:
                    note_failure(f"stage1 check --json negative payload unexpected: {payload1!r}")
                elif len(diags0) != 1:
                    note_failure(f"stage0 check --json negative payload unexpected: {payload0!r}")
                else:
                    d0, d1 = diags0[0], diags1[0]
                    fields0 = (d0.get("line"), d0.get("column"), d0.get("message"))
                    fields1 = (d1.get("line"), d1.get("column"), d1.get("message"))
                    if fields1 != fields0 or "unknown name `does_not_exist`" not in str(fields1[2]):
                        note_failure(
                            f"check --json negative diagnostics differ: "
                            f"stage0={fields0!r} stage1={fields1!r}"
                        )
                    elif d1.get("file") != d0.get("file") or d1.get("severity") != "error":
                        note_failure(
                            f"check --json negative file/severity differ: "
                            f"stage0={d0!r} stage1={d1!r}"
                        )
                    elif norm_bytes(j1.stdout) != norm_bytes(j0.stdout):
                        note_failure(
                            f"check --json negative bytes differ: "
                            f"stage0={norm_text(j0.stdout)!r} stage1={norm_text(j1.stdout)!r}"
                        )
                    else:
                        print(
                            f"  ok check negative JSON matches stage0 byte-for-byte "
                            f"(line {d1.get('line')}, col {d1.get('column')})",
                            flush=True,
                        )

    # check on a missing file: human exit 2, JSON diagnostic at line 0 / col 0.
    missing = tmp / "missing_check_fixture.x"
    missing_human = run_cmd([stage1_exe, "check", missing], cwd=ROOT, env=env, timeout=timeout)
    missing_text = norm_text(missing_human.stderr)
    if missing_human.returncode != 2:
        note_failure(
            f"stage1 check missing file exit {missing_human.returncode} (expected 2): "
            f"{tail(missing_human.stdout + missing_human.stderr)}"
        )
    elif norm_bytes(missing_human.stdout) != b"":
        note_failure(f"stage1 check missing file wrote stdout: {norm_text(missing_human.stdout)!r}")
    elif not missing_text.startswith("x: ") or str(missing) not in missing_text:
        note_failure(f"stage1 check missing file stderr unexpected: {missing_text[:200]!r}")
    elif "No such file" not in missing_text:
        note_failure(f"stage1 check missing file stderr lacks reason: {missing_text[:200]!r}")
    else:
        print("  ok check missing file human error exits 2 with path and reason", flush=True)

    missing_json = run_cmd([stage1_exe, "check", "--json", missing],
                           cwd=ROOT, env=env, timeout=timeout)
    if missing_json.returncode != 2:
        note_failure(
            f"stage1 check missing file --json exit {missing_json.returncode} (expected 2): "
            f"{tail(missing_json.stdout + missing_json.stderr)}"
        )
    elif norm_bytes(missing_json.stderr) != b"":
        note_failure(f"stage1 check missing file --json wrote stderr: {tail(missing_json.stderr)!r}")
    else:
        try:
            missing_payload = json.loads(norm_text(missing_json.stdout))
        except json.JSONDecodeError as exc:
            note_failure(f"check missing file --json output is not valid JSON: {exc}")
        else:
            diags = missing_payload.get("diagnostics") or []
            if missing_payload.get("ok") is not False or len(diags) != 1:
                note_failure(f"stage1 check missing file --json payload unexpected: {missing_payload!r}")
            else:
                diag = diags[0]
                if (
                    diag.get("file") != str(missing)
                    or diag.get("line") != 0
                    or diag.get("column") != 0
                    or diag.get("severity") != "error"
                    or "No such file" not in str(diag.get("message"))
                ):
                    note_failure(f"stage1 check missing file --json diagnostic unexpected: {diag!r}")
                else:
                    print("  ok check missing file --json diagnostic at line 0, column 0", flush=True)


def find_clang() -> str:
    for name in ("X_CLANG", "X_LLVM_CC"):
        value = os.environ.get(name, "").strip()
        if value:
            return value
    if os.name == "nt":
        for candidate in (
            "C:/Program Files/LLVM/bin/clang.exe",
            "C:/Program Files/LLVM/bin/clang",
        ):
            if pathlib.Path(candidate).exists():
                return candidate
    return "clang"


def llvm_link_libs() -> list[str]:
    if os.name == "nt":
        return [
            "-lws2_32", "-luser32", "-lbcrypt", "-lcrypt32",
            "-ldbghelp", "-liphlpapi", "-ldnsapi", "-ladvapi32",
        ]
    return ["-lm", "-lpthread"]


def run_zero_c(args) -> int:
    xbin = find_compiler()
    clang = find_clang()
    self_env = with_x_stdlib(os.environ)
    failures: list[str] = []

    def note_failure(message: str):
        failures.append(message)
        print(f"  FAIL {message}", flush=True)

    td = None
    if args.keep_temp:
        tmp = pathlib.Path(tempfile.mkdtemp(prefix="x-bootstrap-zeroc-"))
    else:
        td = tempfile.TemporaryDirectory(prefix="x-bootstrap-zeroc-")
        tmp = pathlib.Path(td.name)
    try:
        print(f"root: {ROOT}", flush=True)
        print(f"stage0: {xbin}", flush=True)
        print(f"clang: {clang}", flush=True)
        print(f"stage1 main: {MAIN_SRC}", flush=True)
        print("", flush=True)

        stage1_exe = tmp / ("stage1" + EXE_SUFFIX)
        print("== step 1: stage0 --native -> stage1 (zero C) ==", flush=True)
        start = time.perf_counter()
        proc = run_cmd(
            [xbin, "build", "--native", MAIN_SRC, "-o", stage1_exe],
            cwd=ROOT, env=self_env, timeout=args.timeout)
        elapsed = time.perf_counter() - start
        if proc.returncode != 0 or not stage1_exe.exists():
            raise SystemExit(
                f"stage0 --native failed to build {MAIN_SRC.name} "
                f"(rc={proc.returncode}):\n" + tail(proc.stdout + proc.stderr))
        print(
            f"  stage1.exe built in {elapsed:.2f}s: {stage1_exe.stat().st_size} bytes "
            f"(sha256 {sha256(stage1_exe.read_bytes())[:16]}...)",
            flush=True)
        print("", flush=True)

        print("== step 2: stage1 emits s1.xir and s1.ll from stage1_main.x ==", flush=True)
        s1_xir = tmp / "s1.xir"
        s1_ll = tmp / "s1.ll"
        start = time.perf_counter()
        proc = run_cmd(
            [stage1_exe, "xir", MAIN_SRC, "-o", s1_xir],
            cwd=ROOT, env=self_env, timeout=args.timeout)
        xir_time = time.perf_counter() - start
        if proc.returncode != 0 or not s1_xir.exists():
            note_failure("stage1 xir stage1_main.x failed: " + tail(proc.stdout + proc.stderr))
            s1_xir_bytes = b""
        else:
            s1_xir_bytes = s1_xir.read_bytes()
            print(
                f"  s1.xir: {len(s1_xir_bytes)} bytes in {xir_time:.2f}s "
                f"(sha256 {sha256(s1_xir_bytes)[:16]}...)",
                flush=True)
        start = time.perf_counter()
        proc = run_cmd(
            [stage1_exe, "build", MAIN_SRC, "--emit-llvm", s1_ll],
            cwd=ROOT, env=self_env, timeout=args.timeout)
        ll_time = time.perf_counter() - start
        if proc.returncode != 0 or not s1_ll.exists():
            note_failure("stage1 --emit-llvm stage1_main.x failed: " + tail(proc.stdout + proc.stderr))
            s1_ll_bytes = b""
        else:
            s1_ll_bytes = s1_ll.read_bytes()
            print(
                f"  s1.ll: {len(s1_ll_bytes)} bytes in {ll_time:.2f}s "
                f"(sha256 {sha256(s1_ll_bytes)[:16]}...)",
                flush=True)
        print("", flush=True)

        print("== step 3: clang -x ir -O3 builds stage2.exe (zero C) ==", flush=True)
        stage2_exe = tmp / ("stage2" + EXE_SUFFIX)
        if not s1_ll_bytes:
            note_failure("cannot build stage2.exe because s1.ll was not produced")
        else:
            start = time.perf_counter()
            cc_args = [
                clang, "-x", "ir", "-O3", "-Wno-override-module",
                s1_ll, "-o", stage2_exe,
            ] + llvm_link_libs()
            proc = run_cmd(cc_args, cwd=ROOT, env=self_env, timeout=args.timeout)
            elapsed = time.perf_counter() - start
            if proc.returncode != 0 or not stage2_exe.exists():
                note_failure(
                    f"clang -x ir stage2 build failed (rc={proc.returncode}): "
                    + tail(proc.stdout + proc.stderr))
            else:
                print(
                    f"  stage2.exe built in {elapsed:.2f}s: {stage2_exe.stat().st_size} bytes "
                    f"(sha256 {sha256(stage2_exe.read_bytes())[:16]}...)",
                    flush=True)
        print("", flush=True)

        if not stage2_exe.exists():
            print("== step 4: stage2 re-emits s2.xir and s2.ll ==", flush=True)
            note_failure("skipped stage2 re-emission because stage2.exe was not built")
        else:
            print("== step 4: stage2 re-emits s2.xir and s2.ll ==", flush=True)
            s2_xir = tmp / "s2.xir"
            s2_ll = tmp / "s2.ll"
            start = time.perf_counter()
            proc = run_cmd(
                [stage2_exe, "xir", MAIN_SRC, "-o", s2_xir],
                cwd=ROOT, env=self_env, timeout=args.timeout)
            xir2_time = time.perf_counter() - start
            if proc.returncode != 0 or not s2_xir.exists():
                note_failure("stage2 xir stage1_main.x failed: " + tail(proc.stdout + proc.stderr))
                s2_xir_bytes = b""
            else:
                s2_xir_bytes = s2_xir.read_bytes()
                print(
                    f"  s2.xir: {len(s2_xir_bytes)} bytes in {xir2_time:.2f}s "
                    f"(sha256 {sha256(s2_xir_bytes)[:16]}...)",
                    flush=True)
            start = time.perf_counter()
            proc = run_cmd(
                [stage2_exe, "build", MAIN_SRC, "--emit-llvm", s2_ll],
                cwd=ROOT, env=self_env, timeout=args.timeout)
            ll2_time = time.perf_counter() - start
            if proc.returncode != 0 or not s2_ll.exists():
                note_failure("stage2 --emit-llvm stage1_main.x failed: " + tail(proc.stdout + proc.stderr))
                s2_ll_bytes = b""
            else:
                s2_ll_bytes = s2_ll.read_bytes()
                print(
                    f"  s2.ll: {len(s2_ll_bytes)} bytes in {ll2_time:.2f}s "
                    f"(sha256 {sha256(s2_ll_bytes)[:16]}...)",
                    flush=True)
            if s1_xir_bytes and s2_xir_bytes:
                if sha256(s1_xir_bytes) == sha256(s2_xir_bytes):
                    print(
                        f"  ok sha256(s1.xir) == sha256(s2.xir) = "
                        f"{sha256(s1_xir_bytes)}",
                        flush=True)
                else:
                    note_failure(
                        "xir fixed point mismatch: "
                        f"sha256(s1.xir)={sha256(s1_xir_bytes)} "
                        f"sha256(s2.xir)={sha256(s2_xir_bytes)} "
                        + first_diff(s1_xir_bytes, s2_xir_bytes))
            if s1_ll_bytes and s2_ll_bytes:
                if sha256(s1_ll_bytes) == sha256(s2_ll_bytes):
                    print(
                        f"  ok sha256(s1.ll) == sha256(s2.ll) = "
                        f"{sha256(s1_ll_bytes)}",
                        flush=True)
                else:
                    note_failure(
                        "llvm fixed point mismatch: "
                        f"sha256(s1.ll)={sha256(s1_ll_bytes)} "
                        f"sha256(s2.ll)={sha256(s2_ll_bytes)} "
                        + first_diff(s1_ll_bytes, s2_ll_bytes))
        print("", flush=True)
        if failures:
            print(f"bootstrap check (zero-C): FAILED ({len(failures)} failures)", flush=True)
            for failure in failures:
                print(f"  - {failure}", flush=True)
            return 1
        print("bootstrap check (zero-C): all checks passed", flush=True)
        return 0
    finally:
        if args.keep_temp:
            print(f"kept temporary directory: {tmp}", flush=True)
        elif td is not None:
            td.cleanup()


def run_legacy_c(args) -> int:
    xbin = find_compiler()
    fixtures = sorted(FIXTURES.glob("*.x"))
    language = [p for p in LANGUAGE_TESTS if p.exists()]
    cases: list[pathlib.Path] = fixtures + language
    if not fixtures or not language:
        raise SystemExit(f"missing fixtures ({FIXTURES}) or language tests (test/language)")

    failures: list[str] = []
    fixture_env = without_x_stdlib(os.environ)
    self_env = with_x_stdlib(os.environ)

    def note_failure(message: str):
        failures.append(message)
        print(f"  FAIL {message}", flush=True)

    td = None
    if args.keep_temp:
        tmp = pathlib.Path(tempfile.mkdtemp(prefix="x-bootstrap-"))
    else:
        td = tempfile.TemporaryDirectory(prefix="x-bootstrap-")
        tmp = pathlib.Path(td.name)
    try:
        print(f"root: {ROOT}", flush=True)
        print(f"stage0: {xbin}", flush=True)
        print(f"stage1 main: {MAIN_SRC}", flush=True)
        print(f"fixtures: {len(fixtures)} positive + {len(language)} language tests", flush=True)
        print("", flush=True)

        print("== step 1: stage0 -> stage1 build ==", flush=True)
        stage1_exe, stage0_c_path, stage0_c_bytes = build_stage1_with_stage0(
            xbin, tmp, args.timeout)
        print(f"  stage1 executable: {stage1_exe}", flush=True)
        print("", flush=True)

        print("== step 1b: CLI parity (stage1 vs stage0) ==", flush=True)
        run_cli_parity(stage1_exe, xbin, fixture_env, args.timeout, note_failure, tmp)
        print("", flush=True)

        print("== step 2: stage1 emit-c differential vs stage0 ==", flush=True)
        expected_bytes: dict[pathlib.Path, bytes] = {}
        for source in cases:
            rel = source.relative_to(ROOT)
            s0_c = tmp / f"s0_{source.parent.name}_{source.stem}.c"
            s1_c = tmp / f"s1_{source.parent.name}_{source.stem}.c"
            s0_bytes, s0_time, s0_err = emit_c_with_stage0(
                xbin, source, s0_c, fixture_env, args.timeout, tmp)
            if s0_bytes is None:
                note_failure(f"{rel}: stage0 emit-c failed: {s0_err}")
                continue
            s1_bytes, s1_time, s1_err = emit_c_with_stage1(
                stage1_exe, source, s1_c, fixture_env, args.timeout)
            if s1_bytes is None:
                note_failure(f"{rel}: stage1 emit-c failed: {s1_err}")
                continue
            expected_bytes[source] = s0_bytes
            if s1_bytes != s0_bytes:
                note_failure(f"{rel}: emit-c mismatch ({first_diff(s0_bytes, s1_bytes)})")
                continue
            print(
                f"  [{rel}] ok emit-c byte-identical "
                f"({len(s1_bytes)} bytes, stage0 {s0_time:.2f}s, stage1 {s1_time:.2f}s)",
                flush=True,
            )
        print("", flush=True)

        print("== step 3: fixed point (stage1 compiles stage1) ==", flush=True)
        s1_self_c = tmp / "stage1_by_stage1.c"
        s1_self_bytes, s1_self_time, s1_self_err = emit_c_with_stage1(
            stage1_exe, MAIN_SRC, s1_self_c, self_env, args.timeout)
        if s1_self_bytes is None:
            note_failure(f"stage1 emit-c stage1_main.x failed: {s1_self_err}")
            fixed_point_ok = False
        else:
            fixed_point_ok = s1_self_bytes == stage0_c_bytes
            print(
                f"  stage1 emit-c stage1_main.x: {len(s1_self_bytes)} bytes in {s1_self_time:.2f}s "
                f"(sha256 {sha256(s1_self_bytes)[:16]}...)",
                flush=True,
            )
            if not fixed_point_ok:
                note_failure(
                    f"stage1 emit-c stage1_main.x differs from stage0: "
                    f"{first_diff(stage0_c_bytes, s1_self_bytes)}"
                )
            else:
                print("  ok stage1 emit-c stage1_main.x is byte-identical to stage0", flush=True)

        stage1p_exe = tmp / ("stage1_by_stage1" + EXE_SUFFIX)
        if fixed_point_ok:
            start = time.perf_counter()
            cc = cc_command(s1_self_c, stage1p_exe)
            proc = run_cmd(cc, cwd=ROOT, timeout=args.timeout)
            elapsed = time.perf_counter() - start
            if proc.returncode != 0 or not stage1p_exe.exists():
                note_failure(
                    f"compiling stage1_by_stage1.c failed (rc={proc.returncode}): "
                    + tail(proc.stdout + proc.stderr)
                )
                stage1p_exe = None
            else:
                print(
                    f"  compiled stage1_by_stage1.c in {elapsed:.2f}s: "
                    f"exe={stage1p_exe.stat().st_size} bytes",
                    flush=True,
                )
        else:
            stage1p_exe = None
            print("  skipping stage1' compilation because fixed-point emit-c did not match", flush=True)

        if stage1p_exe is not None:
            proc = run_cmd([stage1p_exe, "version"], cwd=ROOT, env=fixture_env, timeout=args.timeout)
            version_text = proc.stdout.decode("utf-8", errors="replace").strip()
            if proc.returncode != 0 or not version_text:
                note_failure(f"stage1' version failed (rc={proc.returncode}, stdout={version_text!r})")
            else:
                print(f"  stage1' version: {version_text}", flush=True)

            s1p_self_c = tmp / "stage1_by_stage1_again.c"
            s1p_self_bytes, s1p_self_time, s1p_self_err = emit_c_with_stage1(
                stage1p_exe, MAIN_SRC, s1p_self_c, self_env, args.timeout)
            if s1p_self_bytes is None:
                note_failure(f"stage1' emit-c stage1_main.x failed: {s1p_self_err}")
            elif s1p_self_bytes != s1_self_bytes:
                note_failure(
                    "stage1' emit-c stage1_main.x differs from stage1: "
                    + first_diff(s1_self_bytes, s1p_self_bytes)
                )
            else:
                print(
                    f"  ok stage1' emit-c stage1_main.x matches stage1 byte-for-byte "
                    f"({len(s1p_self_bytes)} bytes in {s1p_self_time:.2f}s, "
                    f"sha256 {sha256(s1p_self_bytes)[:16]}...)",
                    flush=True,
                )

            for source in cases:
                expected = expected_bytes.get(source)
                if expected is None:
                    continue
                rel = source.relative_to(ROOT)
                out_c = tmp / f"prime_{source.parent.name}_{source.stem}.c"
                prime_bytes, prime_time, prime_err = emit_c_with_stage1(
                    stage1p_exe, source, out_c, fixture_env, args.timeout)
                if prime_bytes is None:
                    note_failure(f"{rel}: stage1' emit-c failed: {prime_err}")
                elif prime_bytes != expected:
                    note_failure(f"{rel}: stage1' emit-c differs: {first_diff(expected, prime_bytes)}")
                else:
                    print(f"  [{rel}] ok stage1' emit-c byte-identical ({len(prime_bytes)} bytes, {prime_time:.2f}s)",
                          flush=True)

            xir_fixture = fixtures[0]
            if (FIXTURES / "mutability.x").exists():
                xir_fixture = FIXTURES / "mutability.x"
            rel = xir_fixture.relative_to(ROOT)
            stage0_xir = run_cmd([xbin, "xir", xir_fixture], cwd=ROOT, env=fixture_env, timeout=args.timeout)
            s1_xir_path = tmp / "fixture_stage1.xir"
            s1p_xir_path = tmp / "fixture_stage1p.xir"
            s1_xir = run_cmd([stage1_exe, "xir", xir_fixture, "-o", s1_xir_path],
                             cwd=ROOT, env=fixture_env, timeout=args.timeout)
            s1p_xir = run_cmd([stage1p_exe, "xir", xir_fixture, "-o", s1p_xir_path],
                              cwd=ROOT, env=fixture_env, timeout=args.timeout)
            if stage0_xir.returncode != 0:
                note_failure(f"stage0 xir {rel} failed: {tail(stage0_xir.stdout + stage0_xir.stderr)}")
            elif s1_xir.returncode != 0 or not s1_xir_path.exists():
                note_failure(f"stage1 xir {rel} failed (rc={s1_xir.returncode}): "
                             + tail(s1_xir.stdout + s1_xir.stderr))
            elif s1p_xir.returncode != 0 or not s1p_xir_path.exists():
                note_failure(f"stage1' xir {rel} failed (rc={s1p_xir.returncode}): "
                             + tail(s1p_xir.stdout + s1p_xir.stderr))
            else:
                s1_xir_bytes = s1_xir_path.read_bytes()
                s1p_xir_bytes = s1p_xir_path.read_bytes()
                if s1_xir_bytes != stage0_xir.stdout:
                    note_failure(f"stage1 xir {rel} differs from stage0: "
                                 + first_diff(stage0_xir.stdout, s1_xir_bytes))
                elif s1p_xir_bytes != stage0_xir.stdout:
                    note_failure(f"stage1' xir {rel} differs from stage0: "
                                 + first_diff(stage0_xir.stdout, s1p_xir_bytes))
                else:
                    print(f"  ok xir {rel} byte-identical across stage0/stage1/stage1' "
                          f"({len(stage0_xir.stdout)} bytes)", flush=True)

        print("", flush=True)
        if failures:
            print(f"bootstrap check: FAILED ({len(failures)} failures)", flush=True)
            for failure in failures:
                print(f"  - {failure}", flush=True)
            return 1
        print("bootstrap check: all checks passed", flush=True)
        return 0
    finally:
        if args.keep_temp:
            print(f"kept temporary directory: {tmp}", flush=True)
        elif td is not None:
            td.cleanup()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT,
                        help=f"per-subprocess timeout in seconds (default {DEFAULT_TIMEOUT})")
    parser.add_argument("--keep-temp", action="store_true",
                        help="keep the temporary directory and print its path")
    parser.add_argument("--legacy-c", action="store_true",
                        help="run the legacy C emit-c fixed-point comparison instead of the zero-C native/LLVM fixed point")
    args = parser.parse_args()
    if args.legacy_c:
        return run_legacy_c(args)
    return run_zero_c(args)


if __name__ == "__main__":
    sys.exit(main())
