#!/usr/bin/env python3
"""Download, verify, and extract the bootstrap toolchain release asset.

The release and asset names are chosen by select_toolchain for the locked
version (or --version). Both the asset and its .sha256 file are fetched from
the public GitHub Release.

Usage:
    python .github/scripts/ci/fetch_toolchain.py --platform linux-amd64 --dest .bootstrap-download/stage0
    python .github/scripts/ci/fetch_toolchain.py --platform windows-amd64 --dest . --chmod-x
"""

from __future__ import annotations

import argparse
import hashlib
import shutil
import sys
import tarfile
import tempfile
import urllib.request
import zipfile
from pathlib import Path

import select_toolchain

ROOT = Path(__file__).resolve().parents[3]


def safe_target(dest: Path, name: str) -> Path:
    p = (dest / name).resolve()
    if dest.resolve() != p and dest.resolve() not in p.parents:
        raise SystemExit(f"unsafe archive member path: {name}")
    return p


def extract_zip(archive: Path, dest: Path) -> None:
    dest.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as z:
        for info in z.infolist():
            if info.is_dir():
                continue
            target = safe_target(dest, info.filename)
            target.parent.mkdir(parents=True, exist_ok=True)
            with z.open(info) as src, open(target, "wb") as out:
                shutil.copyfileobj(src, out)


def extract_tar(archive: Path, dest: Path) -> None:
    dest.mkdir(parents=True, exist_ok=True)
    with tarfile.open(archive, "r:gz") as tf:
        for member in tf.getmembers():
            if not member.isfile():
                continue
            target = safe_target(dest, member.name)
            target.parent.mkdir(parents=True, exist_ok=True)
            src = tf.extractfile(member)
            if src is None:
                continue
            with src, open(target, "wb") as out:
                shutil.copyfileobj(src, out)
            target.chmod(member.mode & 0o777 or 0o644)


def download(url: str, dest: Path) -> None:
    req = urllib.request.Request(url, headers={"User-Agent": "x-lang-toolchain-fetch"})
    with urllib.request.urlopen(req, timeout=120) as resp, open(dest, "wb") as out:
        shutil.copyfileobj(resp, out)


def chmod_x(root: Path, platform: str) -> None:
    if platform.startswith("windows-"):
        return
    host = platform.replace("-", "_")
    for p in [root / "bin" / "x", root / "bin" / "xfmt",
              *sorted((root / "pkg" / "tool" / host).glob("*"))]:
        if p.is_file():
            p.chmod(0o755)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--version", default="")
    ap.add_argument("--repo-root", type=Path, default=ROOT)
    ap.add_argument("--platform", required=True,
                    choices=["linux-amd64", "windows-amd64"])
    ap.add_argument("--dest", type=Path, required=True)
    ap.add_argument("--chmod-x", action="store_true",
                    help="mark linux binaries executable after extraction")
    args = ap.parse_args()

    version = args.version or select_toolchain.read_version(args.repo_root)
    sel = select_toolchain.selection(version)
    asset = sel["asset_linux"] if args.platform == "linux-amd64" else sel["asset_windows"]
    url = f"{sel['release_base']}/{asset}"

    with tempfile.TemporaryDirectory(prefix="x-toolchain-") as td:
        td_path = Path(td)
        archive = td_path / asset
        sha_file = td_path / (asset + ".sha256")
        print(f"fetching {url}")
        download(url, archive)
        download(url + ".sha256", sha_file)
        expected = sha_file.read_text(encoding="utf-8").split()[0].strip().lower()
        actual = hashlib.sha256(archive.read_bytes()).hexdigest()
        if expected != actual:
            raise SystemExit(
                f"sha256 mismatch for {asset}: got {actual}, want {expected}"
            )
        dest = args.dest
        dest.mkdir(parents=True, exist_ok=True)
        if asset.endswith(".zip"):
            extract_zip(archive, dest)
        elif asset.endswith(".tar.gz"):
            extract_tar(archive, dest)
        else:
            raise SystemExit(f"unsupported archive type: {asset}")
        chmod_x(dest, args.platform)
        print(f"extracted {asset} -> {dest} (sha256 verified)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
