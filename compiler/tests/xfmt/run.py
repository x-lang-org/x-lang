#!/usr/bin/env python3
"""Tests for the canonical X formatter (`xfmt`).

Usage (from anywhere, standard library only, run with ``python -I``):

    python -I compiler/tests/xfmt/run.py

Set XFMT_BIN to point at another xfmt binary (it defaults to
compiler/_build/default/bin/xfmt.exe).  The runner drives xfmt with subprocess
argument lists (no shell), keeps every generated artifact inside a temporary
directory, and checks:

  * every fixture in fixtures/*.x formats to the matching *.expected.x byte
    for byte, is idempotent, and (when the compiler binary is available)
    lowers to the same XIR as the original source;
  * selected executable fixtures produce the same stdout when run;
  * stdlib/core/lang/errors.x and stdlib/core/text/strings.x format and are
    idempotent without modifying them;
  * the CLI modes (-w, -l/--check, -d, stdin, --ast-check, help, errors).
"""

from __future__ import annotations

import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FIXTURES = HERE / "fixtures"
DEFAULT_XFMT = ROOT / "compiler" / "_build" / "default" / "bin" / (
    "xfmt.exe" if os.name == "nt" else "xfmt"
)
DEFAULT_X = ROOT / "compiler" / "_build" / "default" / "bin" / (
    "x.exe" if os.name == "nt" else "x"
)
ERROR_RE = re.compile(r"^(.*):(\d+):(\d+): error: (.*)$", re.MULTILINE)
EXEC_FIXTURES = ("expressions", "literals")


class TestFailure(Exception):
    pass


def find_xfmt() -> pathlib.Path:
    env = os.environ.get("XFMT_BIN")
    if env:
        path = pathlib.Path(env)
        if not path.exists():
            raise SystemExit(f"XFMT_BIN points at a missing formatter: {path}")
        return path
    candidates = [DEFAULT_XFMT, ROOT / "compiler" / "_build" / "default" / "bin" / "xfmt.exe"]
    for path in candidates:
        if path.exists():
            return path
    raise SystemExit(
        "xfmt executable not found; build the compiler first "
        f"(expected {DEFAULT_XFMT}) or set XFMT_BIN"
    )


def find_x() -> pathlib.Path | None:
    env = os.environ.get("X_BIN")
    if env:
        path = pathlib.Path(env)
        return path if path.exists() else None
    candidates = [DEFAULT_X, ROOT / "compiler" / "_build" / "default" / "bin" / "x.exe"]
    for path in candidates:
        if path.exists():
            return path
    return None


def decode(data: bytes) -> str:
    return data.decode("utf-8", errors="replace")


def run_xfmt(
    xfmt: pathlib.Path,
    args: list[str],
    *,
    input_bytes: bytes | None = None,
    cwd: pathlib.Path | None = None,
    timeout: int = 60,
) -> subprocess.CompletedProcess[bytes]:
    try:
        return subprocess.run(
            [str(xfmt), *args],
            input=input_bytes,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            cwd=str(cwd) if cwd else None,
            timeout=timeout,
            shell=False,
        )
    except subprocess.TimeoutExpired as exc:
        raise TestFailure(f"xfmt timed out after {timeout}s") from exc
    except OSError as exc:
        raise TestFailure(f"failed to launch xfmt: {exc}") from exc


def fixture_cases() -> list[tuple[str, pathlib.Path, pathlib.Path]]:
    cases: list[tuple[str, pathlib.Path, pathlib.Path]] = []
    for path in sorted(FIXTURES.glob("*.x")):
        if path.name.endswith(".expected.x"):
            continue
        expected = path.with_name(path.stem + ".expected.x")
        if not expected.exists():
            raise TestFailure(f"missing expected output for {path.name}: {expected.name}")
        cases.append((path.stem, path, expected))
    if not cases:
        raise TestFailure("no xfmt fixtures found")
    return cases


def compiler_env() -> dict[str, str]:
    env = dict(os.environ)
    env["X_STDLIB"] = str((ROOT / "stdlib").resolve())
    return env


def run_tool(
    args: list[str],
    *,
    cwd: pathlib.Path,
    env: dict[str, str],
    timeout: int = 120,
) -> subprocess.CompletedProcess[bytes]:
    try:
        return subprocess.run(
            args,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            cwd=str(cwd),
            env=env,
            timeout=timeout,
            shell=False,
        )
    except subprocess.TimeoutExpired as exc:
        raise TestFailure(f"timed out after {timeout}s: {' '.join(args)}") from exc
    except OSError as exc:
        raise TestFailure(f"failed to launch {args[0]}: {exc}") from exc


def check_fixture_golden(
    xfmt: pathlib.Path, work: pathlib.Path, name: str, src: pathlib.Path, expected: pathlib.Path
) -> None:
    case_dir = work / "golden" / name
    case_dir.mkdir(parents=True, exist_ok=True)
    copy = case_dir / src.name
    shutil.copyfile(src, copy)
    result = run_xfmt(xfmt, [str(copy)], cwd=case_dir)
    if result.returncode != 0:
        raise TestFailure(f"xfmt exited {result.returncode}: {decode(result.stderr)[:300]}")
    if result.stderr:
        raise TestFailure(f"xfmt wrote stderr: {decode(result.stderr)[:200]}")
    want = expected.read_bytes()
    if result.stdout != want:
        got_lines = decode(result.stdout).splitlines()
        want_lines = decode(want).splitlines()
        for i, (g, w) in enumerate(zip(got_lines, want_lines), 1):
            if g != w:
                raise TestFailure(
                    f"golden mismatch at line {i}: got {g!r}, want {w!r}"
                )
        raise TestFailure(
            f"golden mismatch: got {len(got_lines)} lines, want {len(want_lines)} lines"
        )
    if result.stdout.startswith(b"\xef\xbb\xbf") or b"\r" in result.stdout:
        raise TestFailure("formatted output is not UTF-8 without BOM and LF")


def check_fixture_idempotent(
    xfmt: pathlib.Path, work: pathlib.Path, name: str, expected: pathlib.Path
) -> None:
    case_dir = work / "idem" / name
    case_dir.mkdir(parents=True, exist_ok=True)
    formatted = expected.read_bytes()
    path = case_dir / "formatted.x"
    path.write_bytes(formatted)
    result = run_xfmt(xfmt, [str(path)], cwd=case_dir)
    if result.returncode != 0:
        raise TestFailure(f"second format exited {result.returncode}: {decode(result.stderr)[:300]}")
    if result.stdout != formatted:
        raise TestFailure("formatting is not idempotent")
    # Also exercise stdin mode with the same bytes.
    std = run_xfmt(xfmt, [], input_bytes=formatted, cwd=case_dir)
    if std.returncode != 0 or std.stdout != formatted:
        raise TestFailure("stdin formatting is not idempotent")


def check_fixture_xir(
    xfmt: pathlib.Path, x: pathlib.Path, work: pathlib.Path, name: str,
    src: pathlib.Path, expected: pathlib.Path,
) -> None:
    base = work / "xir" / name
    orig_dir = base / "orig"
    fmt_dir = base / "fmt"
    orig_dir.mkdir(parents=True, exist_ok=True)
    fmt_dir.mkdir(parents=True, exist_ok=True)
    orig_path = orig_dir / src.name
    fmt_path = fmt_dir / src.name
    shutil.copyfile(src, orig_path)
    shutil.copyfile(expected, fmt_path)
    env = compiler_env()
    a = run_tool([str(x), "xir", str(orig_path)], cwd=orig_dir, env=env)
    if a.returncode != 0:
        raise TestFailure(f"x xir original failed: {decode(a.stderr)[:250]}")
    b = run_tool([str(x), "xir", str(fmt_path)], cwd=fmt_dir, env=env)
    if b.returncode != 0:
        raise TestFailure(f"x xir formatted failed: {decode(b.stderr)[:250]}")
    if a.stdout != b.stdout:
        raise TestFailure("formatted source lowers to different XIR than original")


def check_fixture_run(
    xfmt: pathlib.Path, x: pathlib.Path, work: pathlib.Path, name: str,
    src: pathlib.Path, expected: pathlib.Path,
) -> None:
    base = work / "run" / name
    orig_dir = base / "orig"
    fmt_dir = base / "fmt"
    orig_dir.mkdir(parents=True, exist_ok=True)
    fmt_dir.mkdir(parents=True, exist_ok=True)
    orig_path = orig_dir / src.name
    fmt_path = fmt_dir / src.name
    shutil.copyfile(src, orig_path)
    shutil.copyfile(expected, fmt_path)
    env = compiler_env()
    a = run_tool([str(x), "run", "--legacy-c", str(orig_path)], cwd=orig_dir, env=env, timeout=180)
    if a.returncode != 0:
        raise TestFailure(f"x run original failed: {decode(a.stderr)[:250]}")
    b = run_tool([str(x), "run", "--legacy-c", str(fmt_path)], cwd=fmt_dir, env=env, timeout=180)
    if b.returncode != 0:
        raise TestFailure(f"x run formatted failed: {decode(b.stderr)[:250]}")
    if a.stdout != b.stdout:
        raise TestFailure(
            f"run stdout differs: original {decode(a.stdout)[:120]!r}, "
            f"formatted {decode(b.stdout)[:120]!r}"
        )


def check_stdlib_idempotent(xfmt: pathlib.Path, work: pathlib.Path, rel: str) -> None:
    path = ROOT / rel
    if not path.exists():
        raise TestFailure(f"missing stdlib source: {rel}")
    src = path.read_bytes()
    case_dir = work / "stdlib" / path.stem
    case_dir.mkdir(parents=True, exist_ok=True)
    copy = case_dir / path.name
    copy.write_bytes(src)
    first = run_xfmt(xfmt, [str(copy)], cwd=case_dir, timeout=120)
    if first.returncode != 0:
        raise TestFailure(f"xfmt failed on {rel}: {decode(first.stderr)[:300]}")
    formatted = first.stdout
    second = run_xfmt(xfmt, [], input_bytes=formatted, cwd=case_dir, timeout=120)
    if second.returncode != 0:
        raise TestFailure(f"second format failed on {rel}: {decode(second.stderr)[:300]}")
    if second.stdout != formatted:
        raise TestFailure(f"formatting {rel} is not idempotent")
    if formatted.startswith(b"\xef\xbb\xbf") or b"\r" in formatted:
        raise TestFailure(f"formatted {rel} is not UTF-8 without BOM and LF")


def check_stdin_and_encoding(xfmt: pathlib.Path, work: pathlib.Path) -> None:
    want = b"function main() {\n    let x = 1\n}\n"
    messy = b"function  main( ) {\r\n  let x=1\r\n}\r\n"
    result = run_xfmt(xfmt, [], input_bytes=messy, cwd=work)
    if result.returncode != 0:
        raise TestFailure(f"stdin format exited {result.returncode}: {decode(result.stderr)[:200]}")
    if result.stderr:
        raise TestFailure(f"stdin format wrote stderr: {decode(result.stderr)[:200]}")
    if result.stdout != want:
        raise TestFailure(f"stdin format got {result.stdout!r}, want {want!r}")
    bom = b"\xef\xbb\xbf" + messy
    result_bom = run_xfmt(xfmt, [], input_bytes=bom, cwd=work)
    if result_bom.returncode != 0 or result_bom.stdout != want:
        raise TestFailure("BOM/CRLF input did not normalize to UTF-8 LF without BOM")


def check_cli_list_check_diff(xfmt: pathlib.Path, work: pathlib.Path) -> None:
    d = work / "cli_list"
    d.mkdir(parents=True, exist_ok=True)
    messy = d / "messy.x"
    clean = d / "clean.x"
    messy.write_bytes(b"function  main( ) {\n  let x=1\n}\n")
    clean.write_bytes(b"function main() {\n    let x = 1\n}\n")
    r = run_xfmt(xfmt, ["-l", str(messy), str(clean)], cwd=d)
    if r.returncode != 1:
        raise TestFailure(f"-l with changed file exited {r.returncode}, want 1")
    lines = decode(r.stdout).splitlines()
    if lines != [str(messy)]:
        raise TestFailure(f"-l output {lines!r}, want [messy]")
    r0 = run_xfmt(xfmt, ["-l", str(clean)], cwd=d)
    if r0.returncode != 0 or r0.stdout != b"":
        raise TestFailure(f"-l clean exited {r0.returncode}, stdout {r0.stdout!r}")
    rc = run_xfmt(xfmt, ["--check", str(messy)], cwd=d)
    if rc.returncode != 1 or decode(rc.stdout).splitlines() != [str(messy)]:
        raise TestFailure("--check did not behave like -l")
    rd = run_xfmt(xfmt, ["-d", str(messy)], cwd=d)
    if rd.returncode != 0:
        raise TestFailure(f"-d exited {rd.returncode}")
    text = decode(rd.stdout)
    if not text.startswith("--- ") or "+++ " not in text:
        raise TestFailure(f"-d output missing unified-style headers: {text[:120]!r}")
    if "-function  main( ) {" not in text or "+function main() {" not in text:
        raise TestFailure(f"-d output missing changed lines: {text[:200]!r}")


def check_cli_write(xfmt: pathlib.Path, work: pathlib.Path) -> None:
    d = work / "cli_write"
    d.mkdir(parents=True, exist_ok=True)
    messy = d / "messy.x"
    messy.write_bytes(b"function  main( ) {\n  let x=1\n}\n")
    want = b"function main() {\n    let x = 1\n}\n"
    r = run_xfmt(xfmt, ["-w", str(messy)], cwd=d)
    if r.returncode != 0 or r.stdout != b"":
        raise TestFailure(f"-w exited {r.returncode}, stdout {r.stdout!r}")
    if messy.read_bytes() != want:
        raise TestFailure(f"-w wrote {messy.read_bytes()!r}, want {want!r}")
    rl = run_xfmt(xfmt, ["-l", str(messy)], cwd=d)
    if rl.returncode != 0 or rl.stdout != b"":
        raise TestFailure("file is still reported as changed after -w")
    rw = run_xfmt(xfmt, ["-w"], cwd=d)
    if rw.returncode != 2:
        raise TestFailure(f"-w without files exited {rw.returncode}, want 2")


def check_cli_errors_and_help(xfmt: pathlib.Path, work: pathlib.Path) -> None:
    d = work / "cli_errors"
    d.mkdir(parents=True, exist_ok=True)
    bad = d / "bad.x"
    bad.write_bytes(b"function f( {\n")
    r = run_xfmt(xfmt, [str(bad)], cwd=d)
    if r.returncode != 1:
        raise TestFailure(f"syntax error exited {r.returncode}, want 1")
    if r.stdout != b"":
        raise TestFailure("syntax error wrote to stdout")
    err = decode(r.stderr)
    m = ERROR_RE.match(err)
    if not m or pathlib.Path(m.group(1)).name != "bad.x" or m.group(2) != "1":
        raise TestFailure(f"syntax error diagnostic not in file:line:col format: {err[:160]!r}")
    missing = d / "missing.x"
    rm = run_xfmt(xfmt, [str(missing)], cwd=d)
    if rm.returncode != 2:
        raise TestFailure(f"missing file exited {rm.returncode}, want 2")
    ro = run_xfmt(xfmt, ["--definitely-not-an-option"], cwd=d)
    if ro.returncode != 2:
        raise TestFailure(f"unknown option exited {ro.returncode}, want 2")
    for flag in ("-h", "--help"):
        rh = run_xfmt(xfmt, [flag], cwd=d)
        if rh.returncode != 0 or "Usage: xfmt" not in decode(rh.stdout):
            raise TestFailure(f"{flag} did not print usage")
    clean = d / "clean.x"
    clean.write_bytes(b"function main() {\n    let x = 1\n}\n")
    ra = run_xfmt(xfmt, ["--ast-check", str(clean)], cwd=d)
    if ra.returncode != 0 or ra.stdout != b"":
        raise TestFailure("--ast-check on valid file failed or wrote output")
    rb = run_xfmt(xfmt, ["--ast-check", str(bad)], cwd=d)
    if rb.returncode != 1:
        raise TestFailure(f"--ast-check on bad file exited {rb.returncode}, want 1")


def main() -> int:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass
    xfmt = find_xfmt()
    x = find_x()
    passed = 0
    failures: list[tuple[str, str]] = []

    with tempfile.TemporaryDirectory(prefix="x_xfmt_") as tmp_name:
        work = pathlib.Path(tmp_name)

        def record(name: str, func) -> None:
            nonlocal passed
            try:
                func()
            except TestFailure as exc:
                failures.append((name, str(exc)))
                print(f"FAIL {name}: {exc}")
            except Exception as exc:  # pragma: no cover - defensive
                detail = f"{type(exc).__name__}: {exc}"
                failures.append((name, detail))
                print(f"FAIL {name}: {detail}")
            else:
                passed += 1
                print(f"PASS {name}")

        cases = fixture_cases()
        for name, src, expected in cases:
            record(
                f"fixture/{name}/golden",
                lambda name=name, src=src, expected=expected: check_fixture_golden(
                    xfmt, work, name, src, expected
                ),
            )
            record(
                f"fixture/{name}/idempotent",
                lambda name=name, expected=expected: check_fixture_idempotent(
                    xfmt, work, name, expected
                ),
            )
            if x is not None:
                record(
                    f"fixture/{name}/xir",
                    lambda name=name, src=src, expected=expected: check_fixture_xir(
                        xfmt, x, work, name, src, expected
                    ),
                )
        if x is not None:
            for name, src, expected in cases:
                if name in EXEC_FIXTURES:
                    record(
                        f"fixture/{name}/run",
                        lambda name=name, src=src, expected=expected: check_fixture_run(
                            xfmt, x, work, name, src, expected
                        ),
                    )
        else:
            print("note: compiler binary not found; skipping xir and run comparisons")

        record(
            "stdlib/errors.x",
            lambda: check_stdlib_idempotent(xfmt, work, "stdlib/core/lang/errors.x"),
        )
        record(
            "stdlib/strings.x",
            lambda: check_stdlib_idempotent(xfmt, work, "stdlib/core/text/strings.x"),
        )
        record("cli/stdin_encoding", lambda: check_stdin_and_encoding(xfmt, work))
        record("cli/list_check_diff", lambda: check_cli_list_check_diff(xfmt, work))
        record("cli/write", lambda: check_cli_write(xfmt, work))
        record("cli/errors_help", lambda: check_cli_errors_and_help(xfmt, work))

    total = passed + len(failures)
    print(f"{passed}/{total} xfmt checks passed")
    if failures:
        print("failed: " + ", ".join(name for name, _ in failures))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
