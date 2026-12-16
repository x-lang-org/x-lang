#!/usr/bin/env python3
"""Package the built stage1 toolchain as a release asset with checksum.

Reads bin/x[.exe], bin/xfmt[.exe], and pkg/tool/<host>/
{compile,link,asm,cover,vet}[.exe] from the repository checkout and writes:

  <out-dir>/x-toolchain-v<version>-<platform>.<zip|tar.gz>
  <out-dir>/x-toolchain-v<version>-<platform>.<zip|tar.gz>.sha256

Usage:
    python .github/scripts/ci/package_toolchain.py --version x0.0.4 --platform linux-amd64 --out-dir dist
    python .github/scripts/ci/package_toolchain.py --version x0.0.4 --platform windows-amd64 --out-dir dist
"""

from __future__ import annotations

import argparse
import hashlib
import os
import sys
import tarfile
import zipfile
from pathlib import Path

import select_toolchain

ROOT = Path(__file__).resolve().parents[3]
TOOLS = ("compile", "link", "asm", "cover", "vet", "preprofile", "fix")
PLATFORMS = select_toolchain.PLATFORMS


def version_number(version: str) -> str:
    return version[1:] if version.startswith("x") else version


def collect_files(root: Path, platform: str) -> list[tuple[Path, str]]:
    windows = platform.startswith("windows-")
    host = platform.replace("-", "_")
    suffix = ".exe" if windows else ""
    rels = [f"bin/x{suffix}", f"bin/xfmt{suffix}"]
    rels += [f"pkg/tool/{host}/{tool}{suffix}" for tool in TOOLS]
    files: list[tuple[Path, str]] = []
    for rel in rels:
        path = root / rel
        if not path.is_file():
            raise SystemExit(f"missing stage1 binary: {path}")
        files.append((path, rel))
    include_dir = root / "pkg" / "include"
    if include_dir.is_dir():
        for p in sorted(include_dir.rglob("*")):
            if p.is_file():
                files.append((p, p.relative_to(root).as_posix()))
    return files


def package_asset(root: Path, platform: str, version: str, out_dir: Path) -> Path:
    """Package the toolchain under root for platform and write its checksum."""
    root = root.resolve()
    out_dir = out_dir.resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    tag = "x-toolchain-v" + version_number(version)
    files = collect_files(root, platform)

    if platform.startswith("windows-"):
        asset = out_dir / f"{tag}-{platform}.zip"
        with zipfile.ZipFile(asset, "w", zipfile.ZIP_DEFLATED) as z:
            for path, rel in files:
                z.write(path, rel)
    else:
        asset = out_dir / f"{tag}-{platform}.tar.gz"
        with tarfile.open(asset, "w:gz") as tf:
            for path, rel in files:
                info = tf.gettarinfo(str(path), arcname=rel)
                info.mode = 0o755
                with open(path, "rb") as fh:
                    tf.addfile(info, fh)

    digest = hashlib.sha256(asset.read_bytes()).hexdigest()
    sha_path = out_dir / (asset.name + ".sha256")
    sha_path.write_text(f"{digest}  {asset.name}\n", encoding="utf-8", newline="\n")
    print(f"{asset.name} {asset.stat().st_size} {digest}")
    return asset


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--version", required=True, help="X version, e.g. x0.0.4")
    ap.add_argument("--platform", required=True, choices=PLATFORMS)
    ap.add_argument("--repo-root", type=Path, default=ROOT)
    ap.add_argument("--out-dir", type=Path, required=True)
    args = ap.parse_args()
    if not version_number(args.version):
        raise SystemExit("--version must not be empty")

    package_asset(args.repo_root, args.platform, args.version, args.out_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())
