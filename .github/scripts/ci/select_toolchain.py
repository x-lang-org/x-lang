#!/usr/bin/env python3
"""Select the bootstrap toolchain for the version in VERSION.

The upstream Go tree is locked in versions.json. X iterations use the
previous X toolchain to build/test the next one:

  x0.0.3 -> x-toolchain-v0.0.3   (initial bootstrap)
  x0.0.4 -> x-toolchain-v0.0.3
  x0.0.N -> x-toolchain-v0.0.(N-1)  (N >= 4)

Usage:
    python .github/scripts/ci/select_toolchain.py
    python .github/scripts/ci/select_toolchain.py --github-output
    python .github/scripts/ci/select_toolchain.py --version x0.0.4 --json
    python .github/scripts/ci/select_toolchain.py --check-release
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
CI_DIR = Path(__file__).resolve().parent
VERSIONS_FILE = CI_DIR / "versions.json"
DEFAULT_REPO = "x-lang-org/x-lang"
RE_VERSION = re.compile(r"^x(\d+)\.(\d+)\.(\d+)$")

# Phase 1 host platforms: 64-bit Linux, macOS and Windows on amd64/arm64.
PLATFORMS = (
    "linux-amd64",
    "linux-arm64",
    "darwin-amd64",
    "darwin-arm64",
    "windows-amd64",
    "windows-arm64",
)


def asset_name(tag: str, platform: str) -> str:
    archive = ".zip" if platform.startswith("windows-") else ".tar.gz"
    return f"{tag}-{platform}{archive}"


def read_version(root: Path) -> str:
    lines = (root / "VERSION").read_text(encoding="utf-8").splitlines()
    if not lines:
        raise SystemExit("VERSION is empty")
    return lines[0].strip()


def parse_version(version: str) -> tuple[int, int, int]:
    m = RE_VERSION.match(version)
    if not m:
        raise SystemExit(f"unsupported VERSION {version!r}; expected x<major>.<minor>.<patch>")
    return tuple(int(x) for x in m.groups())


def bootstrap_version(version: str) -> str:
    major, minor, patch = parse_version(version)
    if (major, minor, patch) == (0, 0, 3):
        return "0.0.3"
    if major == 0 and minor == 0 and patch >= 4:
        return f"0.0.{patch - 1}"
    raise SystemExit(
        f"no bootstrap mapping for {version}; update select_toolchain.py "
        f"(known: x0.0.3 -> x-toolchain-v0.0.3, x0.0.N>=4 -> x-toolchain-v0.0.(N-1))"
    )


def selection(version: str) -> dict:
    versions = json.loads(VERSIONS_FILE.read_text(encoding="utf-8"))
    boot = bootstrap_version(version)
    tag = f"x-toolchain-v{boot}"
    sel = {
        "version": version,
        "bootstrap_version": boot,
        "toolchain_tag": tag,
        "assets": {p: asset_name(tag, p) for p in PLATFORMS},
        "upstream_go": versions.get("upstream_go", ""),
        "upstream_go_sha": versions.get("upstream_go_sha", ""),
        "release_base": f"https://github.com/{DEFAULT_REPO}/releases/download/{tag}",
    }
    for platform, asset in sel["assets"].items():
        sel[f"asset_{platform.replace('-', '_')}"] = asset
    return sel


def check_release(sel: dict) -> None:
    for key in sel["assets"].values():
        url = f"{sel['release_base']}/{key}"
        req = urllib.request.Request(url, method="HEAD",
                                     headers={"User-Agent": "x-lang-toolchain-select"})
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                if resp.status != 200:
                    raise SystemExit(f"{url}: HTTP {resp.status}")
        except urllib.error.HTTPError as exc:
            raise SystemExit(f"bootstrap asset missing: {url}: HTTP {exc.code}")
        except urllib.error.URLError as exc:
            raise SystemExit(f"cannot check bootstrap asset {url}: {exc}")
    print("bootstrap release assets are available", file=sys.stderr)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--version", default="",
                    help="version string to select for (default: first line of VERSION)")
    ap.add_argument("--repo-root", type=Path, default=ROOT)
    ap.add_argument("--github-output", action="store_true",
                    help="append key=value lines to $GITHUB_OUTPUT")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--check-release", action="store_true",
                    help="verify both release assets exist")
    args = ap.parse_args()

    version = args.version or read_version(args.repo_root)
    sel = selection(version)
    if args.check_release:
        check_release(sel)

    if args.json:
        print(json.dumps(sel, indent=2))
        return 0
    if args.github_output:
        out = os.environ.get("GITHUB_OUTPUT")
        if not out:
            raise SystemExit("--github-output requires GITHUB_OUTPUT")
        with open(out, "a", encoding="utf-8", newline="\n") as f:
            for key, value in sel.items():
                if isinstance(value, dict):
                    continue
                f.write(f"{key}={value}\n")
        return 0
    for key, value in sel.items():
        print(f"{key}={value}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
