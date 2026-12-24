#!/usr/bin/env python3
"""Run the six X compiler-level test suites with one CI-friendly entry point.

Usage (from anywhere, standard library only, run with ``python -I``):

    python -I compiler/tests/run_all.py
    python -I compiler/tests/run_all.py --suite interface --suite export_visibility
    python -I compiler/tests/run_all.py --json <tmp>/compiler-tests.json
    python -I compiler/tests/run_all.py --x-bin <path-to-x>
    python -I compiler/tests/run_all.py --retries 0

The suites always run in canonical order:

    export_visibility, interface, lexer_parser, lower_codegen, toolchain_cli, xfmt

Each suite is launched as ``python -I <suite>/run.py`` with a list argv,
cwd = repository root, an inherited environment (plus ``X_BIN`` when
``--x-bin`` is given) and a per-suite timeout.  A failed (non-timeout) suite
is retried once by default because another process may be rebuilding the
compiler binary concurrently (``--retries N`` controls this; ``0`` disables
it).  Every suite already works in its own temporary directory, so this
runner does not create or modify files in the repository unless
``--json OUT`` is passed.

Exit status: 0 when every selected suite passes, 1 when any suite fails or
times out, 2 for usage/configuration errors.
"""

from __future__ import annotations

import argparse
import datetime
import json
import os
import pathlib
import re
import signal
import subprocess
import sys
import time
from typing import Any

ROOT = pathlib.Path(__file__).resolve().parents[2]

# Canonical execution order and runner locations.
SUITES: list[tuple[str, str]] = [
    ("export_visibility", "compiler/tests/export_visibility/run.py"),
    ("interface", "compiler/tests/interface/run.py"),
    ("lexer_parser", "compiler/tests/lexer_parser/run.py"),
    ("lower_codegen", "compiler/tests/lower_codegen/run.py"),
    ("toolchain_cli", "compiler/tests/toolchain_cli/run.py"),
    ("xfmt", "compiler/tests/xfmt/run.py"),
]

DEFAULT_SUITE_TIMEOUT = 600
DEFAULT_RETRIES = 1
CREATE_NEW_PROCESS_GROUP = 0x00000200 if os.name == "nt" else 0

# Captures summaries such as:
#   13/13 export visibility checks passed
#   17/17 interface tests passed
#   65/65 lexer_parser tests passed
#   summary: 40/40 passed, 0 failed
SUMMARY_RE = re.compile(r"\b(\d+)/(\d+)\b[^\n]*?\bpassed\b")
RESULT_RE = re.compile(r"^RESULT:\s*(PASS|FAIL)\b", re.MULTILINE)


def configure_streams() -> None:
    """Force UTF-8 output so summaries stay stable on Windows consoles."""
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def rel_posix(path: pathlib.Path, root: pathlib.Path) -> str:
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return str(path)


def tail_lines(text: str, limit: int) -> list[str]:
    lines = [
        line.rstrip()
        for line in text.replace("\r\n", "\n").split("\n")
        if line.strip()
    ]
    return lines[-limit:]


def kill_process_tree(proc: subprocess.Popen[str]) -> None:
    """Terminate a child and all its descendants (x -> xrun -> cc)."""
    if os.name == "nt":
        try:
            subprocess.run(
                ["taskkill", "/F", "/T", "/PID", str(proc.pid)],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=30,
            )
        except Exception:
            pass
    else:
        try:
            os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
        except Exception:
            pass
    try:
        proc.kill()
    except Exception:
        pass


def run_process(
    args: list[str],
    cwd: pathlib.Path,
    env: dict[str, str],
    timeout: int,
) -> dict[str, Any]:
    """Run a command with timeout protection and process-tree cleanup."""
    started = time.monotonic()
    popen_kwargs: dict[str, Any] = {}
    if os.name == "nt":
        popen_kwargs["creationflags"] = CREATE_NEW_PROCESS_GROUP
    else:
        popen_kwargs["start_new_session"] = True

    try:
        proc = subprocess.Popen(
            args,
            cwd=str(cwd),
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            **popen_kwargs,
        )
    except OSError as exc:
        return {
            "returncode": -1,
            "stdout": "",
            "stderr": f"failed to launch: {exc}",
            "timed_out": False,
            "elapsed_seconds": round(time.monotonic() - started, 3),
        }

    timed_out = False
    try:
        stdout, stderr = proc.communicate(timeout=timeout)
        returncode = proc.returncode
    except subprocess.TimeoutExpired:
        timed_out = True
        kill_process_tree(proc)
        try:
            stdout, stderr = proc.communicate(timeout=30)
        except Exception:
            stdout, stderr = "", ""
            try:
                proc.kill()
            except Exception:
                pass
        returncode = 124
        stderr = (stderr or "") + f"\n[timeout after {timeout}s]"
    return {
        "returncode": returncode,
        "stdout": stdout or "",
        "stderr": stderr or "",
        "timed_out": timed_out,
        "elapsed_seconds": round(time.monotonic() - started, 3),
    }


def build_env(x_bin: pathlib.Path | None) -> dict[str, str]:
    env = os.environ.copy()
    env.setdefault("PYTHONUTF8", "1")
    env["PYTHONIOENCODING"] = "utf-8"
    if x_bin is not None:
        env["X_BIN"] = str(x_bin)
    return env


def parse_summary(stdout: str) -> tuple[int | None, int | None, str | None]:
    passed: int | None = None
    total: int | None = None
    summary: str | None = None
    for line in stdout.replace("\r\n", "\n").split("\n"):
        match = SUMMARY_RE.search(line)
        if match:
            passed = int(match.group(1))
            total = int(match.group(2))
            summary = line.strip()
    return passed, total, summary


def run_suite(
    name: str,
    runner_rel: str,
    root: pathlib.Path,
    env: dict[str, str],
    timeout: int,
) -> dict[str, Any]:
    runner = root / runner_rel
    cmd = [sys.executable, "-I", str(runner)]
    base: dict[str, Any] = {
        "name": name,
        "runner": runner_rel,
        "command": cmd,
        "returncode": None,
        "timed_out": False,
        "status": "FAIL",
        "elapsed_seconds": 0.0,
        "passed": None,
        "total": None,
        "summary": None,
        "last_line": None,
        "stdout_tail": [],
        "stderr_tail": [],
    }
    if not runner.is_file():
        base["last_line"] = f"runner missing: {runner_rel}"
        base["stderr_tail"] = [base["last_line"]]
        return base

    proc = run_process(cmd, cwd=root, env=env, timeout=timeout)
    passed, total, summary = parse_summary(proc["stdout"])
    lines = [
        line.strip()
        for line in proc["stdout"].replace("\r\n", "\n").split("\n")
        if line.strip()
    ]
    ok = proc["returncode"] == 0 and not proc["timed_out"]
    base.update(
        {
            "returncode": proc["returncode"],
            "timed_out": proc["timed_out"],
            "status": "PASS" if ok else "FAIL",
            "elapsed_seconds": proc["elapsed_seconds"],
            "passed": passed,
            "total": total,
            "summary": summary,
            "last_line": lines[-1] if lines else None,
            "stdout_tail": tail_lines(proc["stdout"], 8),
            "stderr_tail": tail_lines(proc["stderr"], 8),
        }
    )
    return base


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Run the X compiler-level test suites in order "
            "(standard library only, run with python -I)."
        )
    )
    parser.add_argument(
        "--suite",
        action="append",
        default=None,
        metavar="NAME",
        help=(
            "run only the named suite (repeatable or comma-separated); "
            "valid names: " + ", ".join(name for name, _ in SUITES)
        ),
    )
    parser.add_argument(
        "--json",
        default=None,
        metavar="OUT",
        help="write the machine-readable JSON result to OUT",
    )
    parser.add_argument(
        "--x-bin",
        default=None,
        metavar="PATH",
        help="compiler binary to use (sets X_BIN for every suite)",
    )
    parser.add_argument(
        "--timeout",
        type=int,
        default=DEFAULT_SUITE_TIMEOUT,
        metavar="SECONDS",
        help=f"per-suite timeout in seconds (default {DEFAULT_SUITE_TIMEOUT})",
    )
    parser.add_argument(
        "--retries",
        type=int,
        default=DEFAULT_RETRIES,
        metavar="N",
        help=(
            "retry a failed (non-timeout) suite up to N times "
            f"(default {DEFAULT_RETRIES}; 0 disables retries)"
        ),
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    configure_streams()
    args = parse_args(sys.argv[1:] if argv is None else argv)

    valid_names = [name for name, _ in SUITES]
    requested: set[str] = set()
    if args.suite:
        for raw in args.suite:
            for name in raw.split(","):
                name = name.strip()
                if not name:
                    continue
                if name not in valid_names:
                    print(
                        f"error: unknown suite {name!r}; valid suites: "
                        + ", ".join(valid_names),
                        file=sys.stderr,
                    )
                    return 2
                requested.add(name)
    if not requested:
        requested = set(valid_names)
    selected = [(name, runner) for name, runner in SUITES if name in requested]

    x_bin: pathlib.Path | None = None
    if args.x_bin is not None:
        candidate = pathlib.Path(args.x_bin)
        if not candidate.is_absolute():
            candidate = (pathlib.Path.cwd() / candidate).resolve()
        else:
            candidate = candidate.resolve()
        if not candidate.is_file():
            print(
                f"error: --x-bin not found or not a file: {args.x_bin}",
                file=sys.stderr,
            )
            return 2
        x_bin = candidate

    env = build_env(x_bin)
    x_bin_display = str(x_bin) if x_bin else os.environ.get("X_BIN")

    print("=== X 编译器级测试套件 / X compiler-level test suites ===")
    print(f"root: {ROOT}")
    print(
        "compiler: "
        + (x_bin_display if x_bin_display else "(suite default discovery)")
    )
    print(f"suites: {', '.join(name for name, _ in selected)}")
    print("")

    results: list[dict[str, Any]] = []
    started = time.monotonic()
    max_attempts = 1 + max(0, args.retries)
    for name, runner_rel in selected:
        attempts = 0
        total_elapsed = 0.0
        while True:
            attempts += 1
            result = run_suite(name, runner_rel, ROOT, env, args.timeout)
            total_elapsed += result["elapsed_seconds"]
            if (
                result["status"] == "PASS"
                or result["timed_out"]
                or attempts >= max_attempts
            ):
                break
            time.sleep(0.5)
        result["attempts"] = attempts
        result["elapsed_seconds"] = round(total_elapsed, 3)
        result["retried"] = attempts > 1
        results.append(result)
        passed, total, summary = (
            result["passed"],
            result["total"],
            result["summary"],
        )
        counts = f"{passed}/{total}" if passed is not None and total is not None else "?"
        detail = summary or result["last_line"] or ""
        if result["timed_out"]:
            detail = f"timed out after {args.timeout}s"
        elif result["status"] != "PASS" and result["last_line"]:
            detail = result["last_line"]
        suffix = ""
        if attempts > 1:
            suffix = f" (attempt {attempts}, retried {attempts - 1}x)"
        print(
            f"[{result['status']}] {name:<18} {counts:>7} "
            f"{result['elapsed_seconds']:7.2f}s  {detail}{suffix}"
        )
        if result["status"] != "PASS":
            if result["stdout_tail"]:
                print(f"  --- {name} stdout (last {len(result['stdout_tail'])} lines) ---")
                for line in result["stdout_tail"]:
                    print(f"  {line}")
            if result["stderr_tail"]:
                print(f"  --- {name} stderr (last {len(result['stderr_tail'])} lines) ---")
                for line in result["stderr_tail"]:
                    print(f"  {line}")

    total_elapsed = round(time.monotonic() - started, 3)
    passed_suites = sum(1 for r in results if r["status"] == "PASS")
    failed_suites = len(results) - passed_suites
    timed_out_suites = sum(1 for r in results if r["timed_out"])
    checks_known = all(
        r["passed"] is not None and r["total"] is not None for r in results
    )
    checks_passed = sum(int(r["passed"] or 0) for r in results) if checks_known else None
    checks_total = sum(int(r["total"] or 0) for r in results) if checks_known else None
    checks_text = (
        f"{checks_passed}/{checks_total} checks"
        if checks_known
        else "checks n/a"
    )
    overall = "PASS" if failed_suites == 0 else "FAIL"

    print("")
    print("--- summary ---")
    print(
        f"suites: {passed_suites}/{len(results)} PASS, {failed_suites} FAIL, "
        f"{timed_out_suites} TIMEOUT; {checks_text}; elapsed {total_elapsed:.2f}s"
    )
    if failed_suites:
        failed_names = ", ".join(r["name"] for r in results if r["status"] != "PASS")
        print(f"failed suites: {failed_names}")
    print(
        f"RESULT: {overall} ({passed_suites}/{len(results)} suites, "
        f"{checks_text}, {total_elapsed:.2f}s)"
    )

    report = {
        "tool": "compiler/tests/run_all.py",
        "timestamp_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(
            timespec="seconds"
        ),
        "root": str(ROOT),
        "x_bin": x_bin_display,
        "status": overall,
        "elapsed_seconds": total_elapsed,
        "timeout_seconds": args.timeout,
        "retries": max(0, args.retries),
        "suites": results,
        "totals": {
            "suites": len(results),
            "passed": passed_suites,
            "failed": failed_suites,
            "timed_out": timed_out_suites,
            "checks_passed": checks_passed,
            "checks_total": checks_total,
        },
    }

    if args.json:
        out_path = pathlib.Path(args.json)
        if out_path.parent and not out_path.parent.exists():
            out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(
            json.dumps(report, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
            newline="\n",
        )
        print(f"json written: {out_path}")

    return 0 if overall == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
