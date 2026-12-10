#!/usr/bin/env python3
"""NAS Parallel Benchmarks (NPB 3.3, serial, class S) acceptance tests.

Each program in src/<kernel>.x is a port of the corresponding NPB3.3-SER
kernel.  The runner compiles and runs it, requires the program's own
"Verification = SUCCESSFUL" result, and checks the printed solution values
against the official class-S reference values captured from a reference
build (gfortran -O2) of NPB 3.3.1.

Usage:
    python xllvm/tests/npb/run.py [--only ep,is,cg]
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
XLLVM = ROOT.parents[1] / "bazel-bin" / ("xllvm.exe" if sys.platform == "win32" else "xllvm")

# Reference FT class-S checksums (verify.f).
FT_CHECKSUMS = [
    (554.6087004964, 484.5363331978),
    (554.6385409189, 486.5304269511),
    (554.6148406171, 488.3910722336),
    (554.5423607415, 490.1273169046),
    (554.4255039624, 491.7475857993),
    (554.2683411902, 493.2597244941),
]
# Reference BT class-S RMS norms (verify.f); epsilon = 1e-8 relative.
BT_RESIDUAL = (
    1.7034283709541311e-01, 1.2975252070034097e-02, 3.2527926989486055e-02,
    2.6436421275166801e-02, 1.9211784131744430e-01,
)
BT_ERROR = (
    4.9976913345811579e-04, 4.5195666782961927e-05, 7.3973765172921357e-05,
    7.3821238632439731e-05, 8.9269630987491446e-04,
)
MG_L2 = 0.5307707005734e-4
# Reference SP class-S RMS norms (verify.f); epsilon = 0.1e-7 relative.
SP_RESIDUAL = (
    2.7470315451339479e-02, 1.0360746705285417e-02, 1.6235745065095532e-02,
    1.5840557224455615e-02, 3.4849040609362460e-02,
)
SP_ERROR = (
    2.7289258557377227e-05, 1.0364446640837285e-05, 1.6154798287166471e-05,
    1.5750704994480102e-05, 3.4177666183390531e-05,
)
# Reference LU class-S RMS norms and surface integral (verify.f); epsilon = 1e-8.
LU_RESIDUAL = (
    1.6196343210976702e-02, 2.1976745164821318e-03, 1.5179927653399185e-03,
    1.5029584435994323e-03, 3.4264073155896461e-02,
)
LU_ERROR = (
    6.4223319957960924e-04, 8.4144342047347926e-05, 5.8588269616485186e-05,
    5.8474222595157350e-05, 1.3103347914111294e-03,
)
LU_SURFACE = 7.8418928865937083e+00
CG_ZETA = 8.5971775078648
EP_SUMS = (-3247.834652034740, -6958.407078382301)
EP_COUNTS = "6140517 5865300 1100361 68546 1648 17 0 0 0 0"


def rel_err(got: float, want: float) -> float:
    return abs(got - want) / abs(want)


def check_ep(out: str, fails: list) -> None:
    m = re.search(r"Sums = (\S+) (\S+)", out)
    if not m:
        fails.append("EP: no Sums line")
    else:
        for got, want, name in zip(map(float, m.groups()), EP_SUMS, ("sx", "sy")):
            if rel_err(got, want) > 1e-10:
                fails.append(f"EP: {name} {got!r} != {want!r}")
    if EP_COUNTS not in out:
        fails.append("EP: counts differ from reference")


def check_is(out: str, fails: list) -> None:
    if "Number of keys out of sort: 0" not in out:
        fails.append("IS: keys out of sort")


def check_cg(out: str, fails: list) -> None:
    m = re.search(r"Zeta is (\S+)", out)
    if not m:
        fails.append("CG: no Zeta line")
    elif rel_err(float(m.group(1)), CG_ZETA) > 1e-10:
        fails.append(f"CG: zeta {m.group(1)} != {CG_ZETA!r}")


def check_ft(out: str, fails: list) -> None:
    got = re.findall(r"Checksum = (\S+) (\S+)", out)
    if len(got) != len(FT_CHECKSUMS):
        fails.append(f"FT: expected {len(FT_CHECKSUMS)} checksums, got {len(got)}")
        return
    for i, (line, (wr, wi)) in enumerate(zip(got, FT_CHECKSUMS), 1):
        gr, gi = map(float, line)
        if rel_err(gr, wr) > 1e-11 or rel_err(gi, wi) > 1e-11:
            fails.append(f"FT: checksum {i} ({gr}, {gi}) != ({wr}, {wi})")


def check_mg(out: str, fails: list) -> None:
    if "VERIFICATION SUCCESSFUL" not in out:
        fails.append("MG: program reports verification failure")
    m = re.search(r"L2 Norm is\s+(\S+)", out)
    if not m:
        fails.append("MG: no L2 norm line")
    elif rel_err(float(m.group(1)), MG_L2) > 1e-8:
        fails.append(f"MG: L2 norm {m.group(1)} != {MG_L2!r}")


def check_bt(out: str, fails: list) -> None:
    res = re.findall(r"RMS residual \d+\s+(\S+)", out)
    err = re.findall(r"RMS error \d+\s+(\S+)", out)
    if len(res) != 5 or len(err) != 5:
        fails.append(f"BT: expected 5 residual and 5 error norms, got {len(res)}/{len(err)}")
        return
    for i, (got, want) in enumerate(zip(map(float, res), BT_RESIDUAL), 1):
        if rel_err(got, want) > 1e-8:
            fails.append(f"BT: RMS residual {i} {got!r} != {want!r}")
    for i, (got, want) in enumerate(zip(map(float, err), BT_ERROR), 1):
        if rel_err(got, want) > 1e-8:
            fails.append(f"BT: RMS error {i} {got!r} != {want!r}")


def check_sp(out: str, fails: list) -> None:
    res = re.findall(r"RMS residual \d+\s+(\S+)", out)
    err = re.findall(r"RMS error \d+\s+(\S+)", out)
    if len(res) != 5 or len(err) != 5:
        fails.append(f"SP: expected 5 residual and 5 error norms, got {len(res)}/{len(err)}")
        return
    for i, (got, want) in enumerate(zip(map(float, res), SP_RESIDUAL), 1):
        if rel_err(got, want) > 1e-8:
            fails.append(f"SP: RMS residual {i} {got!r} != {want!r}")
    for i, (got, want) in enumerate(zip(map(float, err), SP_ERROR), 1):
        if rel_err(got, want) > 1e-8:
            fails.append(f"SP: RMS error {i} {got!r} != {want!r}")


def check_lu(out: str, fails: list) -> None:
    res = re.findall(r"RMS residual \d+\s+(\S+)", out)
    err = re.findall(r"RMS error \d+\s+(\S+)", out)
    if len(res) != 5 or len(err) != 5:
        fails.append(f"LU: expected 5 residual and 5 error norms, got {len(res)}/{len(err)}")
        return
    for i, (got, want) in enumerate(zip(map(float, res), LU_RESIDUAL), 1):
        if rel_err(got, want) > 1e-8:
            fails.append(f"LU: RMS residual {i} {got!r} != {want!r}")
    for i, (got, want) in enumerate(zip(map(float, err), LU_ERROR), 1):
        if rel_err(got, want) > 1e-8:
            fails.append(f"LU: RMS error {i} {got!r} != {want!r}")
    m = re.search(r"surface integral\s+([-+0-9.eE]+)", out)
    if not m:
        fails.append("LU: no surface integral line")
    elif rel_err(float(m.group(1)), LU_SURFACE) > 1e-8:
        fails.append(f"LU: surface integral {m.group(1)} != {LU_SURFACE!r}")


CHECKS = {
    "ep": check_ep,
    "is": check_is,
    "cg": check_cg,
    "ft": check_ft,
    "mg": check_mg,
    "bt": check_bt,
    "sp": check_sp,
    "lu": check_lu,
}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="", help="only these kernels (comma separated)")
    args = ap.parse_args()
    only = {x.strip() for x in args.only.split(",") if x.strip()} if args.only else None

    passed = failed = 0
    with tempfile.TemporaryDirectory(prefix="npb-") as tmp:
        tmpdir = Path(tmp)
        for name in sorted(CHECKS):
            if only is not None and name not in only:
                continue
            src = ROOT / "src" / f"{name}.x"
            exe = tmpdir / f"{name}.exe"
            comp = subprocess.run(
                [str(XLLVM), "compile", str(src), "-o", str(exe)],
                capture_output=True, text=True,
            )
            if comp.returncode != 0:
                print(f"FAIL {name}: compile error")
                print(comp.stdout[-2000:])
                print(comp.stderr[-2000:])
                failed += 1
                continue
            run = subprocess.run([str(exe)], capture_output=True, text=True, timeout=600)
            out = run.stdout + run.stderr
            fails: list = []
            if run.returncode != 0:
                fails.append(f"exit code {run.returncode}")
            if "Verification = SUCCESSFUL" not in out:
                fails.append("missing 'Verification = SUCCESSFUL'")
            CHECKS[name](out, fails)
            if fails:
                print(f"FAIL {name}: " + "; ".join(fails))
                failed += 1
            else:
                print(f"PASS {name}")
                passed += 1

    print(f"\n{passed} passed, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
