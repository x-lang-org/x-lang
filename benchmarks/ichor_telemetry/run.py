#!/usr/bin/env python3
"""Ichor Telemetry benchmark suite for X (portable pure X vs C reference).

Self-contained, reproducible harness for the 18 official Ichor Telemetry
workloads (9 Track A scalar/codegen kernels + 9 Track B stdlib workloads).
See README.md for upstream sources, algorithm parity notes and methodology.

Usage:
    python -I benchmarks/ichor_telemetry/run.py \
        --compiler /path/to/stage1.exe --languages X,C --runs 7

Only the Python standard library is used; every build and run happens in an
isolated temporary directory (X_CACHE, ZIG_GLOBAL_CACHE_DIR and the JSON
payload are private to one invocation).
"""

from __future__ import annotations

import argparse
import ctypes
import hashlib
import json
import os
import pathlib
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

HERE = pathlib.Path(__file__).resolve().parent
REPO_ROOT = HERE.parents[1]
X_DIR = HERE / "X"
C_DIR = HERE / "C"

# ---------------------------------------------------------------------------
# Official Ichor Telemetry item table.
# name: output name; src: shared basename (.x in X/, .c in C/); track:
#   "A" = bench/codegen (Track A pure scalar/codegen; results_strict.json
#                         track_a_codegen + results_3way.json track1_codegen)
#   "B" = bench/std_ichor (Track B standard library; results_strict.json
#                         track_b_stdlib + results_3way.json track2_stdlib)
# expected: exact stdout line (without trailing LF) documented upstream.
# upstream: verbatim upstream benchmark source path in yetone/ichor.
# ---------------------------------------------------------------------------
ITEMS = [
    # ---- Track A: pure language codegen (9 codegen kernels) ----
    {"name": "collatz", "src": "collatz", "track": "A",
     "upstream": "bench/codegen/collatz.ichor", "expected": "131434424",
     "desc": "total Collatz steps for 1..1,000,000"},
    {"name": "mandelbrot", "src": "mandelbrot", "track": "A",
     "upstream": "bench/codegen/mandelbrot.ichor", "expected": "329048732",
     "desc": "2000x2000 Mandelbrot, max_iter=200, f64"},
    {"name": "nbody", "src": "nbody", "track": "A",
     "upstream": "bench/codegen/nbody.ichor", "expected": "-33815829",
     "desc": "5-body symplectic Euler, 5,000,000 steps, f64"},
    {"name": "spectral_norm", "src": "spectral_norm", "track": "A",
     "upstream": "bench/codegen/spectral_norm.ichor", "expected": "1274224152",
     "desc": "spectral-norm N=2000, 10 iterations, f64"},
    {"name": "quicksort_2m", "src": "quicksort_2m", "track": "A",
     "upstream": "bench/codegen/quicksort.ichor", "expected": "529663518",
     "desc": "Hoare quicksort over 2,000,000 LCG i64 values"},
    {"name": "sum_proved", "src": "sum_proved", "track": "A",
     "upstream": "bench/codegen/sum_proved.ichor", "expected": "12750000000",
     "desc": "100,000,000 i64 fill + sum"},
    {"name": "tail_lcg", "src": "tail_lcg", "track": "A",
     "upstream": "bench/codegen/tailcall.ichor", "expected": "1042931114",
     "desc": "50,000,000 LCG transitions (3-way key tail_lcg / strict tailcall)"},
    {"name": "vec_sum", "src": "vec_sum", "track": "A",
     "upstream": "bench/codegen/vec_sum.ichor", "expected": "248998078500",
     "desc": "500 passes x 1,000,000 i64 vector sum"},
    {"name": "sieve_50m", "src": "sieve_50m", "track": "A",
     "upstream": "bench/codegen/sieve_50m.ichor", "expected": "72619546875435",
     "desc": "Sieve of Eratosthenes up to 50,000,000 (count ^ sum)"},
    # ---- Track B: standard library workloads (9 std_ichor kernels) ----
    {"name": "base64", "src": "base64", "track": "B",
     "upstream": "bench/std_ichor/base64.ichor", "expected": "33595392",
     "desc": "32 MiB Base64 encode + decode + sampled sum"},
    {"name": "churn", "src": "churn", "track": "B",
     "upstream": "bench/std_ichor/churn.ichor", "expected": "248999187750",
     "desc": "500 x 1,000,000 value vector churn (4 GB total)"},
    {"name": "crc32c", "src": "crc32c", "track": "B",
     "upstream": "bench/std_ichor/crc32c.ichor", "expected": "2380675165",
     "desc": "CRC-32C over 100 MB buffer"},
    {"name": "heap", "src": "heap", "track": "B",
     "upstream": "bench/std_ichor/heap.ichor", "expected": "1701327552",
     "desc": "1,000,000 heap pushes + 1,000,000 descending pops"},
    {"name": "json", "src": "json", "track": "B",
     "upstream": "bench/std_ichor/json.ichor", "expected": "100000",
     "desc": "RFC 8259 parse of 100,000-record payload; top-level length"},
    {"name": "json_strict", "src": "json_strict", "track": "B",
     "upstream": "bench/std_ichor/json_strict.ichor", "expected": "499950000",
     "desc": "RFC 8259 parse + sum of 'score' field over 100,000 records"},
    {"name": "mapint", "src": "mapint", "track": "B",
     "upstream": "bench/std_ichor/mapint.ichor", "expected": "1500006000000",
     "desc": "1M inserts + 1M lookups + 500k deletes hash map"},
    {"name": "sha256", "src": "sha256", "track": "B",
     "upstream": "bench/std_ichor/sha256.ichor",
     "expected": "c46af5afefd58e2679edfeb6c3823706b8796e6494d8c9c76d3d8dfdde43fc11",
     "desc": "SHA-256 over 64 MiB buffer (lowercase hex digest)"},
    {"name": "sort", "src": "sort", "track": "B",
     "upstream": "bench/std_ichor/sort.ichor", "expected": "529663518",
     "desc": "LSD radix sort over 2,000,000 LCG i64 values"},
]


def write_payload(path: pathlib.Path) -> None:
    """Write the exact 100,000-record RFC 8259 payload from upstream
    bench/run_strict_bench.ichor ensure_json_payload()."""
    parts = ["["]
    for i in range(100000):
        if i > 0:
            parts.append(",")
        parts.append(
            '{"id":%d,"name":"user_%d","score":%d,"active":%s,"tags":["a","b"]}'
            % (i, i, (i * 37) % 10000, "true" if (i & 1) == 0 else "false")
        )
    parts.append("]")
    data = "".join(parts)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(data)


# ---------------------------------------------------------------------------
# Timing and peak RSS measurement of one child process.
# ---------------------------------------------------------------------------

class _PMC(ctypes.Structure if os.name == "nt" else object):
    pass


if os.name == "nt":
    from ctypes import wintypes

    class PROCESS_MEMORY_COUNTERS(ctypes.Structure):
        _fields_ = [
            ("cb", wintypes.DWORD),
            ("PageFaultCount", wintypes.DWORD),
            ("PeakWorkingSetSize", ctypes.c_size_t),
            ("WorkingSetSize", ctypes.c_size_t),
            ("QuotaPeakPagedPoolUsage", ctypes.c_size_t),
            ("QuotaPagedPoolUsage", ctypes.c_size_t),
            ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t),
            ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
            ("PagefileUsage", ctypes.c_size_t),
            ("PeakPagefileUsage", ctypes.c_size_t),
        ]

    _psapi = ctypes.WinDLL("psapi", use_last_error=True)
    _psapi.GetProcessMemoryInfo.argtypes = [
        wintypes.HANDLE, ctypes.POINTER(PROCESS_MEMORY_COUNTERS), wintypes.DWORD
    ]
    _psapi.GetProcessMemoryInfo.restype = wintypes.BOOL


def _peak_rss_windows(handle: int) -> int:
    pmc = PROCESS_MEMORY_COUNTERS()
    pmc.cb = ctypes.sizeof(PROCESS_MEMORY_COUNTERS)
    if _psapi.GetProcessMemoryInfo(handle, ctypes.byref(pmc), pmc.cb):
        return int(pmc.PeakWorkingSetSize)
    return 0


def run_timed(cmd: list[str], env: dict[str, str], timeout: float):
    """Run one child process, returning (rc, stdout bytes, stderr bytes,
    elapsed_ns, peak_rss_bytes).  Peak RSS is the child's own peak working
    set (GetProcessMemoryInfo on Windows; wait4 ru_maxrss on POSIX)."""
    if os.name == "nt":
        t0 = time.perf_counter_ns()
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)
        try:
            out, err = p.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            p.kill()
            out, err = p.communicate()
            return -9, out, err, time.perf_counter_ns() - t0, 0
        t1 = time.perf_counter_ns()
        rss = 0
        try:
            rss = _peak_rss_windows(int(p._handle))
        except Exception:
            rss = 0
        rc = p.returncode
        return rc, out, err, t1 - t0, rss

    # POSIX: posix_spawn + wait4 for per-child ru_maxrss.
    import resource

    with tempfile.TemporaryFile() as fout, tempfile.TemporaryFile() as ferr:
        fa = [
            (os.POSIX_SPAWN_DUP2, fout.fileno(), 1),
            (os.POSIX_SPAWN_DUP2, ferr.fileno(), 2),
        ]
        t0 = time.perf_counter_ns()
        pid = os.posix_spawn(cmd[0], cmd, env, file_actions=fa)
        _, status, ru = os.wait4(pid, 0)
        t1 = time.perf_counter_ns()
        fout.seek(0)
        ferr.seek(0)
        out = fout.read()
        err = ferr.read()
    if os.WIFEXITED(status):
        rc = os.WEXITSTATUS(status)
    else:
        rc = -os.WTERMSIG(status) if os.WIFSIGNALED(status) else -1
    rss = int(ru.ru_maxrss) * (1 if sys.platform == "darwin" else 1024)
    return rc, out, err, t1 - t0, rss


# ---------------------------------------------------------------------------
# Build helpers
# ---------------------------------------------------------------------------

def _log(msg: str) -> None:
    print(msg, file=sys.stderr, flush=True)


def build_binaries(args, work: pathlib.Path, payload: pathlib.Path, items):
    langs = [x.strip().upper() for x in args.languages.split(",") if x.strip()]
    for lang in langs:
        if lang not in ("X", "C"):
            raise SystemExit(f"unknown language `{lang}` (expected X and/or C)")
    bin_dir = work / "bin"
    bin_dir.mkdir(parents=True, exist_ok=True)
    suffix = ".exe" if os.name == "nt" else ""
    base_env = os.environ.copy()
    zig_cache = work / "zig-cache"
    zig_global = zig_cache / "global"
    zig_local = zig_cache / "local"
    zig_global.mkdir(parents=True, exist_ok=True)
    zig_local.mkdir(parents=True, exist_ok=True)
    base_env["ZIG_GLOBAL_CACHE_DIR"] = str(zig_global)
    base_env["ZIG_LOCAL_CACHE_DIR"] = str(zig_local)
    base_env["ICHOR_TELEMETRY_PAYLOAD"] = str(payload)

    x_env = dict(base_env)
    x_env["X_STDLIB"] = str(REPO_ROOT / "stdlib")
    x_env["X_CC"] = "disabled_no_c_allowed"
    x_env["X_CACHE"] = str(work / "xcache")

    compiler = pathlib.Path(args.compiler)
    if not compiler.is_absolute():
        compiler = (pathlib.Path.cwd() / compiler).resolve()
    if not compiler.exists():
        raise SystemExit(f"compiler not found: {compiler}")

    builds = {}
    for lang in langs:
        for item in items:
            name = item["name"]
            out = bin_dir / f"{lang}_{name}{suffix}"
            if lang == "X":
                src = X_DIR / (item["src"] + ".x")
                cmd = [str(compiler), "build", "--release", str(src), "-o", str(out)]
                env = x_env
            else:
                src = C_DIR / (item["src"] + ".c")
                cmd = ["zig", "cc", "-O3", "-std=c11", "-ffp-contract=off",
                       str(src), "-o", str(out), "-lm"]
                env = base_env
            _log(f"build {lang} {name} ...")
            t0 = time.perf_counter()
            try:
                proc = subprocess.run(cmd, cwd=str(REPO_ROOT), env=env,
                                      stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                      timeout=args.build_timeout)
                ok = proc.returncode == 0 and out.exists()
                msg = ""
                if not ok:
                    msg = (proc.stderr or proc.stdout).decode("utf-8", "replace")[-800:]
            except subprocess.TimeoutExpired:
                ok = False
                msg = f"build timed out after {args.build_timeout}s"
            builds[(lang, name)] = {
                "ok": ok, "path": str(out), "seconds": time.perf_counter() - t0,
                "error": msg,
            }
            _log(f"  {'ok' if ok else 'FAIL'} {time.perf_counter() - t0:.2f}s"
                 + ("" if ok else " :: " + msg.strip().splitlines()[-1][:200] if msg.strip() else ""))
    return langs, builds, base_env


# ---------------------------------------------------------------------------
# Main benchmark driver
# ---------------------------------------------------------------------------

def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--compiler", required=True, help="path to X stage1 compiler executable")
    ap.add_argument("--languages", default="X,C", help="comma separated subset of X,C (default X,C)")
    ap.add_argument("--runs", type=int, default=None,
                    help="timed rounds per item (default 7; with --quick default 1)")
    ap.add_argument("--json", nargs="?", const="-", default=None, metavar="PATH",
                    help="write JSON report to PATH (or print JSON to stdout when omitted / '-')")
    ap.add_argument("--quick", action="store_true",
                    help="smoke mode: 0 warmup, 1 timed run per language")
    ap.add_argument("--only", default="", help="optional comma separated item names (debug)")
    ap.add_argument("--build-timeout", type=float, default=900.0)
    ap.add_argument("--run-timeout", type=float, default=900.0)
    ap.add_argument("--keep-work", action="store_true", help="keep temporary work directory")
    args = ap.parse_args()

    if args.quick:
        runs = 1
    elif args.runs is None:
        runs = 7
    else:
        runs = args.runs
    if runs < 1:
        raise SystemExit("--runs must be >= 1")
    warmups = 0 if args.quick else 1
    only = {x.strip() for x in args.only.split(",") if x.strip()}
    items = [it for it in ITEMS if (not only or it["name"] in only)]

    work = pathlib.Path(tempfile.mkdtemp(prefix="x-ichor-telemetry-"))
    try:
        payload = work / "payload.json"
        _log(f"work dir: {work}")
        write_payload(payload)
        langs, builds, base_env = build_binaries(args, work, payload, items)

        results = []
        any_fail = False
        for item in items:
            name = item["name"]
            expected_bytes = (item["expected"] + "\n").encode("utf-8")
            rec = {
                "name": name,
                "track": item["track"],
                "desc": item["desc"],
                "upstream": item["upstream"],
                "expected": item["expected"],
                "expected_sha256": hashlib.sha256(expected_bytes).hexdigest(),
                "languages": {},
                "build": {},
                "status": "ok",
                "parity": None,
            }
            for lang in langs:
                b = builds.get((lang, name))
                rec["build"][lang] = {"ok": bool(b and b["ok"]), "seconds": b["seconds"] if b else None}
                if not b or not b["ok"]:
                    rec["languages"][lang] = {"ok": False, "error": "build failed",
                                             "detail": (b or {}).get("error", "")[:400]}
                    rec["status"] = "build-fail"
                    any_fail = True
            if rec["status"] != "ok":
                results.append(rec)
                continue

            exe_by = {lang: builds[(lang, name)]["path"] for lang in langs}
            # Warmup runs (untimed; each still checked against expected output)
            for lang in langs:
                for _ in range(warmups):
                    rc, out, err, dt, rss = run_timed([exe_by[lang]], base_env, args.run_timeout)
                    if rc != 0 or out != expected_bytes:
                        rec["status"] = "warmup-fail"
                        rec["languages"][lang] = {
                            "ok": False, "error": f"warmup rc={rc}",
                            "stdout": out.decode("utf-8", "replace")[:200],
                            "stderr": err.decode("utf-8", "replace")[:400],
                        }
                        any_fail = True
                        break
                if rec["status"] != "ok":
                    break
            if rec["status"] == "ok":
                # ABBA-interleaved timed rounds: even rounds X->C, odd rounds C->X
                run_data = {lang: [] for lang in langs}
                run_ok = {lang: True for lang in langs}
                last = {lang: (b"", b"") for lang in langs}
                for r in range(runs):
                    order = list(langs) if (r % 2 == 0) else list(reversed(langs))
                    for lang in order:
                        rc, out, err, dt, rss = run_timed([exe_by[lang]], base_env, args.run_timeout)
                        last[lang] = (out, err)
                        if rc != 0 or out != expected_bytes:
                            run_ok[lang] = False
                        run_data[lang].append({"ms": dt / 1e6, "rss": rss, "rc": rc})
                for lang in langs:
                    ms = [d["ms"] for d in run_data[lang]]
                    rss_vals = [d["rss"] for d in run_data[lang] if d["rss"] > 0]
                    last_out, last_err = last[lang]
                    rec["languages"][lang] = {
                        "ok": run_ok[lang],
                        "stdout": last_out.decode("utf-8", "replace"),
                        "stdout_sha256": hashlib.sha256(last_out).hexdigest(),
                        "stderr": last_err.decode("utf-8", "replace")[:400],
                        "median_ms": statistics.median(ms),
                        "min_ms": min(ms),
                        "max_ms": max(ms),
                        "samples_ms": ms,
                        "rss_bytes": max(rss_vals) if rss_vals else 0,
                        "rss_mib": (max(rss_vals) / (1024.0 * 1024.0)) if rss_vals else 0.0,
                        "stdout_matches_expected": run_ok[lang],
                    }
                    if not run_ok[lang]:
                        rec["status"] = "run-fail"
                        any_fail = True

            # Cross-language byte-identical parity
            if rec["status"] == "ok" and len(langs) == 2:
                x_out = rec["languages"]["X"].get("stdout")
                c_out = rec["languages"]["C"].get("stdout")
                rec["parity"] = (x_out == c_out and x_out == item["expected"] + "\n")
                if not rec["parity"]:
                    rec["status"] = "parity-fail"
                    any_fail = True
            elif rec["status"] == "ok" and len(langs) == 1:
                l = langs[0]
                rec["parity"] = rec["languages"][l].get("stdout") == item["expected"] + "\n"
            if rec["status"] == "ok":
                if len(langs) == 2:
                    x = rec["languages"]["X"]
                    c = rec["languages"]["C"]
                    rec["ratio_x_over_c"] = x["median_ms"] / c["median_ms"] if c["median_ms"] > 0 else 0.0
                    rec["slow_vs_2x"] = rec["ratio_x_over_c"] > 2.0
                rec["checksum"] = item["expected"]
            results.append(rec)

        report = {
            "meta": {
                "suite": "x-lang ichor_telemetry",
                "upstream": "https://github.com/yetone/ichor bench/ (telemetry page https://ichorlang.org/#telemetry)",
                "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                "platform": platform.platform(),
                "machine": platform.machine(),
                "python": platform.python_version(),
                "compiler": str(args.compiler),
                "languages": langs,
                "runs": runs,
                "warmups": warmups,
                "quick": bool(args.quick),
                "methodology": (
                    "1 warmup (unless --quick) + ABBA-interleaved timed rounds; "
                    "monotonic clock; child peak RSS (GetProcessMemoryInfo on Windows, "
                    "wait4 ru_maxrss on POSIX); exact stdout byte comparison against "
                    "the upstream checksum; X built with --release + X_CC=disabled_no_c_allowed "
                    "(zero C), C built with zig cc -O3 -ffp-contract=off -lm."
                ),
            },
            "items": results,
            "all_ok": (not any_fail) and len(results) == len(items),
        }

        # Human table
        def fmt_row(rec):
            if rec["status"] != "ok":
                return f"{rec['name']:<14} {rec['status']}"
            x = rec["languages"].get("X")
            c = rec["languages"].get("C")
            xs = f"{x['median_ms']:9.2f}" if x and x.get("ok") else "        -"
            cs = f"{c['median_ms']:9.2f}" if c and c.get("ok") else "        -"
            rs = f"{rec.get('ratio_x_over_c', 0.0):6.2f}x" if (x and c) else "     -"
            xr = f"{x['rss_mib']:7.1f}" if x and x.get("ok") else "      -"
            cr = f"{c['rss_mib']:7.1f}" if c and c.get("ok") else "      -"
            return f"{rec['name']:<14} {xs} {cs} {rs} {xr} {cr}  {rec['checksum']:<64} {'OK' if rec.get('parity') else 'FAIL'}"

        header = f"{'Item':<14} {'X ms':>9} {'C ms':>9} {'X/C':>7} {'X RSS':>7} {'C RSS':>7}  {'Checksum/stdout':<64} Parity"
        lines = [header, "-" * len(header)]
        for rec in results:
            lines.append(fmt_row(rec))
        lines.append("-" * len(header))
        fails = [r["name"] for r in results if r["status"] != "ok"]
        slow = [r["name"] for r in results if r.get("slow_vs_2x")]
        lines.append(f"items={len(results)} failures={len(fails)} ({', '.join(fails) if fails else 'none'}) "
                     f"slow_vs_2x={len(slow)} ({', '.join(slow) if slow else 'none'})")
        table_text = "\n".join(lines) + "\n"

        json_text = json.dumps(report, indent=2) + "\n"
        if args.json is not None:
            if args.json == "-":
                sys.stdout.write(json_text)
            else:
                pathlib.Path(args.json).write_text(json_text, encoding="utf-8", newline="\n")
                sys.stdout.write(table_text)
        else:
            sys.stdout.write(table_text)
        return 0 if report["all_ok"] else 1
    finally:
        if not args.keep_work:
            shutil.rmtree(work, ignore_errors=True)
        else:
            _log(f"kept work dir: {work}")


if __name__ == "__main__":
    sys.exit(main())
