#!/usr/bin/env python3
"""Build the full X toolchain for one host platform and package it.

Unlike bootstrap_toolchain.py (which always targets the current host), this
script cross-builds every binary with GOOS/GOARCH set, then packages the
result as a release asset with the same layout as a natively built one:

  bin/x[.exe], bin/xfmt[.exe]
  pkg/tool/<goos>_<goarch>/{compile,link,asm,cover,vet,preprofile,fix}[.exe]
  pkg/include/

It is used to produce the stage0 bootstrap assets for platforms that are not
the build host (for example darwin-arm64 built from linux-amd64).

Usage:
    python .github/scripts/ci/build_toolchain_asset.py \
        --platform darwin-arm64 --out-dir dist
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import package_toolchain
import select_toolchain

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


def read_version(root: Path) -> str:
    return (root / "VERSION").read_text(encoding="utf-8").splitlines()[0].strip()


def host_x(root: Path) -> Path:
    for name in ("x", "x.exe"):
        p = root / "bin" / name
        if p.is_file():
            return p
    raise SystemExit(f"no host bin/x or bin/x.exe under {root}; bootstrap the host first")


def target_env(root: Path, platform: str) -> dict[str, str]:
    goos, goarch = platform.split("-", 1)
    env = os.environ.copy()
    for key in ("GOROOT", "GOCACHE", "GOTOOLCHAIN", "GOENV", "GOFLAGS"):
        env.pop(key, None)
    env.update({
        "XROOT": str(root),
        "XTOOLCHAIN": "local",
        "CGO_ENABLED": "0",
        "GOOS": goos,
        "GOARCH": goarch,
    })
    return env


def run(cmd: list[str], cwd: Path, env: dict[str, str]) -> None:
    print("+", " ".join(cmd), flush=True)
    subprocess.run(cmd, cwd=cwd, env=env, check=True)


def build(root: Path, platform: str, xbin: Path, stage: Path) -> None:
    goos, goarch = platform.split("-", 1)
    suffix = ".exe" if goos == "windows" else ""
    host = f"{goos}_{goarch}"
    env = target_env(root, platform)
    (stage / "bin").mkdir(parents=True, exist_ok=True)
    tools_dir = stage / "pkg" / "tool" / host
    tools_dir.mkdir(parents=True, exist_ok=True)
    for pkg, tool in TOOLS.items():
        run([str(xbin), "build", "-o", str(tools_dir / (tool + suffix)), pkg],
            root / "src", env)
    run([str(xbin), "build", "-o", str(stage / "bin" / ("x" + suffix)), "cmd/x"],
        root / "src", env)
    run([str(xbin), "build", "-o", str(stage / "bin" / ("xfmt" + suffix)), "cmd/xfmt"],
        root / "src", env)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--platform", required=True, choices=select_toolchain.PLATFORMS)
    ap.add_argument("--version", default="",
                    help="X version, e.g. x0.0.4 (default: first line of VERSION)")
    ap.add_argument("--repo-root", type=Path, default=ROOT)
    ap.add_argument("--out-dir", type=Path, required=True)
    ap.add_argument("--include-dir", type=Path, default=None,
                    help="directory holding pkg/include headers "
                         "(default: <repo-root>/pkg/include)")
    args = ap.parse_args()

    root = args.repo_root.resolve()
    version = args.version or read_version(root)
    xbin = host_x(root)
    subprocess.run([sys.executable, str(PREPARE), "--repo-root", str(root)],
                   check=True)

    with tempfile.TemporaryDirectory(prefix="x-toolchain-asset-") as td:
        stage = Path(td)
        build(root, args.platform, xbin, stage)
        include_dir = args.include_dir or (root / "pkg" / "include")
        if include_dir.is_dir():
            shutil.copytree(include_dir, stage / "pkg" / "include")
        package_toolchain.package_asset(stage, args.platform, version, args.out_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())
