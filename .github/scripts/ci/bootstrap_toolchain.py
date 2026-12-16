#!/usr/bin/env python3
"""Bootstrap the X toolchain from a stage0 X release.

The script:
  1. installs stage0 ``bin/`` and ``pkg/tool/<host>/`` into this checkout
     (when --bootstrap points at an external toolchain root),
  2. generates the ignored sources from prepare_x_source.py,
  3. temporarily rewrites ``//x:cx_*`` directives to ``//x:cgo_*`` when the
     stage0 compiler predates 0.0.3 and cannot parse the new spelling,
  4. builds compile/link/asm/cover/vet/x/xfmt from the current tree,
  5. restores every temporarily modified source file, and
  6. installs the rebuilt stage1 binaries into ``bin/`` and
     ``pkg/tool/<host>/``.

Usage:
    python .github/scripts/ci/bootstrap_toolchain.py --bootstrap PATH
    python .github/scripts/ci/bootstrap_toolchain.py   # stage0 already
                                                       # installed in repo root
"""

from __future__ import annotations

import argparse
import os
import platform
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
PREPARE = Path(__file__).resolve().parent / "prepare_x_source.py"

TOOLS = {
    "cmd/compile": "compile",
    "cmd/link": "link",
    "cmd/asm": "asm",
    "cmd/cover": "cover",
    "cmd/vet": "vet",
    "cmd/preprofile": "preprofile",
    "cmd/fix": "fix",
}


def host_port() -> str:
    sysname = platform.system().lower()
    os_name = {"windows": "windows", "linux": "linux", "darwin": "darwin"}.get(sysname, sysname)
    machine = platform.machine().lower()
    arch = {"amd64": "amd64", "x86_64": "amd64", "arm64": "arm64", "aarch64": "arm64"}.get(machine, machine)
    return f"{os_name}_{arch}"


def exe_suffix() -> str:
    return ".exe" if os.name == "nt" else ""


def find_x(root: Path) -> Path:
    for name in ("x.exe", "x"):
        p = root / "bin" / name
        if p.is_file():
            return p
    raise SystemExit(f"no stage0 bin/x or bin/x.exe under {root}")


def install_stage0(bootstrap: Path, root: Path, host: str) -> None:
    if bootstrap.resolve() == root.resolve():
        return
    src_bin = bootstrap / "bin"
    if not src_bin.is_dir():
        raise SystemExit(f"bootstrap has no bin/ directory: {bootstrap}")
    (root / "bin").mkdir(parents=True, exist_ok=True)
    for name in ("x", "x.exe", "xfmt", "xfmt.exe"):
        p = src_bin / name
        if p.is_file():
            shutil.copy2(p, root / "bin" / name)
    src_tools = bootstrap / "pkg" / "tool" / host
    if not src_tools.is_dir():
        # The release may use the bootstrap host name from its own build.
        matches = sorted((bootstrap / "pkg" / "tool").glob("*"))
        if len(matches) == 1 and matches[0].is_dir():
            src_tools = matches[0]
        else:
            raise SystemExit(f"bootstrap has no pkg/tool/{host} directory: {bootstrap}")
    dst_tools = root / "pkg" / "tool" / host
    dst_tools.mkdir(parents=True, exist_ok=True)
    for p in src_tools.iterdir():
        if p.is_file():
            shutil.copy2(p, dst_tools / p.name)
    src_include = bootstrap / "pkg" / "include"
    if src_include.is_dir():
        dst_include = root / "pkg" / "include"
        dst_include.mkdir(parents=True, exist_ok=True)
        for p in src_include.iterdir():
            if p.is_file():
                shutil.copy2(p, dst_include / p.name)
    print(f"installed stage0 toolchain from {bootstrap} ({host})")


def stage0_version(xbin: Path, root: Path) -> tuple[int, int, int] | None:
    env = tool_env(root)
    try:
        out = subprocess.check_output([str(xbin), "version"], cwd=root,
                                      env=env, text=True, encoding="utf-8",
                                      errors="replace")
    except (OSError, subprocess.CalledProcessError) as exc:
        print(f"warning: cannot read stage0 version: {exc}")
        return None
    m = re.search(r"\bx(\d+)\.(\d+)\.(\d+)\b", out)
    if not m:
        print(f"warning: unrecognized stage0 version output: {out.strip()}")
        return None
    return tuple(int(x) for x in m.groups())


def tool_env(root: Path) -> dict[str, str]:
    env = os.environ.copy()
    for key in ("GOROOT", "GOCACHE", "GOTOOLCHAIN", "GOENV", "GOFLAGS"):
        env.pop(key, None)
    env["XROOT"] = str(root)
    env["XTOOLCHAIN"] = "local"
    env["CGO_ENABLED"] = "0"
    return env


def patch_cx_directives(root: Path) -> dict[Path, bytes]:
    """Rewrite line-start //x:cx_ to //x:cgo_ for a pre-0.0.3 stage0."""
    saved: dict[Path, bytes] = {}
    files = 0
    lines = 0
    for path in (root / "src").rglob("*.x"):
        try:
            data = path.read_bytes()
        except OSError:
            continue
        if b"//x:cx_" not in data:
            continue
        text = data.replace(b"\n//x:cx_", b"\n//x:cgo_")
        if data.startswith(b"//x:cx_"):
            text = b"//x:cgo_" + text[len(b"//x:cx_"):]
        if text != data:
            saved[path] = data
            path.write_bytes(text)
            files += 1
            lines += data.count(b"//x:cx_")
    print(f"patched //x:cx_ -> //x:cgo_ in {files} file(s), {lines} line(s)")
    return saved


def restore(saved: dict[Path, bytes]) -> None:
    for path, data in saved.items():
        path.write_bytes(data)


def run(cmd: list[str], cwd: Path, env: dict[str, str]) -> None:
    print("+", " ".join(str(c) for c in cmd), flush=True)
    subprocess.run(cmd, cwd=cwd, env=env, check=True)


def build_all(xbin: Path, outdir: Path, root: Path,
              env: dict[str, str], suffix: str) -> None:
    for pkg, tool in TOOLS.items():
        run([str(xbin), "build", "-o", str(outdir / (tool + suffix)), pkg],
            root / "src", env)
    run([str(xbin), "build", "-o", str(outdir / ("x" + suffix)), "cmd/x"],
        root / "src", env)
    run([str(xbin), "build", "-o", str(outdir / ("xfmt" + suffix)), "cmd/xfmt"],
        root / "src", env)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--bootstrap", type=Path, default=None,
                    help="stage0 toolchain root containing bin/ and pkg/tool/; "
                         "omit when stage0 is already installed in this checkout")
    ap.add_argument("--repo-root", type=Path, default=ROOT)
    ap.add_argument("--no-directive-patch", action="store_true",
                    help="never rewrite //x:cx_ directives for stage0")
    args = ap.parse_args()
    root = args.repo_root.resolve()
    host = host_port()
    suffix = exe_suffix()

    if args.bootstrap:
        install_stage0(args.bootstrap.resolve(), root, host)
    xbin = find_x(root)

    subprocess.run([sys.executable, str(PREPARE), "--repo-root", str(root)],
                   check=True)

    ver = stage0_version(xbin, root)
    if ver:
        print("stage0:", ".".join(str(x) for x in ver))

    outdir = Path(tempfile.mkdtemp(prefix="x-stage1-"))
    env = tool_env(root)
    saved: dict[Path, bytes] = {}
    try:
        try:
            build_all(xbin, outdir, root, env, suffix)
        except subprocess.CalledProcessError:
            if args.no_directive_patch:
                raise
            # Pre-0.0.3 stage0 compilers only know //x:cgo_* directives.
            # Retry once with the compatibility spelling; source is restored
            # in the finally block.
            print("stage0 build failed; retrying with //x:cgo_ compatibility",
                  flush=True)
            saved = patch_cx_directives(root)
            build_all(xbin, outdir, root, env, suffix)
    finally:
        restore(saved)
        if saved:
            print(f"restored {len(saved)} patched source file(s)")

    (root / "bin").mkdir(parents=True, exist_ok=True)
    tools_dir = root / "pkg" / "tool" / host
    tools_dir.mkdir(parents=True, exist_ok=True)
    for name in ("x", "xfmt"):
        shutil.copy2(outdir / (name + suffix), root / "bin" / (name + suffix))
    for tool in TOOLS.values():
        shutil.copy2(outdir / (tool + suffix), tools_dir / (tool + suffix))
    shutil.rmtree(outdir, ignore_errors=True)

    env = tool_env(root)
    out = subprocess.check_output([str(root / "bin" / ("x" + suffix)), "version"],
                                  cwd=root, env=env, text=True,
                                  encoding="utf-8", errors="replace")
    print("stage1:", out.strip())
    return 0


if __name__ == "__main__":
    sys.exit(main())
