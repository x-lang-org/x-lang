#!/usr/bin/env python3
"""Selfhost acceptance suite for the Round 2/3 X compiler capabilities.

Usage (from anywhere, standard library only, run with ``python -I``):

    python -I compiler/stage1/tests/run_selfhost_suite.py
    python -I compiler/stage1/tests/run_selfhost_suite.py --quick
    python -I compiler/stage1/tests/run_selfhost_suite.py --json <tmp>/selfhost.json
    python -I compiler/stage1/tests/run_selfhost_suite.py --filter gc
    python -I compiler/stage1/tests/run_selfhost_suite.py --stage1-bin <path>

What it checks (every check reports PASS, FAIL or SKIP):

* ``interp``        pure-X XIR interpreter (``x run --interp``/``x interp``/
                    ``x --interp``) matches the C23 reference stdout bytes on
                    the acceptance fixtures, plus a runtime-trap check;
* ``ftlc``          FTLC middle end: ``--pipeline legacy`` and
                    ``--pipeline xir-opt`` on ``x xir``/``x build``,
                    ``--facts <json>`` (``x-stage0-facts-v1`` schema),
                    ``--cache`` hit/store behaviour under an isolated
                    ``X_CACHE``, and ``x diff-opt`` debug/release match;
* ``native_llvm``   XIR->x86-64 native backend (``--native``/``--legacy-c``)
                    and XIR->LLVM backend (``--emit-llvm``/``--emit=llvm``)
                    in both ``--debug`` and ``--release`` modes, with stdout
                    equality against the ``--legacy-c`` reference;
* ``aot_jit``       AOT execution vs JIT execution and interpreter stdout
                    consistency for the scalar and general fixtures;
* ``gc``            the four pure-X collectors (``--gc=lxr|zgc|greentea|datas``
                    and ``--gc <name>``), allocation/reclamation pressure
                    fixtures, and the hard check that the default GC is LXR
                    (``gc_default_probe.x`` + ``x env``/help text);
* ``cli_parity``    stage0 vs stage1 CLI smoke parity (help, version, env,
                    check, xir, emit-c) using a stage1 executable built from
                    ``compiler/stage1/src`` if not supplied via ``--stage1-bin``;
* ``baseline``      stage0 regression smoke (fixtures on the default C23
                    pipeline) so the script also runs on a baseline tree.

When a Round 2/3 capability is not wired into the compiler yet, the affected
checks report SKIP with the exact probe that failed (for example ``x build:
unknown option `--native```), so the script is a single command regression
gate once the branches are merged.  Exit status: 0 when no check failed
(SKIP is allowed), 1 on FAIL, 2 for usage/configuration errors.

This script only writes inside temporary directories; it does not modify the
repository.
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
from typing import Any

HERE = pathlib.Path(__file__).resolve().parent
STAGE1 = HERE.parent
ROOT = STAGE1.parents[1]
SRC = STAGE1 / "src"
FIXTURES = HERE / "selfhost_fixtures"
DEFAULT_TIMEOUT = 240
EXE_SUFFIX = ".exe" if os.name == "nt" else ""
UNKNOWN_OPTION_RE = re.compile(r"unknown option|unknown command|unrecognized|not supported|invalid --emit value")


# ---------------------------------------------------------------------------
# discovery / process helpers
# ---------------------------------------------------------------------------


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
    raise SystemExit("cannot find X compiler; build compiler/ (dune build) or set X_BIN")


def find_stage1() -> pathlib.Path | None:
    for name in ("stage1.exe", "stage1"):
        for base in (ROOT / "compiler", ROOT / "compiler" / "stage1", ROOT / "compiler" / "_build" / "default" / "bin"):
            candidate = base / name
            if candidate.is_file() and os.access(candidate, os.X_OK):
                return candidate
    return None


def norm_bytes(data: bytes) -> bytes:
    return data.replace(b"\r\n", b"\n").replace(b"\r", b"\n")


def text_tail(data: bytes, limit: int = 400) -> str:
    text = norm_bytes(data).decode("utf-8", errors="replace").strip()
    return text[-limit:] if len(text) > limit else text


def error_summary(proc: dict[str, Any], limit: int = 160) -> str:
    """First diagnostic line of a failed compiler run (skips usage bodies)."""
    raw = norm_bytes(proc["stderr"] + proc["stdout"]).decode("utf-8", errors="replace")
    lines = [ln.strip() for ln in raw.split("\n") if ln.strip()]
    for ln in lines:
        if UNKNOWN_OPTION_RE.search(ln) or ln.startswith("x ") or ln.startswith("x:") \
                or ": error:" in ln or "error:" in ln:
            return ln[:limit]
    return (lines[0] if lines else "")[:limit] or f"exit {proc['returncode']}"


def run_cmd(argv, *, cwd: pathlib.Path = ROOT, env: dict[str, str] | None = None,
            timeout: int = DEFAULT_TIMEOUT, stdin_path: pathlib.Path | None = None,
            stdin_bytes: bytes | None = None) -> dict[str, Any]:
    """Run a command, returning stdout/stderr bytes, rc, elapsed, timed_out."""
    start = time.perf_counter()
    in_fh = None
    try:
        if stdin_path is not None:
            in_fh = open(stdin_path, "rb")
        proc = subprocess.run(
            [str(a) for a in argv],
            cwd=str(cwd),
            env=env,
            stdin=in_fh if in_fh is not None else (subprocess.DEVNULL if stdin_bytes is None else None),
            input=stdin_bytes,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=timeout,
        )
        return {
            "returncode": proc.returncode,
            "stdout": proc.stdout,
            "stderr": proc.stderr,
            "elapsed": time.perf_counter() - start,
            "timed_out": False,
        }
    except subprocess.TimeoutExpired as exc:
        return {
            "returncode": -1,
            "stdout": exc.stdout or b"",
            "stderr": (exc.stderr or b"") + f"\n[timeout after {timeout}s]".encode(),
            "elapsed": time.perf_counter() - start,
            "timed_out": True,
        }
    finally:
        if in_fh is not None:
            in_fh.close()


def is_unknown_option(proc: dict[str, Any]) -> bool:
    if proc["returncode"] == 0:
        return False
    # The compiler prints `x <cmd>: unknown option ...` (or `x: unknown
    # command ...`) before a long help block, so look at the head as well as
    # the tail of the diagnostic text.
    raw = norm_bytes(proc["stderr"] + proc["stdout"]).decode("utf-8", errors="replace")
    head = raw[:600]
    tail = raw[-400:] if len(raw) > 400 else raw
    return bool(UNKNOWN_OPTION_RE.search(head) or UNKNOWN_OPTION_RE.search(tail))


# ---------------------------------------------------------------------------
# suite recorder
# ---------------------------------------------------------------------------


class Suite:
    def __init__(self, tmp: pathlib.Path) -> None:
        self.tmp = tmp
        self.rows: list[dict[str, Any]] = []
        self.counts = {"PASS": 0, "FAIL": 0, "SKIP": 0}

    def record(self, area: str, name: str, status: str, detail: str = "",
               elapsed: float | None = None) -> None:
        self.counts[status] = self.counts.get(status, 0) + 1
        row = {
            "area": area,
            "name": name,
            "status": status,
            "detail": detail[:600],
            "elapsed_seconds": round(elapsed, 3) if elapsed is not None else None,
        }
        self.rows.append(row)
        suffix = f" ({detail[:220]})" if detail else ""
        print(f"[{status}] {area}/{name}{suffix}", flush=True)

    def expect_rc(self, area: str, name: str, proc: dict[str, Any],
                  expected_rc: int | tuple[int, ...] = 0) -> bool:
        codes = expected_rc if isinstance(expected_rc, tuple) else (expected_rc,)
        if proc["timed_out"]:
            self.record(area, name, "FAIL", f"timed out after {proc['elapsed']:.0f}s",
                        proc["elapsed"])
            return False
        if proc["returncode"] not in codes:
            self.record(area, name, "FAIL",
                        f"exit {proc['returncode']}, want {codes}: "
                        f"{error_summary(proc, 300)}",
                        proc["elapsed"])
            return False
        return True


# ---------------------------------------------------------------------------
# reference execution (baseline C23 pipeline)
# ---------------------------------------------------------------------------


def build_fixture(x: pathlib.Path, src: pathlib.Path, out_exe: pathlib.Path,
                  env: dict[str, str], extra_args: list[str] | None = None,
                  build_dir: pathlib.Path | None = None) -> dict[str, Any]:
    """Run `x build src -o out_exe [extra_args]` with a per-call -C safe cwd."""
    argv = [x, "build", src.resolve(), "-o", out_exe.resolve()] + (extra_args or [])
    if build_dir is not None:
        build_dir.mkdir(parents=True, exist_ok=True)
        # `-C` must be the first command option; paths are made absolute by
        # the caller via resolve() below.
        argv = [x, "build", "-C", str(build_dir.resolve()), str(src.resolve())] \
            + ["-o", str(out_exe.resolve())] + (extra_args or [])
    return run_cmd(argv, cwd=ROOT, env=env)


def run_fixture_executable(exe: pathlib.Path, args: list[str], *,
                           stdin_bytes: bytes | None = None,
                           cwd: pathlib.Path | None = None,
                           env: dict[str, str] | None = None,
                           timeout: int = DEFAULT_TIMEOUT) -> dict[str, Any]:
    return run_cmd([exe] + args, cwd=cwd or exe.parent, env=env,
                   stdin_bytes=stdin_bytes, timeout=timeout)


def compile_and_run_c23(x: pathlib.Path, src: pathlib.Path, args: list[str],
                        work: pathlib.Path, env: dict[str, str],
                        label: str, timeout: int = DEFAULT_TIMEOUT) -> dict[str, Any]:
    """Build src with the default C23 pipeline and run it; returns a result
    dict with ok/stdout/stderr/rc/build_seconds/run_seconds."""
    exe = work / f"ref_{label}{EXE_SUFFIX}"
    b = build_fixture(x, src, exe, env, build_dir=work / "obj")
    if b["returncode"] != 0 or not exe.exists():
        return {"ok": False, "stage": "build", "detail": text_tail(b["stderr"] + b["stdout"]),
                "stdout": b"", "stderr": b["stderr"], "rc": b["returncode"]}
    r = run_fixture_executable(exe, args, cwd=work, env=env, timeout=timeout)
    return {"ok": True, "stdout": r["stdout"], "stderr": r["stderr"], "rc": r["returncode"],
            "timed_out": r["timed_out"], "build_seconds": b["elapsed"], "run_seconds": r["elapsed"],
            "exe": exe}


# ---------------------------------------------------------------------------
# area: baseline smoke (works on the baseline tree)
# ---------------------------------------------------------------------------


def area_baseline(suite: Suite, x: pathlib.Path, env: dict[str, str]) -> None:
    area = "baseline"
    work = suite.tmp / "baseline"
    work.mkdir(exist_ok=True)
    for name in ("cli_hello", "arithmetic_core", "exit_code"):
        src = FIXTURES / f"{name}.x"
        res = compile_and_run_c23(x, src, [], work, env, f"baseline_{name}")
        if not res["ok"]:
            suite.record(area, name, "FAIL", f"build failed: {res['detail']}")
            continue
        want = 7 if name == "exit_code" else 0
        if res["rc"] != want:
            suite.record(area, name, "FAIL",
                         f"exit {res['rc']}, want {want}: {text_tail(res['stderr'], 200)}")
        else:
            suite.record(area, name, "PASS",
                         f"rc={res['rc']} stdout={len(res['stdout'])}B "
                         f"build={res['build_seconds']:.2f}s run={res['run_seconds']:.3f}s")
    # stage0 xir/check smoke
    chk = run_cmd([x, "check", FIXTURES / "cli_hello.x"], cwd=ROOT, env=env)
    suite.expect_rc(area, "check", chk, 0) and suite.record(area, "check", "PASS", "silent")
    xir_res = run_cmd([x, "xir", FIXTURES / "cli_hello.x"], cwd=ROOT, env=env)
    if xir_res["returncode"] == 0 and b"function" in xir_res["stdout"]:
        suite.record(area, "xir", "PASS", f"{len(xir_res['stdout'])} bytes")
    else:
        suite.record(area, "xir", "FAIL", f"rc={xir_res['returncode']}")


# ---------------------------------------------------------------------------
# area: interp (pure-X interpreter)
# ---------------------------------------------------------------------------


def interpreter_invocation_candidates(x: pathlib.Path, src: pathlib.Path,
                                      args: list[str] | None = None) -> list[list[str]]:
    """All CLI spellings the pure-X interpreter may expose."""
    tail = ["--"] + (args or []) if args else []
    return [
        [x, "run", src, "--interp"] + tail,
        [x, "--interp", src] + tail,
        [x, "interp", src] + tail,
        [x, "run", "--interp", src] + tail,
    ]


def area_interp(suite: Suite, x: pathlib.Path, env: dict[str, str], quick: bool) -> None:
    area = "interp"
    work = suite.tmp / "interp"
    work.mkdir(exist_ok=True)
    fixtures = ["interp_scalar", "cli_hello", "arithmetic_core"]
    if not quick:
        fixtures.append("stage1_seed_module")
    # Reference outputs from the C23 pipeline.
    refs: dict[str, dict[str, Any]] = {}
    for name in fixtures:
        refs[name] = compile_and_run_c23(x, FIXTURES / f"{name}.x", [], work, env, f"interp_{name}")
        if not refs[name]["ok"]:
            suite.record(area, name, "FAIL", f"reference build failed: {refs[name]['detail']}")
    # Probe which invocation spelling works (first that does not report an
    # unknown option/command) and then use that one for every fixture.
    probe_src = FIXTURES / "cli_hello.x"
    chosen: list[str] | None = None
    last_detail = ""
    for argv in interpreter_invocation_candidates(x, probe_src):
        proc = run_cmd(argv, cwd=ROOT, env=env)
        if is_unknown_option(proc):
            last_detail = error_summary(proc)
            continue
        if proc["returncode"] == 0 and proc["stdout"]:
            chosen = argv
            break
        last_detail = f"rc={proc['returncode']} {text_tail(proc['stderr'], 160)}"
    if chosen is None:
        suite.record(area, "invocation", "SKIP",
                     f"no interpreter CLI found; probe: {last_detail or 'all spellings rejected'}")
        for name in fixtures:
            suite.record(area, name, "SKIP", "interpreter CLI not wired yet")
        suite.record(area, "trap", "SKIP", "interpreter CLI not wired yet")
        return

    def invoke(src: pathlib.Path, args: list[str] | None = None) -> dict[str, Any]:
        tail = ["--"] + list(args) if args else []
        if chosen[1] == "run" and "--interp" in chosen:
            return run_cmd([x, "run", src, "--interp"] + tail, cwd=ROOT, env=env)
        if chosen[1] == "--interp":
            return run_cmd([x, "--interp", src] + tail, cwd=ROOT, env=env)
        if chosen[1] == "interp":
            return run_cmd([x, "interp", src] + tail, cwd=ROOT, env=env)
        return run_cmd([x, "run", "--interp", src] + tail, cwd=ROOT, env=env)

    for name in fixtures:
        ref = refs[name]
        if not ref["ok"]:
            continue
        proc = invoke(FIXTURES / f"{name}.x")
        if is_unknown_option(proc):
            suite.record(area, name, "SKIP", error_summary(proc))
            continue
        if proc["returncode"] != ref["rc"]:
            suite.record(area, name, "FAIL",
                         f"exit {proc['returncode']} != C23 {ref['rc']}: {text_tail(proc['stderr'], 240)}",
                         proc["elapsed"])
        elif proc["stdout"] != ref["stdout"]:
            suite.record(area, name, "FAIL",
                         f"stdout differs from C23 ({len(proc['stdout'])} vs {len(ref['stdout'])} bytes)",
                         proc["elapsed"])
        else:
            suite.record(area, name, "PASS",
                         f"stdout identical to C23 ({len(proc['stdout'])}B), rc={ref['rc']}",
                         proc["elapsed"])

    # trap fixture: division by zero must exit non-zero with stderr and print
    # only the bytes before the trap.
    trap_proc = invoke(FIXTURES / "interp_trap.x")
    if is_unknown_option(trap_proc):
        suite.record(area, "trap", "SKIP", error_summary(trap_proc))
    else:
        ok = trap_proc["returncode"] != 0 and b"trap-fixture:before" in trap_proc["stdout"] \
            and b"trap-fixture:unreachable" not in trap_proc["stdout"] and trap_proc["stderr"] != b""
        suite.record(area, "trap", "PASS" if ok else "FAIL",
                     f"rc={trap_proc['returncode']} stdout={trap_proc['stdout']!r} stderr={text_tail(trap_proc['stderr'], 160)!r}",
                     trap_proc["elapsed"])


# ---------------------------------------------------------------------------
# area: ftlc (pipeline / facts / cache / diff-opt)
# ---------------------------------------------------------------------------


def area_ftlc(suite: Suite, x: pathlib.Path, env: dict[str, str]) -> None:
    area = "ftlc"
    work = suite.tmp / "ftlc"
    work.mkdir(exist_ok=True)
    src = FIXTURES / "cli_hello.x"

    # 1. --pipeline on x xir: legacy output must be byte-identical to plain
    # xir; xir-opt must produce valid (possibly optimized) XIR that still
    # compiles and runs to the same stdout.
    plain = run_cmd([x, "xir", src], cwd=ROOT, env=env)
    if plain["returncode"] != 0:
        suite.record(area, "pipeline/base_xir", "FAIL", text_tail(plain["stderr"]))
    legacy = run_cmd([x, "xir", src, "--pipeline", "legacy"], cwd=ROOT, env=env)
    if is_unknown_option(legacy):
        suite.record(area, "pipeline/legacy", "SKIP", error_summary(legacy))
    elif legacy["returncode"] != 0:
        suite.record(area, "pipeline/legacy", "FAIL", error_summary(legacy, 240))
    elif norm_bytes(legacy["stdout"]) != norm_bytes(plain["stdout"]):
        suite.record(area, "pipeline/legacy", "FAIL", "legacy pipeline xir differs from default xir")
    else:
        suite.record(area, "pipeline/legacy", "PASS", "byte-identical to default xir")

    opt_xir = work / "hello_opt.xir"
    opt = run_cmd([x, "xir", src, "--pipeline", "xir-opt"], cwd=ROOT, env=env, timeout=DEFAULT_TIMEOUT)
    if is_unknown_option(opt):
        suite.record(area, "pipeline/xir_opt", "SKIP", error_summary(opt))
    elif opt["returncode"] != 0:
        suite.record(area, "pipeline/xir_opt", "FAIL", error_summary(opt, 240))
    else:
        opt_xir.write_bytes(opt["stdout"])
        if b"function" not in opt["stdout"]:
            suite.record(area, "pipeline/xir_opt", "FAIL", "xir-opt output has no functions")
        else:
            suite.record(area, "pipeline/xir_opt", "PASS",
                         f"{len(opt['stdout'])} bytes, {opt['stdout'].count(b'function')} functions")

    # xir-opt through build must run to the same output on the general fixture.
    ref = compile_and_run_c23(x, src, [], work, env, "ftlc_ref")
    build_opt_exe = work / f"hello_opt{EXE_SUFFIX}"
    build_opt = build_fixture(x, src, build_opt_exe, env, ["--pipeline", "xir-opt"],
                              build_dir=work / "obj_opt")
    if is_unknown_option(build_opt):
        suite.record(area, "pipeline/build_xir_opt", "SKIP", error_summary(build_opt))
    elif build_opt["returncode"] != 0 or not build_opt_exe.exists():
        suite.record(area, "pipeline/build_xir_opt", "FAIL", error_summary(build_opt, 240))
    else:
        run_opt = run_fixture_executable(build_opt_exe, [], cwd=work, env=env)
        same = ref["ok"] and run_opt["returncode"] == ref["rc"] and run_opt["stdout"] == ref["stdout"]
        suite.record(area, "pipeline/build_xir_opt", "PASS" if same else "FAIL",
                     "stdout matches reference" if same else
                     f"rc={run_opt['returncode']} stdout={run_opt['stdout']!r}")

    # 2. --facts: JSON facts file with the x-stage0-facts-v1 schema.
    facts_path = work / "facts.json"
    for form_label, spelling in (("space", ["--facts", str(facts_path)]),
                                 ("equals", [f"--facts={facts_path}"])):
        if facts_path.exists():
            facts_path.unlink()
        facts_proc = run_cmd([x, "xir", src] + spelling, cwd=ROOT, env=env)
        if is_unknown_option(facts_proc):
            suite.record(area, f"facts/{form_label}", "SKIP", error_summary(facts_proc))
            continue
        if facts_proc["returncode"] != 0:
            suite.record(area, f"facts/{form_label}", "FAIL",
                         error_summary(facts_proc, 240))
            continue
        if not facts_path.exists():
            suite.record(area, f"facts/{form_label}", "FAIL", "facts file was not written")
            continue
        try:
            payload = json.loads(facts_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            suite.record(area, f"facts/{form_label}", "FAIL", f"invalid JSON: {exc}")
            continue
        schema = payload.get("schema")
        funcs = payload.get("functions")
        checks = [
            schema == "x-stage0-facts-v1",
            isinstance(funcs, list) and len(funcs) >= 2,
            all("passes" in f and "ir_instructions_before" in f for f in funcs or []),
            "pipeline" in payload and "program" in payload,
        ]
        suite.record(area, f"facts/{form_label}",
                     "PASS" if all(checks) else "FAIL",
                     f"schema={schema} functions={len(funcs or [])}")
        # --facts on build too.
        build_facts = work / "build_facts.json"
        if build_facts.exists():
            build_facts.unlink()
        bf = build_fixture(x, src, work / f"facts_exe{EXE_SUFFIX}", env,
                           ["--pipeline", "xir-opt", "--facts", str(build_facts)],
                           build_dir=work / "obj_facts")
        if bf["returncode"] == 0 and build_facts.exists():
            suite.record(area, "facts/build", "PASS", "build --facts wrote JSON")
        else:
            suite.record(area, "facts/build", "FAIL",
                         f"rc={bf['returncode']} exists={build_facts.exists()} {error_summary(bf, 200)}")
        break  # first working spelling is enough for both forms

    # 3. --cache: isolated X_CACHE must report a miss/store then a hit.
    cache_env = dict(env)
    cache_env["X_CACHE"] = str(work / "xcache")
    cache_env.pop("X_BUILD_CACHE", None)
    cache_exe = work / f"cached_prog{EXE_SUFFIX}"
    first = run_cmd([x, "build", src, "-o", cache_exe, "--cache", "-v"],
                    cwd=ROOT, env=cache_env)
    if is_unknown_option(first):
        suite.record(area, "cache/build", "SKIP", error_summary(first))
    elif first["returncode"] != 0 or not cache_exe.exists():
        suite.record(area, "cache/build", "FAIL",
                     f"first build rc={first['returncode']} {error_summary(first, 240)}")
    else:
        text1 = norm_bytes(first["stdout"] + first["stderr"]).decode("utf-8", "replace")
        cache_root = work / "xcache"
        entries_before = sum(1 for _ in cache_root.rglob("*")) if cache_root.exists() else 0
        second = run_cmd([x, "build", src, "-o", cache_exe, "--cache", "-v"],
                         cwd=ROOT, env=cache_env)
        text2 = norm_bytes(second["stdout"] + second["stderr"]).decode("utf-8", "replace")
        hit = "cache: hit" in text2 or "cache hit" in text2
        if second["returncode"] != 0:
            suite.record(area, "cache/build", "FAIL",
                         f"second build rc={second['returncode']} {error_summary(second, 240)}")
        elif entries_before == 0:
            suite.record(area, "cache/build", "FAIL",
                         f"no cache entries stored under X_CACHE; verbose={text1[-240:]!r}")
        elif not hit:
            suite.record(area, "cache/build", "FAIL",
                         f"second --cache build did not report a hit; verbose={text2[-240:]!r}")
        else:
            suite.record(area, "cache/build", "PASS",
                         f"stored {entries_before} cache entries, second build hit")
    # run --cache
    run_cache = run_cmd([x, "run", src, "--cache", "-v"], cwd=ROOT, env=cache_env)
    if is_unknown_option(run_cache):
        suite.record(area, "cache/run", "SKIP", error_summary(run_cache))
    elif run_cache["returncode"] != 0 or not norm_bytes(run_cache["stdout"]).startswith(b"hello"):
        suite.record(area, "cache/run", "FAIL", error_summary(run_cache, 240))
    else:
        suite.record(area, "cache/run", "PASS", "run --cache executed the program")

    # 4. x diff-opt: debug (-O0) and release (-O3) results must match.
    for name in ("cli_hello", "arithmetic_core"):
        diff_src = FIXTURES / f"{name}.x"
        dj = run_cmd([x, "diff-opt", diff_src, "--json"], cwd=ROOT, env=env)
        if is_unknown_option(dj):
            suite.record(area, "diff-opt/json", "SKIP", error_summary(dj))
            break
        if dj["returncode"] != 0:
            suite.record(area, f"diff-opt/{name}", "FAIL",
                         f"rc={dj['returncode']} {error_summary(dj, 240)}")
            continue
        try:
            payload = json.loads(norm_bytes(dj["stdout"]).decode("utf-8", "replace"))
        except json.JSONDecodeError as exc:
            suite.record(area, f"diff-opt/{name}", "FAIL", f"invalid JSON: {exc}")
            continue
        checks = [
            payload.get("ok") is True,
            payload.get("matches", {}).get("exit_code") is True,
            payload.get("matches", {}).get("stdout") is True,
            payload.get("matches", {}).get("stderr") is True,
        ]
        suite.record(area, f"diff-opt/{name}", "PASS" if all(checks) else "FAIL",
                     f"ok={payload.get('ok')} matches={payload.get('matches')}")
    else_dj = run_cmd([x, "diff-opt", FIXTURES / "exit_code.x"], cwd=ROOT, env=env)
    if is_unknown_option(else_dj):
        suite.record(area, "diff-opt/human", "SKIP", error_summary(else_dj))
    elif else_dj["returncode"] == 0 and b"MATCH" in else_dj["stdout"]:
        suite.record(area, "diff-opt/human", "PASS",
                     "exit-code fixture MATCH (rc 7 preserved in debug/release)")
    else:
        suite.record(area, "diff-opt/human", "FAIL",
                     f"rc={else_dj['returncode']} out={text_tail(else_dj['stdout'], 200)!r}")


# ---------------------------------------------------------------------------
# area: native_llvm (XIR -> x86-64 + XIR -> LLVM, debug/release)
# ---------------------------------------------------------------------------


def probe_flag(x: pathlib.Path, env: dict[str, str], argv: list[str],
               work: pathlib.Path) -> tuple[bool, dict[str, Any]]:
    """Run an argv that should succeed on a wired compiler; returns
    (unknown, proc) where unknown=True means the option is not recognized."""
    proc = run_cmd(argv, cwd=ROOT, env=env)
    return is_unknown_option(proc), proc


def area_native_llvm(suite: Suite, x: pathlib.Path, env: dict[str, str]) -> None:
    area = "native_llvm"
    work = suite.tmp / "native"
    work.mkdir(exist_ok=True)
    src = FIXTURES / "native_scalar.x"
    ref = compile_and_run_c23(x, src, [], work, env, "native_ref")
    if not ref["ok"] or ref["rc"] != 0:
        suite.record(area, "reference", "FAIL",
                     f"C23 reference failed: {ref.get('detail') or ref.get('stderr')!r}")
        return
    ref_out = ref["stdout"]

    # ---- native x86-64 backend via `x build --native` (--debug/--release)
    for mode_name, mode_args in (("debug", ["--debug"]), ("release", ["--release"])):
        exe = work / f"native_{mode_name}{EXE_SUFFIX}"
        b = build_fixture(x, src, exe, env, ["--native"] + mode_args, build_dir=work / f"obj_nat_{mode_name}")
        if is_unknown_option(b):
            suite.record(area, f"native/{mode_name}", "SKIP", error_summary(b))
            continue
        if b["returncode"] != 0 or not exe.exists():
            suite.record(area, f"native/{mode_name}", "FAIL",
                         f"rc={b['returncode']} {error_summary(b, 300)}")
            continue
        r = run_fixture_executable(exe, [], cwd=work, env=env)
        if r["returncode"] != 0 or norm_bytes(r["stdout"]) != norm_bytes(ref_out):
            suite.record(area, f"native/{mode_name}", "FAIL",
                         f"rc={r['returncode']} stdout differs from C23 reference "
                         f"({len(r['stdout'])} vs {len(ref_out)} bytes): {text_tail(r['stderr'], 200)}")
        else:
            suite.record(area, f"native/{mode_name}", "PASS",
                         f"x86-64 native output matches C23 ({len(r['stdout'])}B), build={b['elapsed']:.2f}s")
    # explicit --legacy-c must equal the default C23 output
    legacy_exe = work / f"legacy_c{EXE_SUFFIX}"
    lb = build_fixture(x, src, legacy_exe, env, ["--legacy-c"], build_dir=work / "obj_legacy")
    if is_unknown_option(lb):
        suite.record(area, "legacy-c", "SKIP", error_summary(lb))
    elif lb["returncode"] != 0 or not legacy_exe.exists():
        suite.record(area, "legacy-c", "FAIL", error_summary(lb, 240))
    else:
        lr = run_fixture_executable(legacy_exe, [], cwd=work, env=env)
        ok = lr["returncode"] == 0 and norm_bytes(lr["stdout"]) == norm_bytes(ref_out)
        suite.record(area, "legacy-c", "PASS" if ok else "FAIL",
                     "stdout matches default C23 reference" if ok else
                     f"rc={lr['returncode']} stdout differs")
    # native backend on the general fixtures (float, choices, closures)
    for name in ("arithmetic_core", "interp_scalar"):
        gsrc = FIXTURES / f"{name}.x"
        gref = compile_and_run_c23(x, gsrc, [], work, env, f"native_ref_{name}")
        if not gref["ok"]:
            suite.record(area, f"native/general_{name}", "FAIL", "reference build failed")
            continue
        gexe = work / f"native_general_{name}{EXE_SUFFIX}"
        gb = build_fixture(x, gsrc, gexe, env, ["--native", "--release"],
                           build_dir=work / f"obj_nat_gen_{name}")
        if is_unknown_option(gb):
            suite.record(area, f"native/general_{name}", "SKIP", error_summary(gb))
            continue
        if gb["returncode"] != 0 or not gexe.exists():
            suite.record(area, f"native/general_{name}", "FAIL",
                         f"rc={gb['returncode']} {error_summary(gb, 300)}")
            continue
        gr = run_fixture_executable(gexe, [], cwd=work, env=env)
        same = gr["returncode"] == gref["rc"] and norm_bytes(gr["stdout"]) == norm_bytes(gref["stdout"])
        suite.record(area, f"native/general_{name}", "PASS" if same else "FAIL",
                     "matches C23" if same else f"rc={gr['returncode']} stdout differs")

    # ---- LLVM IR backend: probe the documented spellings
    llvm_tried: list[tuple[str, list[str]]] = [
        ("emit-llvm_opt", ["--emit-llvm", str(work / "out_llvm.ll")]),
        ("emit_llvm", ["--emit=llvm"]),
        ("backend_llvm", ["--backend", "llvm"]),
        ("llvm_flag", ["--llvm"]),
    ]
    saw_llvm = False
    for label, extra in llvm_tried:
        exe = work / f"llvm_{label}{EXE_SUFFIX}"
        b = build_fixture(x, src, exe, env, extra, build_dir=work / f"obj_{label}")
        if is_unknown_option(b):
            continue
        saw_llvm = True
        if b["returncode"] != 0:
            suite.record(area, f"llvm/{label}", "FAIL",
                         f"rc={b['returncode']} {error_summary(b, 300)}")
            continue
        # If an emitted .ll file exists verify its content and try to run it
        # through clang when available.
        llvm_text_ok = True
        ll_path = None
        if extra[0] == "--emit-llvm" and len(extra) == 2:
            cand = work / "out_llvm.ll"
            if cand.exists():
                ll_path = cand
                text = cand.read_text(encoding="utf-8", errors="replace")
                llvm_text_ok = "define " in text and "@" in text
        if exe.exists():
            r = run_fixture_executable(exe, [], cwd=work, env=env)
            same = r["returncode"] == 0 and norm_bytes(r["stdout"]) == norm_bytes(ref_out)
            suite.record(area, f"llvm/{label}", "PASS" if same and llvm_text_ok else "FAIL",
                         f"LLVM-executed output {'matches' if same else 'differs from'} C23"
                         + (f", .ll={ll_path.stat().st_size}B" if ll_path else ""))
        elif ll_path is not None:
            suite.record(area, f"llvm/{label}", "PASS" if llvm_text_ok else "FAIL",
                         f"emitted LLVM IR text ({ll_path.stat().st_size}B) "
                         + ("contains define/@ IR" if llvm_text_ok else "malformed"))
        else:
            suite.record(area, f"llvm/{label}", "FAIL", "no output produced")
        break
    if not saw_llvm:
        probe_proc = run_cmd([x, "build", src, "--emit-llvm", str(work / "x.ll")], cwd=ROOT, env=env)
        suite.record(area, "llvm", "SKIP",
                     error_summary(probe_proc) if probe_proc["returncode"] != 0 else "no LLVM CLI wired")


# ---------------------------------------------------------------------------
# area: aot_jit
# ---------------------------------------------------------------------------


def area_aot_jit(suite: Suite, x: pathlib.Path, env: dict[str, str]) -> None:
    area = "aot_jit"
    work = suite.tmp / "aotjit"
    work.mkdir(exist_ok=True)
    src = FIXTURES / "interp_scalar.x"
    ref = compile_and_run_c23(x, src, [], work, env, "aotjit_ref")
    if not ref["ok"]:
        suite.record(area, "reference", "FAIL", ref.get("detail", ""))
        return

    # JIT invocation spellings: XIR/pipeline is lowered once and executed
    # without producing a persistent on-disk executable.
    jit_candidates = [
        ("run_jit", [x, "run", src, "--jit"], src),
        ("jit_cmd", [x, "jit", src], src),
        ("interp_jit", [x, "interp", src, "--jit"], src),
    ]
    chosen = None
    detail = ""
    for label, argv, _ in jit_candidates:
        proc = run_cmd(argv, cwd=ROOT, env=env)
        if is_unknown_option(proc):
            detail = error_summary(proc)
            continue
        chosen = (label, argv, proc)
        break
    if chosen is None:
        suite.record(area, "jit", "SKIP", f"no JIT CLI found; probe: {detail}")
    else:
        label, argv, proc = chosen
        if proc["returncode"] != 0:
            suite.record(area, "jit", "FAIL",
                         f"x {' '.join(str(a) for a in argv[1:])}: rc={proc['returncode']} "
                         f"{text_tail(proc['stderr'] + proc['stdout'], 240)}")
        elif norm_bytes(proc["stdout"]) != norm_bytes(ref["stdout"]):
            suite.record(area, "jit", "FAIL", "JIT stdout differs from AOT/C23 reference")
        else:
            suite.record(area, "jit", "PASS",
                         f"{label}: stdout identical to AOT C23 reference ({len(proc['stdout'])}B)",
                         proc["elapsed"])

    # AOT-vs-JIT consistency across a second, heavier fixture.
    src2 = FIXTURES / "cli_hello.x"
    ref2 = compile_and_run_c23(x, src2, [], work, env, "aotjit_ref2")
    if chosen is not None and ref2["ok"]:
        label, _, _ = chosen
        if label == "run_jit":
            argv2 = [x, "run", src2, "--jit"]
        elif label == "jit_cmd":
            argv2 = [x, "jit", src2]
        else:
            argv2 = [x, "interp", src2, "--jit"]
        proc2 = run_cmd(argv2, cwd=ROOT, env=env)
        same = proc2["returncode"] == ref2["rc"] and norm_bytes(proc2["stdout"]) == norm_bytes(ref2["stdout"])
        suite.record(area, "jit/cli_hello", "PASS" if same else "FAIL",
                     "JIT == AOT stdout" if same else
                     f"rc={proc2['returncode']} stdout differs ({text_tail(proc2['stderr'], 160)})")
    # AOT must not depend on running from a particular directory: run the C23
    # executable from an empty cwd and compare once more.
    if ref["ok"]:
        empty = work / "empty_cwd"
        empty.mkdir(exist_ok=True)
        r = run_fixture_executable(ref["exe"], [], cwd=empty, env=env)
        ok = r["returncode"] == 0 and norm_bytes(r["stdout"]) == norm_bytes(ref["stdout"])
        suite.record(area, "aot/cwd_independent", "PASS" if ok else "FAIL",
                     "AOT executable runs from an empty cwd")


# ---------------------------------------------------------------------------
# area: gc (four pure-X collectors + default LXR hard check)
# ---------------------------------------------------------------------------


def area_gc(suite: Suite, x: pathlib.Path, env: dict[str, str], quick: bool) -> None:
    area = "gc"
    work = suite.tmp / "gc"
    work.mkdir(exist_ok=True)
    src = FIXTURES / "arithmetic_core.x"
    ref = compile_and_run_c23(x, src, [], work, env, "gc_ref")
    if not ref["ok"]:
        suite.record(area, "reference", "FAIL", ref.get("detail", ""))
        return
    ref_out = ref["stdout"]
    kinds = ["lxr", "zgc", "greentea", "datas"]

    # ---- --gc=<kind> on build, for each of the four collectors
    wired = []
    for kind in kinds:
        exe = work / f"gc_{kind}{EXE_SUFFIX}"
        b = build_fixture(x, src, exe, env, [f"--gc={kind}"], build_dir=work / f"obj_{kind}")
        if is_unknown_option(b):
            suite.record(area, f"gc/{kind}", "SKIP", error_summary(b))
            continue
        if b["returncode"] != 0 or not exe.exists():
            suite.record(area, f"gc/{kind}", "FAIL",
                         f"rc={b['returncode']} {error_summary(b, 240)}")
            continue
        r = run_fixture_executable(exe, [], cwd=work, env=env)
        ok = r["returncode"] == 0 and norm_bytes(r["stdout"]) == norm_bytes(ref_out)
        suite.record(area, f"gc/{kind}", "PASS" if ok else "FAIL",
                     f"stdout matches C23 reference ({len(r['stdout'])}B)" if ok else
                     f"rc={r['returncode']} stdout differs")
        if ok:
            wired.append(kind)
    # unknown GC name must be rejected, not silently accepted
    bad_exe = work / f"gc_bogus{EXE_SUFFIX}"
    bad = build_fixture(x, src, bad_exe, env, ["--gc=definitely-not-a-gc"], build_dir=work / "obj_bogus")
    if is_unknown_option(bad):
        suite.record(area, "gc/unknown_rejected", "SKIP", error_summary(bad))
    elif bad["returncode"] == 0:
        suite.record(area, "gc/unknown_rejected", "FAIL", "unknown GC name was accepted")
    else:
        suite.record(area, "gc/unknown_rejected", "PASS",
                     f"rejected rc={bad['returncode']}: {error_summary(bad)}")

    # ---- --gc lxr via `x run`
    if wired:
        kind = wired[0]
        run_gc = run_cmd([x, "run", src, "--gc", kind], cwd=ROOT, env=env)
        if is_unknown_option(run_gc):
            suite.record(area, "gc/run_flag", "SKIP", error_summary(run_gc))
        else:
            ok = run_gc["returncode"] == 0 and norm_bytes(run_gc["stdout"]) == norm_bytes(ref_out)
            suite.record(area, "gc/run_flag", "PASS" if ok else "FAIL",
                         f"run --gc {kind} matches reference" if ok else
                         f"rc={run_gc['returncode']} {error_summary(run_gc, 200)}")

    # ---- allocation/reclamation pressure fixtures under each wired GC
    pressure_fixtures = ["gc_alloc_pressure", "gc_survivors"]
    for fname in pressure_fixtures:
        fsrc = FIXTURES / f"{fname}.x"
        fref = compile_and_run_c23(x, fsrc, ["1"] if fname == "gc_alloc_pressure" else ["1"],
                                   work, env, f"gc_ref_{fname}", timeout=600)
        if not fref["ok"]:
            suite.record(area, f"pressure/{fname}", "FAIL", f"reference failed: {fref.get('detail', '')[:200]}")
            continue
        if not wired:
            suite.record(area, f"pressure/{fname}", "SKIP", "GC selection not wired into CLI")
            continue
        for kind in wired:
            exe = work / f"{fname}_{kind}{EXE_SUFFIX}"
            b = build_fixture(x, fsrc, exe, env, [f"--gc={kind}"], build_dir=work / f"obj_{fname}_{kind}")
            if b["returncode"] != 0 or not exe.exists():
                suite.record(area, f"pressure/{fname}/{kind}", "FAIL",
                             f"build rc={b['returncode']} {error_summary(b, 200)}")
                continue
            r = run_fixture_executable(exe, ["1"] if fname == "gc_alloc_pressure" else ["1"],
                                       cwd=work, env=env, timeout=600)
            ok = r["returncode"] == 0 and norm_bytes(r["stdout"]) == norm_bytes(fref["stdout"])
            suite.record(area, f"pressure/{fname}/{kind}", "PASS" if ok else "FAIL",
                         f"stdout matches ({len(r['stdout'])}B), {r['elapsed']:.2f}s" if ok else
                         f"rc={r['returncode']} differs: {text_tail(r['stderr'], 200)}")

    # ---- default GC hard check: stage1_xrt_gc default_kind() must be lxr
    probe = FIXTURES / "gc_default_probe.x"
    src_dir = ROOT / "compiler" / "stage1" / "src"
    if not (src_dir / "stage1_xrt_gc.x").exists():
        suite.record(area, "default/lxr", "SKIP",
                     "compiler/stage1/src/stage1_xrt_gc.x not present in this tree")
    else:
        probe_env = dict(env)
        probe_env["X_STDLIB"] = str(src_dir)
        probe_env.pop("X_STDLIB_UNUSED", None)
        pr = run_cmd([x, "run", probe], cwd=ROOT, env=probe_env, timeout=600)
        if pr["returncode"] != 0:
            suite.record(area, "default/lxr", "FAIL",
                         f"probe failed rc={pr['returncode']}: {error_summary(pr, 300)}")
        else:
            text = norm_bytes(pr["stdout"]).decode("utf-8", "replace")
            lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
            default_line = next((ln for ln in lines if ln.startswith("default_gc=")), "")
            if default_line != "default_gc=lxr":
                suite.record(area, "default/lxr", "FAIL",
                             f"stage1_xrt_gc default is not lxr: {default_line or text[:160]!r}")
            else:
                avail = next((ln for ln in lines if ln.startswith("available=")), "")
                has4 = all(k in avail for k in ("lxr", "zgc", "greentea", "datas"))
                suite.record(area, "default/lxr", "PASS" if has4 else "FAIL",
                             f"{default_line}; {avail}")
    if not wired:
        suite.record(area, "select", "SKIP",
                     "compilation with --gc=<kind> is not wired yet; only the stage1 selection probe runs")


# ---------------------------------------------------------------------------
# area: cli_parity (stage0 vs stage1 CLI smoke)
# ---------------------------------------------------------------------------


def area_cli_parity(suite: Suite, x: pathlib.Path, env: dict[str, str],
                    stage1_bin: pathlib.Path | None, quick: bool) -> None:
    area = "cli_parity"
    work = suite.tmp / "cli"
    work.mkdir(exist_ok=True)
    s1 = stage1_bin or find_stage1()
    if s1 is None:
        suite.record(area, "stage1_bin", "SKIP",
                     "no stage1 executable found (pass --stage1-bin or build one from compiler/stage1/src)")
        return

    def s1_cmd(args: list[str], s1env: dict[str, str] | None = None) -> dict[str, Any]:
        return run_cmd([s1] + args, cwd=ROOT, env=s1env or env)

    # --version --short
    v0 = run_cmd([x, "version", "--short"], cwd=ROOT, env=env)
    v1 = s1_cmd(["version", "--short"])
    if v1["returncode"] == 0 and norm_bytes(v1["stdout"]) == norm_bytes(v0["stdout"]):
        suite.record(area, "version_short", "PASS", f"both report {text_tail(v1['stdout'], 40)!r}")
    else:
        suite.record(area, "version_short", "FAIL",
                     f"stage0={text_tail(v0['stdout'], 60)!r} stage1={text_tail(v1['stdout'] + v1['stderr'], 120)!r}")

    # help / no-arg usage
    h0 = run_cmd([x, "help"], cwd=ROOT, env=env)
    h1 = s1_cmd(["help"])
    if h1["returncode"] != 0:
        suite.record(area, "help", "FAIL", f"rc={h1['returncode']} {error_summary(h1, 200)}")
    elif norm_bytes(h1["stdout"]) != norm_bytes(h0["stdout"]):
        suite.record(area, "help", "FAIL", "help text differs from stage0")
    else:
        suite.record(area, "help", "PASS", "help text byte-identical (LF-normalised)")
    n1 = s1_cmd([])
    ok = n1["returncode"] == 0 and norm_bytes(n1["stdout"]) == norm_bytes(h1["stdout"])
    suite.record(area, "no_args_usage", "PASS" if ok else "FAIL",
                 "no-argument usage matches help" if ok else f"rc={n1['returncode']}")

    # env keys same order as stage0
    e0 = run_cmd([x, "env"], cwd=ROOT, env=env)
    e1 = s1_cmd(["env"])
    def env_keys(data: bytes) -> list[str]:
        return [ln.split("=", 1)[0] for ln in norm_bytes(data).decode("utf-8", "replace").split("\n") if ln.strip()]
    k0, k1 = env_keys(e0["stdout"]), env_keys(e1["stdout"])
    if e1["returncode"] == 0 and k1 == k0 and k0:
        suite.record(area, "env_keys", "PASS", ",".join(k0))
    else:
        suite.record(area, "env_keys", "FAIL", f"stage0={k0} stage1={k1}")

    # check positive/negative parity
    pos = FIXTURES / "cli_hello.x"
    c0 = run_cmd([x, "check", pos], cwd=ROOT, env=env)
    c1 = s1_cmd(["check", pos])
    ok = c0["returncode"] == 0 and c1["returncode"] == 0 and norm_bytes(c0["stdout"]) == norm_bytes(c1["stdout"])
    suite.record(area, "check_positive", "PASS" if ok else "FAIL",
                 "both exit 0 silently" if ok else f"s0={c0['returncode']} s1={c1['returncode']} {text_tail(c1['stderr'], 160)}")
    # JSON check parity
    j0 = run_cmd([x, "check", "--json", pos], cwd=ROOT, env=env)
    j1 = s1_cmd(["check", "--json", pos])
    ok = j0["returncode"] == 0 and j1["returncode"] == 0 and norm_bytes(j0["stdout"]) == norm_bytes(j1["stdout"])
    suite.record(area, "check_json", "PASS" if ok else "FAIL",
                 "JSON byte-identical" if ok else f"s0={norm_bytes(j0['stdout'])[:80]!r} s1={norm_bytes(j1['stdout'])[:80]!r}")

    # emit-c parity for the fixture (stage1 `emit-c <src> -o <c>`, stage0
    # `build <src> --emit-c <c> -o <exe> --cc <noop>` so no C compiler runs).
    e_c = work / "stage1_emit.c"
    ec = s1_cmd(["emit-c", str(pos.resolve()), "-o", str(e_c.resolve())])
    ec_cmd = "emit-c"
    if ec["returncode"] != 0 and "emit-c" in norm_bytes(ec["stderr"] + ec["stdout"]).decode("utf-8", "replace"):
        # Newer stage1 CLIs may spell it as `build --emit-c`.
        ec = s1_cmd(["build", str(pos.resolve()), "--emit-c", str(e_c.resolve())])
        ec_cmd = "build --emit-c"
    s0_c = work / "stage0_emit.c"
    se = run_cmd([x, "build", pos, "--emit-c", s0_c, "-o", work / f"noop{EXE_SUFFIX}",
                  "--cc", "cmd /c exit 0" if os.name == "nt" else "true"], cwd=ROOT, env=env)
    if ec["returncode"] == 0 and e_c.exists() and se["returncode"] == 0 and s0_c.exists():
        same = e_c.read_bytes() == s0_c.read_bytes()
        suite.record(area, "emit_c_parity", "PASS" if same else "FAIL",
                     f"{ec_cmd}: byte-identical ({e_c.stat().st_size}B)" if same else "emit-c output differs")
    else:
        suite.record(area, "emit_c_parity", "FAIL",
                     f"stage1({ec_cmd}) rc={ec['returncode']} {error_summary(ec)}; stage0 rc={se['returncode']}")

    # xir parity on one fixture
    x0 = run_cmd([x, "xir", pos], cwd=ROOT, env=env)
    x1 = s1_cmd(["xir", pos])
    ok = x0["returncode"] == 0 and x1["returncode"] == 0 and norm_bytes(x0["stdout"]) == norm_bytes(x1["stdout"])
    suite.record(area, "xir_parity", "PASS" if ok else "FAIL",
                 "XIR byte-identical" if ok else f"s0={x0['returncode']} s1={x1['returncode']} {text_tail(x1['stderr'], 160)}")

    # stage1 CLI must expose the new commands once wired: probe help topics
    new_commands = ["diff-opt"]
    help_text = norm_bytes(h1["stdout"]).decode("utf-8", "replace")
    for cmd in new_commands:
        if cmd in help_text:
            suite.record(area, f"help_has/{cmd}", "PASS", f"stage1 help lists `{cmd}`")
        else:
            suite.record(area, f"help_has/{cmd}", "SKIP", f"stage1 help does not list `{cmd}` yet")


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------


AREAS = {
    "baseline": area_baseline,
    "interp": area_interp,
    "ftlc": area_ftlc,
    "native_llvm": area_native_llvm,
    "aot_jit": area_aot_jit,
    "gc": area_gc,
    "cli_parity": area_cli_parity,
}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--quick", action="store_true",
                        help="skip the heavier fixtures (stage1_seed_module)")
    parser.add_argument("--json", default=None, metavar="OUT",
                        help="write a machine-readable JSON report to OUT")
    parser.add_argument("--filter", action="append", default=[], metavar="AREA",
                        help="run only the listed areas (repeatable): "
                             + ", ".join(AREAS))
    parser.add_argument("--stage1-bin", default=None, metavar="PATH",
                        help="stage1 executable for the cli_parity area")
    parser.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT,
                        help=f"per-process timeout in seconds (default {DEFAULT_TIMEOUT})")
    parser.add_argument("--list-areas", action="store_true", help="list area names and exit")
    args = parser.parse_args(argv)
    if args.list_areas:
        print("\n".join(AREAS))
        return 0
    selected = [a.strip() for a in args.filter if a.strip()] or list(AREAS)
    for area in selected:
        if area not in AREAS:
            parser.error(f"unknown area: {area} (known: {', '.join(AREAS)})")

    x = find_compiler()
    env = dict(os.environ)
    env["X_STDLIB"] = str((ROOT / "stdlib").resolve())
    stage1_bin = pathlib.Path(args.stage1_bin) if args.stage1_bin else None
    if stage1_bin is not None and not stage1_bin.exists():
        raise SystemExit(f"--stage1-bin points at a missing file: {stage1_bin}")

    td = tempfile.TemporaryDirectory(prefix="x-selfhost-suite-")
    tmp = pathlib.Path(td.name)
    suite = Suite(tmp)
    started = time.perf_counter()
    print(f"root: {ROOT}", flush=True)
    print(f"compiler: {x}", flush=True)
    print(f"fixtures: {FIXTURES}", flush=True)
    print(f"areas: {', '.join(selected)}", flush=True)
    print("", flush=True)
    try:
        for area in selected:
            if area == "interp":
                area_interp(suite, x, env, args.quick)
            elif area == "gc":
                area_gc(suite, x, env, args.quick)
            elif area == "cli_parity":
                area_cli_parity(suite, x, env, stage1_bin, args.quick)
            elif area == "native_llvm":
                area_native_llvm(suite, x, env)
            elif area == "ftlc":
                area_ftlc(suite, x, env)
            elif area == "aot_jit":
                area_aot_jit(suite, x, env)
            elif area == "baseline":
                area_baseline(suite, x, env)
    finally:
        elapsed = time.perf_counter() - started
        by_area: dict[str, dict[str, int]] = {}
        for row in suite.rows:
            a = by_area.setdefault(row["area"], {"PASS": 0, "FAIL": 0, "SKIP": 0})
            a[row["status"]] = a.get(row["status"], 0) + 1
        print("\n=== selfhost acceptance summary ===", flush=True)
        for a in selected:
            c = by_area.get(a, {"PASS": 0, "FAIL": 0, "SKIP": 0})
            print(f"  {a:<12} PASS {c.get('PASS', 0)}  FAIL {c.get('FAIL', 0)}  SKIP {c.get('SKIP', 0)}", flush=True)
        print(f"  total        PASS {suite.counts.get('PASS', 0)}  FAIL {suite.counts.get('FAIL', 0)}  "
              f"SKIP {suite.counts.get('SKIP', 0)}  ({elapsed:.1f}s)", flush=True)
        result = "FAIL" if suite.counts.get("FAIL", 0) else "PASS"
        print(f"RESULT: {result}", flush=True)
        report = {
            "tool": "compiler/stage1/tests/run_selfhost_suite.py",
            "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "root": str(ROOT),
            "compiler": str(x),
            "areas": selected,
            "counts": suite.counts,
            "by_area": by_area,
            "elapsed_seconds": round(elapsed, 3),
            "status": result,
            "rows": suite.rows,
        }
        if args.json:
            pathlib.Path(args.json).write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
            print(f"JSON written to {args.json}", flush=True)
        td.cleanup()
    return 1 if suite.counts.get("FAIL", 0) else 0


if __name__ == "__main__":
    sys.exit(main())
