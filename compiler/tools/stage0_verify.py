#!/usr/bin/env python3
"""Unified X stage0 verification entry point with a CI-friendly report.

Usage (from anywhere, standard library only, run with ``python -I``):

    python -I compiler/tools/stage0_verify.py --quick
    python -I compiler/tools/stage0_verify.py
    python -I compiler/tools/stage0_verify.py --full
    python -I compiler/tools/stage0_verify.py --smoke
    python -I compiler/tools/stage0_verify.py --x-bin <path-to-x> --json <tmp>/stage0-verify.json

Tiers (each row in the final table is PASS, FAIL or SKIP):

1. stage0_check            compiler/tools/stage0_check.py (``--smoke`` is
                           forwarded when passed here);
2. compiler suites         compiler/tests/run_all.py (the four compiler-level
                           suites: export_visibility, interface, lexer_parser,
                           lower_codegen);
3. stage1 selftests        dynamically discovered under compiler/stage1/tests/
                           (self-contained ``*_selftest.x`` bundles run without
                           X_STDLIB; ``*_smoke.x`` files that import stage1_*
                           modules run with X_STDLIB=compiler/stage1/src);
4. stage0_runtime selftest compiler/stage0_runtime/stage0_runtime_selftest.x
                           when the file exists;
5. language tests          test/language/run.py;
6. verify_all              only with ``--full``: runs verify_all.py from the
                           workspace ``tmp/api-audit`` directory when present;
                           missing script is reported as SKIP with the path.

``--quick`` skips the slow tiers (the compiler/tests/run_all.py suites and the
stage1 selftests, which each compile large X bundles) and also skips the
``--full`` verify_all tier.  Every missing optional file is reported as SKIP;
a failed (non-timeout) tier is retried once for transient problems such as
another process rebuilding x.exe concurrently.

Exit status: 0 when no tier failed (SKIP is allowed), 1 on FAIL, 2 for
usage/configuration errors.  The final line is ``RESULT: PASS`` or
``RESULT: FAIL``.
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
import tempfile
import time
from typing import Any

ROOT = pathlib.Path(__file__).resolve().parents[2]

CREATE_NEW_PROCESS_GROUP = 0x00000200 if os.name == "nt" else 0

DEFAULT_TIMEOUT = 600
DEFAULT_VERIFY_ALL_TIMEOUT = 3600

STAGE1_MAIN_RE = re.compile(r"\bfunction\s+main\s*\(")
STAGE1_IMPORT_RE = re.compile(r"^\s*import\s+(?:stage1_|[\"']stage1_)", re.MULTILINE)
STAGE0_RESULT_RE = re.compile(r"^RESULT:\s*(PASS|FAIL)\b", re.MULTILINE)
LANGUAGE_SUMMARY_RE = re.compile(r"(\d+)/(\d+)\s+language tests passed")
STAGE0_OK_RE = re.compile(r"\[OK\]")
STAGE0_WARN_RE = re.compile(r"\[WARN\]")
STAGE0_FAIL_RE = re.compile(r"\[FAIL\]")
STAGE0_BUDGET_RE = re.compile(
    r"kinds:\s*(\d+)\s*\(budget\s*<=\s*(\d+)\),\s*calls:\s*(\d+)\s*\(budget\s*<=\s*(\d+)\)"
)
RUN_ALL_RESULT_RE = re.compile(
    r"^RESULT:\s*(PASS|FAIL)\s*\((\d+)/(\d+) suites,\s*(\d+)/(\d+) checks"
    r"|^RESULT:\s*(PASS|FAIL)\b",
    re.MULTILINE,
)
VERIFY_ALL_STDLIB_RE = re.compile(
    r"stdlib:\s*(\d+)/(\d+)\s+PASS,\s*(\d+)\s+FAIL,\s*(\d+)\s+TIMEOUT,\s*(\d+)\s+ERROR"
)
VERIFY_ALL_LANGUAGE_RE = re.compile(r"^language:\s*(PASS|FAIL|TIMEOUT)\b", re.MULTILINE)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def configure_streams() -> None:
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


def last_nonempty_line(text: str) -> str | None:
    lines = tail_lines(text, 1)
    return lines[0] if lines else None


def truncate(text: str, width: int) -> str:
    text = " ".join(text.split())
    if len(text) <= width:
        return text
    if width <= 3:
        return text[:width]
    return text[: width - 3] + "..."


def kill_process_tree(proc: subprocess.Popen[str]) -> None:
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


def base_env(x_bin: pathlib.Path | None) -> dict[str, str]:
    env = os.environ.copy()
    env.setdefault("PYTHONUTF8", "1")
    env["PYTHONIOENCODING"] = "utf-8"
    if x_bin is not None:
        env["X_BIN"] = str(x_bin)
    return env


def resolve_compiler(root: pathlib.Path, explicit: str | None) -> pathlib.Path | None:
    candidates: list[pathlib.Path] = []
    if explicit:
        path = pathlib.Path(explicit)
        if not path.is_absolute():
            path = (pathlib.Path.cwd() / path).resolve()
        else:
            path = path.resolve()
        return path if path.is_file() else None
    env = os.environ.get("X_BIN")
    if env:
        path = pathlib.Path(env)
        if path.is_file():
            return path
    exe = "x.exe" if os.name == "nt" else "x"
    candidates.extend(
        [
            root / "compiler" / "_build" / "default" / "bin" / exe,
            root / "compiler" / "_build" / "default" / "bin" / "x.exe",
            root / "compiler" / "_build" / "default" / "bin" / "x",
        ]
    )
    for candidate in candidates:
        if candidate.is_file():
            return candidate
    return None


def make_row(
    tier: str,
    check: str,
    status: str,
    *,
    result: str = "",
    detail: str = "",
    elapsed: float = 0.0,
    attempts: int = 1,
    command: list[str] | None = None,
    returncode: int | None = None,
    timed_out: bool = False,
    stdout_tail: list[str] | None = None,
    stderr_tail: list[str] | None = None,
    extra: dict[str, Any] | None = None,
) -> dict[str, Any]:
    row: dict[str, Any] = {
        "tier": tier,
        "check": check,
        "status": status,
        "result": result,
        "detail": detail,
        "elapsed_seconds": round(elapsed, 3),
        "attempts": attempts,
        "command": command or [],
        "returncode": returncode,
        "timed_out": timed_out,
        "stdout_tail": stdout_tail or [],
        "stderr_tail": stderr_tail or [],
    }
    if extra:
        row.update(extra)
    return row


# ---------------------------------------------------------------------------
# Tier: stage0_check
# ---------------------------------------------------------------------------


def run_stage0_check(
    root: pathlib.Path,
    env: dict[str, str],
    timeout: int,
    smoke: bool,
) -> dict[str, Any]:
    script = root / "compiler" / "tools" / "stage0_check.py"
    rel = rel_posix(script, root)
    if not script.is_file():
        return make_row(
            "stage0_check",
            "stage0_check",
            "FAIL",
            detail=f"missing script: {rel}",
            stdout_tail=[f"missing script: {rel}"],
        )
    cmd = [sys.executable, "-I", str(script)]
    if smoke:
        cmd.append("--smoke")
    timeout_s = timeout * 3 if smoke else timeout
    attempts = 0
    proc: dict[str, Any] = {}
    ok = False
    while attempts < 2:
        attempts += 1
        proc = run_process(cmd, root, env, timeout_s)
        stdout = proc["stdout"]
        has_result = bool(STAGE0_RESULT_RE.search(stdout))
        ok = proc["returncode"] == 0 and not proc["timed_out"] and has_result
        if ok or proc["timed_out"]:
            break
        time.sleep(0.5)

    stdout = proc["stdout"]
    match = STAGE0_RESULT_RE.search(stdout)
    reported = match.group(1) if match else ("TIMEOUT" if proc["timed_out"] else "NO-RESULT")
    ok_count = len(STAGE0_OK_RE.findall(stdout))
    warn_count = len(STAGE0_WARN_RE.findall(stdout))
    fail_count = len(STAGE0_FAIL_RE.findall(stdout))
    budget = STAGE0_BUDGET_RE.search(stdout)
    budget_text = ""
    if budget:
        budget_text = (
            f", budget kinds {budget.group(1)}/{budget.group(2)} "
            f"calls {budget.group(3)}/{budget.group(4)}"
        )
    result_label = f"RESULT: {reported}"
    detail = f"OK={ok_count} WARN={warn_count} FAIL={fail_count}{budget_text}"
    if smoke:
        detail += ", --smoke"
    if proc["timed_out"]:
        detail = f"timed out after {timeout_s}s"
    elif not ok:
        worst = [ln for ln in tail_lines(stdout, 20) if ln.startswith(("[FAIL]", "error"))]
        if worst:
            detail = worst[-1]
        else:
            detail = f"exit {proc['returncode']}, RESULT marker={reported}"
    return make_row(
        "stage0_check",
        "stage0_check",
        "PASS" if ok else "FAIL",
        result=result_label,
        detail=detail,
        elapsed=proc["elapsed_seconds"],
        attempts=attempts,
        command=cmd,
        returncode=proc["returncode"],
        timed_out=proc["timed_out"],
        stdout_tail=tail_lines(stdout, 12),
        stderr_tail=tail_lines(proc["stderr"], 12),
    )


# ---------------------------------------------------------------------------
# Tier: compiler/tests/run_all.py
# ---------------------------------------------------------------------------


def run_compiler_suites(
    root: pathlib.Path,
    env: dict[str, str],
    timeout: int,
    x_bin: pathlib.Path | None,
) -> dict[str, Any]:
    script = root / "compiler" / "tests" / "run_all.py"
    rel = rel_posix(script, root)
    if not script.is_file():
        return make_row(
            "compiler_suites",
            "compiler/tests/run_all.py",
            "FAIL",
            detail=f"missing script: {rel}",
            stdout_tail=[f"missing script: {rel}"],
        )
    with tempfile.TemporaryDirectory(prefix="xstage0_verify_") as td:
        json_path = pathlib.Path(td) / "run_all.json"
        cmd = [
            sys.executable,
            "-I",
            str(script),
            "--json",
            str(json_path),
            "--timeout",
            str(timeout),
        ]
        if x_bin is not None:
            cmd.extend(["--x-bin", str(x_bin)])
        outer_timeout = timeout * 4 + 120
        proc = run_process(cmd, root, env, outer_timeout)
        report: dict[str, Any] | None = None
        try:
            if json_path.is_file():
                report = json.loads(json_path.read_text(encoding="utf-8"))
        except Exception:
            report = None

    stdout = proc["stdout"]
    result_match = RUN_ALL_RESULT_RE.search(stdout)
    result_label = ""
    suites_passed = suites_total = None
    checks_passed = checks_total = None
    if report is not None:
        totals = report.get("totals", {})
        suites_passed = totals.get("passed")
        suites_total = totals.get("suites")
        checks_passed = totals.get("checks_passed")
        checks_total = totals.get("checks_total")
        result_label = f"RESULT: {report.get('status', 'unknown')}"
    elif result_match:
        if result_match.group(1):
            result_label = f"RESULT: {result_match.group(1)}"
            suites_passed = int(result_match.group(2))
            suites_total = int(result_match.group(3))
            checks_passed = int(result_match.group(4))
            checks_total = int(result_match.group(5))
        else:
            result_label = f"RESULT: {result_match.group(6)}"

    ok = proc["returncode"] == 0 and not proc["timed_out"]
    if report is not None:
        ok = ok and report.get("status") == "PASS"
    elif result_match:
        status_text = result_match.group(1) or result_match.group(6)
        ok = ok and status_text == "PASS"
    else:
        ok = False

    if suites_total is not None and suites_passed is not None:
        detail = f"suites {suites_passed}/{suites_total}"
        if checks_total is not None and checks_passed is not None:
            detail += f", checks {checks_passed}/{checks_total}"
    else:
        detail = "no RESULT marker" if not proc["timed_out"] else f"timed out after {outer_timeout}s"
    if not ok and not proc["timed_out"]:
        failed = [ln for ln in tail_lines(stdout, 20) if ln.startswith("[FAIL]")]
        if failed:
            detail = failed[-1]
        else:
            detail = f"exit {proc['returncode']}"

    extra: dict[str, Any] = {}
    if report is not None:
        extra["suites"] = [
            {
                "name": s.get("name"),
                "status": s.get("status"),
                "passed": s.get("passed"),
                "total": s.get("total"),
                "elapsed_seconds": s.get("elapsed_seconds"),
                "attempts": s.get("attempts"),
            }
            for s in report.get("suites", [])
        ]
    return make_row(
        "compiler_suites",
        "compiler/tests/run_all.py",
        "PASS" if ok else "FAIL",
        result=result_label,
        detail=detail,
        elapsed=proc["elapsed_seconds"],
        command=cmd,
        returncode=proc["returncode"],
        timed_out=proc["timed_out"],
        stdout_tail=tail_lines(stdout, 12),
        stderr_tail=tail_lines(proc["stderr"], 12),
        extra=extra,
    )


# ---------------------------------------------------------------------------
# Tier: stage1 selftests (dynamic discovery)
# ---------------------------------------------------------------------------


def discover_stage1_tests(root: pathlib.Path) -> list[dict[str, Any]]:
    """Find runnable stage1 test files currently present in the working tree.

    A file is runnable when it is a top-level ``*.x`` file under
    ``compiler/stage1/tests`` that defines ``function main(`` and is not a
    template/fragment (``*_body.x`` etc.).  Whether it needs the stage1 source
    directory on X_STDLIB is decided from its own ``import stage1_*`` lines.
    """
    tests_dir = root / "compiler" / "stage1" / "tests"
    if not tests_dir.is_dir():
        return []
    discovered: list[dict[str, Any]] = []
    for path in sorted(tests_dir.glob("*.x")):
        stem_lower = path.stem.lower()
        # ``*_diff.x`` drivers (for example codegen_fixture_diff.x) take
        # command-line arguments and are invoked by tools such as
        # tools/codegen_diff.py, so they are not standalone selftests.
        if any(
            stem_lower.endswith(suffix) or suffix in stem_lower
            for suffix in ("_body", "template", "_helper", "_lib", "_diff")
        ):
            continue
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        if not STAGE1_MAIN_RE.search(text):
            continue
        module_mode = bool(STAGE1_IMPORT_RE.search(text))
        discovered.append(
            {
                "name": path.name,
                "path": path,
                "rel": rel_posix(path, root),
                "module_mode": module_mode,
            }
        )
    return discovered


def run_stage1_tests(
    root: pathlib.Path,
    env: dict[str, str],
    timeout: int,
    compiler: pathlib.Path | None,
    quick: bool,
) -> list[dict[str, Any]]:
    discovered = discover_stage1_tests(root)
    rows: list[dict[str, Any]] = []
    if not discovered:
        tests_dir = root / "compiler" / "stage1" / "tests"
        if not tests_dir.is_dir():
            reason = "compiler/stage1/tests directory not found"
        else:
            reason = "no runnable stage1 test files discovered in compiler/stage1/tests"
        return [
            make_row(
                "stage1_selftests",
                "stage1/selftests",
                "SKIP",
                detail=reason,
            )
        ]

    if quick:
        return [
            make_row(
                "stage1_selftests",
                f"stage1/{item['name']}",
                "SKIP",
                detail="--quick skips slow tier",
            )
            for item in discovered
        ]

    if compiler is None:
        return [
            make_row(
                "stage1_selftests",
                f"stage1/{item['name']}",
                "FAIL",
                detail="compiler binary not found (build compiler/ or pass --x-bin)",
            )
            for item in discovered
        ]

    for item in discovered:
        cmd = [str(compiler), "run", str(item["path"])]
        run_env = env.copy()
        run_env.pop("X_STDLIB", None)
        mode = "standalone"
        if item["module_mode"]:
            run_env["X_STDLIB"] = str(root / "compiler" / "stage1" / "src")
            mode = "module"
        attempts = 0
        proc: dict[str, Any] = {}
        ok = False
        while attempts < 2:
            attempts += 1
            proc = run_process(cmd, root, run_env, timeout)
            stdout = proc["stdout"]
            # Some testing-module runs fail via nonzero exit; also guard
            # against an explicit FAIL line with exit 0.
            has_fail_line = any(
                line.startswith("FAIL") for line in stdout.splitlines()
            )
            ok = proc["returncode"] == 0 and not proc["timed_out"] and not has_fail_line
            if ok or proc["timed_out"]:
                break
            time.sleep(0.5)
        stdout = proc["stdout"]
        last = last_nonempty_line(stdout)
        if proc["timed_out"]:
            result_label = "TIMEOUT"
            detail = f"timed out after {timeout}s"
        elif ok:
            result_label = last or "exit 0"
            detail = f"{mode} run" + (f", attempts {attempts}" if attempts > 1 else "")
        else:
            result_label = f"exit {proc['returncode']}"
            detail = last or (tail_lines(proc["stderr"], 1) or ["no output"])[0]
        rows.append(
            make_row(
                "stage1_selftests",
                f"stage1/{item['name']}",
                "PASS" if ok else "FAIL",
                result=truncate(result_label, 80),
                detail=detail,
                elapsed=proc["elapsed_seconds"],
                attempts=attempts,
                command=cmd,
                returncode=proc["returncode"],
                timed_out=proc["timed_out"],
                stdout_tail=tail_lines(stdout, 12),
                stderr_tail=tail_lines(proc["stderr"], 12),
                extra={"module_mode": item["module_mode"]},
            )
        )
    return rows


# ---------------------------------------------------------------------------
# Tier: stage0_runtime selftest
# ---------------------------------------------------------------------------


def run_stage0_runtime(
    root: pathlib.Path,
    env: dict[str, str],
    timeout: int,
    compiler: pathlib.Path | None,
) -> dict[str, Any]:
    selftest = root / "compiler" / "stage0_runtime" / "stage0_runtime_selftest.x"
    rel = rel_posix(selftest, root)
    if not selftest.is_file():
        return make_row(
            "stage0_runtime",
            "stage0_runtime/selftest",
            "SKIP",
            detail=f"not present: {rel}",
        )
    if compiler is None:
        return make_row(
            "stage0_runtime",
            "stage0_runtime/selftest",
            "FAIL",
            detail="compiler binary not found (build compiler/ or pass --x-bin)",
        )
    cmd = [str(compiler), "run", str(selftest)]
    run_env = env.copy()
    run_env.pop("X_STDLIB", None)
    attempts = 0
    proc: dict[str, Any] = {}
    ok = False
    while attempts < 2:
        attempts += 1
        proc = run_process(cmd, root, run_env, timeout)
        stdout = proc["stdout"]
        has_fail_line = any(line.startswith("FAIL") for line in stdout.splitlines())
        ok = proc["returncode"] == 0 and not proc["timed_out"] and not has_fail_line
        if ok or proc["timed_out"]:
            break
        time.sleep(0.5)
    stdout = proc["stdout"]
    last = last_nonempty_line(stdout)
    if proc["timed_out"]:
        result_label = "TIMEOUT"
        detail = f"timed out after {timeout}s"
    elif ok:
        result_label = last or "exit 0"
        detail = "selftest passed" + (f", attempts {attempts}" if attempts > 1 else "")
    else:
        result_label = f"exit {proc['returncode']}"
        detail = last or (tail_lines(proc["stderr"], 1) or ["no output"])[0]
    return make_row(
        "stage0_runtime",
        "stage0_runtime/selftest",
        "PASS" if ok else "FAIL",
        result=truncate(result_label, 80),
        detail=detail,
        elapsed=proc["elapsed_seconds"],
        attempts=attempts,
        command=cmd,
        returncode=proc["returncode"],
        timed_out=proc["timed_out"],
        stdout_tail=tail_lines(stdout, 12),
        stderr_tail=tail_lines(proc["stderr"], 12),
    )


# ---------------------------------------------------------------------------
# Tier: language tests
# ---------------------------------------------------------------------------


def run_language_tests(
    root: pathlib.Path,
    env: dict[str, str],
    timeout: int,
) -> dict[str, Any]:
    runner = root / "test" / "language" / "run.py"
    rel = rel_posix(runner, root)
    if not runner.is_file():
        return make_row(
            "language",
            "language/tests",
            "SKIP",
            detail=f"not present: {rel}",
        )
    cmd = [sys.executable, "-I", str(runner)]
    attempts = 0
    proc: dict[str, Any] = {}
    ok = False
    summary: str | None = None
    while attempts < 2:
        attempts += 1
        proc = run_process(cmd, root, env, timeout)
        stdout = proc["stdout"]
        matches = LANGUAGE_SUMMARY_RE.findall(stdout)
        summary = None
        if matches:
            passed_count, total_count = matches[-1]
            summary = f"{passed_count}/{total_count} language tests passed"
            match_ok = int(total_count) > 0 and int(passed_count) == int(total_count)
        else:
            match_ok = False
        ok = proc["returncode"] == 0 and not proc["timed_out"] and match_ok
        if ok or proc["timed_out"]:
            break
        time.sleep(0.5)
    stdout = proc["stdout"]
    if summary is not None:
        result_label = summary
    elif proc["timed_out"]:
        result_label = "TIMEOUT"
    else:
        result_label = f"exit {proc['returncode']}"
    if proc["timed_out"]:
        detail = f"timed out after {timeout}s"
    elif ok:
        detail = "passed" + (f", attempts {attempts}" if attempts > 1 else "")
    else:
        failed_lines = [ln for ln in stdout.splitlines() if ln.startswith("FAIL")]
        detail = failed_lines[-1] if failed_lines else (last_nonempty_line(stdout) or "no summary")
    return make_row(
        "language",
        "language/tests",
        "PASS" if ok else "FAIL",
        result=result_label,
        detail=detail,
        elapsed=proc["elapsed_seconds"],
        attempts=attempts,
        command=cmd,
        returncode=proc["returncode"],
        timed_out=proc["timed_out"],
        stdout_tail=tail_lines(stdout, 12),
        stderr_tail=tail_lines(proc["stderr"], 12),
    )


# ---------------------------------------------------------------------------
# Tier: verify_all.py (--full only)
# ---------------------------------------------------------------------------


def default_verify_all_path(root: pathlib.Path) -> pathlib.Path:
    workspace = root.parents[1] if len(root.parents) >= 2 else root.parent
    return workspace / "tmp" / "api-audit" / "verify_all.py"


def run_verify_all(
    root: pathlib.Path,
    env: dict[str, str],
    timeout: int,
    compiler: pathlib.Path | None,
    *,
    requested: bool,
    quick: bool,
    script_path: pathlib.Path,
) -> dict[str, Any]:
    row_name = "verify_all.py"
    if not requested:
        return make_row(
            "verify_all",
            row_name,
            "SKIP",
            detail="not requested (pass --full to run the full stdlib harness)",
        )
    if quick:
        return make_row(
            "verify_all",
            row_name,
            "SKIP",
            detail="--quick skips the slow --full verify_all tier",
        )
    if not script_path.is_file():
        return make_row(
            "verify_all",
            row_name,
            "SKIP",
            detail=f"missing script: {script_path} (verify_all.py not present; --full tier skipped)",
        )
    with tempfile.TemporaryDirectory(prefix="xstage0_verify_all_") as td:
        json_path = pathlib.Path(td) / "verify_all.json"
        log_path = pathlib.Path(td) / "verify_all.log"
        cmd = [
            sys.executable,
            "-I",
            str(script_path),
            "--json",
            str(json_path),
            "--log",
            str(log_path),
        ]
        if compiler is not None:
            cmd.extend(["--x-bin", str(compiler)])
        proc = run_process(cmd, root, env, timeout)
    stdout = proc["stdout"]
    stdlib_match = VERIFY_ALL_STDLIB_RE.search(stdout)
    language_match = VERIFY_ALL_LANGUAGE_RE.search(stdout)
    parts: list[str] = []
    if stdlib_match:
        parts.append(
            f"stdlib {stdlib_match.group(1)}/{stdlib_match.group(2)} PASS"
            f" ({stdlib_match.group(3)} FAIL, {stdlib_match.group(4)} TIMEOUT,"
            f" {stdlib_match.group(5)} ERROR)"
        )
    if language_match:
        parts.append(f"language {language_match.group(1)}")
    ok = proc["returncode"] == 0 and not proc["timed_out"]
    if proc["timed_out"]:
        result_label = "TIMEOUT"
        detail = f"timed out after {timeout}s"
    else:
        result_label = "verify_all PASS" if ok else f"verify_all FAIL (exit {proc['returncode']})"
        detail = "; ".join(parts) if parts else "see output"
        if not ok:
            failed_line = None
            for line in stdout.splitlines():
                if line.startswith("failed tests:") or line.startswith("language:"):
                    failed_line = line
            if failed_line:
                detail = failed_line
    return make_row(
        "verify_all",
        row_name,
        "PASS" if ok else "FAIL",
        result=result_label,
        detail=detail,
        elapsed=proc["elapsed_seconds"],
        command=cmd,
        returncode=proc["returncode"],
        timed_out=proc["timed_out"],
        stdout_tail=tail_lines(stdout, 15),
        stderr_tail=tail_lines(proc["stderr"], 12),
    )


# ---------------------------------------------------------------------------
# Reporting
# ---------------------------------------------------------------------------


def render_table(rows: list[dict[str, Any]]) -> list[str]:
    headers = ["STATUS", "TIER / CHECK", "RESULT", "TIME", "DETAIL"]
    data: list[list[str]] = []
    for row in rows:
        time_text = f"{row['elapsed_seconds']:.2f}s"
        if row.get("attempts", 1) > 1:
            time_text += f" x{row['attempts']}"
        data.append(
            [
                row["status"],
                row["check"],
                truncate(row.get("result") or "-", 46),
                time_text,
                truncate(row.get("detail") or "", 120),
            ]
        )
    widths = [len(h) for h in headers]
    for cells in data:
        for i, cell in enumerate(cells):
            widths[i] = max(widths[i], len(cell))
    sep = "+" + "+".join("-" * (w + 2) for w in widths) + "+"

    def fmt(cells: list[str]) -> str:
        return "| " + " | ".join(cell.ljust(widths[i]) for i, cell in enumerate(cells)) + " |"

    lines = [sep, fmt(headers), sep]
    for cells in data:
        lines.append(fmt(cells))
    lines.append(sep)
    return lines


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Unified X stage0 verification entry point (standard library only, "
            "run with python -I)."
        )
    )
    parser.add_argument(
        "--quick",
        action="store_true",
        help=(
            "skip slow tiers: compiler/tests/run_all.py suites and stage1 "
            "selftests (also skips --full verify_all)"
        ),
    )
    parser.add_argument(
        "--full",
        action="store_true",
        help="also run verify_all.py from the workspace tmp/api-audit directory",
    )
    parser.add_argument(
        "--smoke",
        action="store_true",
        help="forward --smoke to compiler/tools/stage0_check.py",
    )
    parser.add_argument(
        "--x-bin",
        default=None,
        metavar="PATH",
        help="compiler binary to use (sets X_BIN for all tiers)",
    )
    parser.add_argument(
        "--json",
        default=None,
        metavar="OUT",
        help="write the machine-readable JSON result to OUT",
    )
    parser.add_argument(
        "--timeout",
        type=int,
        default=DEFAULT_TIMEOUT,
        metavar="SECONDS",
        help=f"per-tier timeout in seconds (default {DEFAULT_TIMEOUT})",
    )
    parser.add_argument(
        "--verify-all-script",
        default=None,
        metavar="PATH",
        help=(
            "verify_all.py location for --full (default: "
            "<workspace>/tmp/api-audit/verify_all.py)"
        ),
    )
    parser.add_argument(
        "--verify-all-timeout",
        type=int,
        default=DEFAULT_VERIFY_ALL_TIMEOUT,
        metavar="SECONDS",
        help=(
            "timeout for the --full verify_all tier in seconds "
            f"(default {DEFAULT_VERIFY_ALL_TIMEOUT})"
        ),
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    configure_streams()
    args = parse_args(sys.argv[1:] if argv is None else argv)

    if args.x_bin is not None:
        candidate = pathlib.Path(args.x_bin)
        if not candidate.is_absolute():
            candidate = (pathlib.Path.cwd() / candidate).resolve()
        else:
            candidate = candidate.resolve()
        if not candidate.is_file():
            print(f"error: --x-bin not found or not a file: {args.x_bin}", file=sys.stderr)
            return 2

    compiler = resolve_compiler(ROOT, args.x_bin)
    if args.x_bin is not None and compiler is None:
        print(f"error: --x-bin not found or not a file: {args.x_bin}", file=sys.stderr)
        return 2

    env = base_env(compiler)
    verify_all_script = (
        pathlib.Path(args.verify_all_script).resolve()
        if args.verify_all_script
        else default_verify_all_path(ROOT)
    )

    if args.quick:
        mode = "quick"
    elif args.full:
        mode = "full"
    else:
        mode = "standard"

    print("=== X stage0 统一验证 / X stage0 unified verification ===")
    print(f"root: {ROOT}")
    print(f"mode: {mode}" + (" (--quick skips slow tiers)" if args.quick else ""))
    print(f"compiler: {compiler if compiler else '(not found)'}")
    print(f"timeout: {args.timeout}s per tier")
    print("")

    rows: list[dict[str, Any]] = []
    started = time.monotonic()

    rows.append(run_stage0_check(ROOT, env, args.timeout, args.smoke))

    run_all_script = ROOT / "compiler" / "tests" / "run_all.py"
    if args.quick:
        if run_all_script.is_file():
            detail = (
                "--quick skips slow tier "
                "(run python -I compiler/tests/run_all.py directly)"
            )
        else:
            detail = f"missing script: {rel_posix(run_all_script, ROOT)}"
        rows.append(
            make_row(
                "compiler_suites",
                "compiler/tests/run_all.py",
                "SKIP",
                detail=detail,
            )
        )
    else:
        rows.append(run_compiler_suites(ROOT, env, args.timeout, compiler))

    rows.extend(
        run_stage1_tests(ROOT, env, args.timeout, compiler, args.quick)
    )
    rows.append(run_stage0_runtime(ROOT, env, args.timeout, compiler))
    rows.append(run_language_tests(ROOT, env, args.timeout))
    rows.append(
        run_verify_all(
            ROOT,
            env,
            args.verify_all_timeout,
            compiler,
            requested=args.full,
            quick=args.quick,
            script_path=verify_all_script,
        )
    )

    total_elapsed = round(time.monotonic() - started, 3)
    passed = sum(1 for row in rows if row["status"] == "PASS")
    failed = sum(1 for row in rows if row["status"] == "FAIL")
    skipped = sum(1 for row in rows if row["status"] == "SKIP")
    overall = "PASS" if failed == 0 else "FAIL"

    print("--- results ---")
    for line in render_table(rows):
        print(line)

    failed_rows = [row for row in rows if row["status"] == "FAIL"]
    if failed_rows:
        print("")
        print("--- failure details ---")
        for row in failed_rows:
            print(f"* {row['check']} (exit {row['returncode']}, {row['elapsed_seconds']:.2f}s)")
            if row["command"]:
                print("  command: " + " ".join(row["command"]))
            for line in row["stdout_tail"]:
                print("  stdout| " + line)
            for line in row["stderr_tail"]:
                print("  stderr| " + line)

    print("")
    print("--- summary ---")
    print(
        f"checks: {len(rows)} total, {passed} PASS, {failed} FAIL, "
        f"{skipped} SKIP; elapsed {total_elapsed:.2f}s"
    )
    if failed_rows:
        print("failed: " + ", ".join(row["check"] for row in failed_rows))
    print(f"RESULT: {overall}")

    report = {
        "tool": "compiler/tools/stage0_verify.py",
        "timestamp_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(
            timespec="seconds"
        ),
        "root": str(ROOT),
        "mode": mode,
        "quick": bool(args.quick),
        "full": bool(args.full),
        "smoke": bool(args.smoke),
        "x_bin": str(compiler) if compiler else None,
        "status": overall,
        "elapsed_seconds": total_elapsed,
        "timeout_seconds": args.timeout,
        "verify_all_script": str(verify_all_script),
        "totals": {
            "checks": len(rows),
            "passed": passed,
            "failed": failed,
            "skipped": skipped,
        },
        "checks": rows,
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
