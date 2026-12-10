#!/usr/bin/env python3
"""Run tests/benchmarks_voxel/*.toml through the xllvm compiler."""
import pathlib, shutil, subprocess, sys, tomllib

ROOT = pathlib.Path(__file__).resolve().parents[2]
TOML_DIR = ROOT / "tests" / "benchmarks_voxel"
WORK = pathlib.Path(__file__).resolve().parent / "vxtoml"
XLLVM = pathlib.Path(__file__).resolve().parents[1] / "bazel-bin" / ("xllvm.exe" if sys.platform == "win32" else "xllvm")
EXE = ".exe" if sys.platform == "win32" else ""

if WORK.exists():
    shutil.rmtree(WORK)
WORK.mkdir(parents=True)
shutil.copytree(TOML_DIR / "x" / "xlib", WORK / "xlib")

fails = 0
for toml_path in sorted(TOML_DIR.glob("*.toml")):
    data = tomllib.loads(toml_path.read_text(encoding="utf-8"))
    name = data.get("name", toml_path.stem)
    expect = data.get("expect", {})
    src = WORK / f"{toml_path.stem}.x"
    src.write_text(data["source"], encoding="utf-8")
    exe = WORK / f"{toml_path.stem}{EXE}"
    r = subprocess.run([str(XLLVM), "compile", str(src), "-o", str(exe)],
                       capture_output=True, text=True)
    if r.returncode != 0 and expect.get("compile", True):
        print(f"FAIL {name}: compile\n{r.stderr[-600:]}")
        fails += 1
        continue
    if not expect.get("compile", True):
        print(f"ok   {name}: compile-fail as expected")
        continue
    want_rc = expect.get("exit_code", 0)
    want_out = expect.get("runtime", {}).get("output")
    rr = subprocess.run([str(exe)], capture_output=True, text=True, timeout=600)
    ok = True
    if rr.returncode != want_rc:
        print(f"FAIL {name}: exit {rr.returncode} != {want_rc}")
        ok = False
    if want_out is not None and rr.stdout != want_out:
        print(f"FAIL {name}: stdout {rr.stdout!r} != {want_out!r}")
        ok = False
    if ok:
        print(f"ok   {name}")
    else:
        fails += 1

print(f"\n{len(list(TOML_DIR.glob('*.toml'))) - fails} passed, {fails} failed")
sys.exit(1 if fails else 0)
