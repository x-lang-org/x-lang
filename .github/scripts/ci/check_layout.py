#!/usr/bin/env python3
"""Check the formal 1:1 path mapping between upstream Go and x-lang.

The X tree keeps X naming (go->x, gofmt->xfmt, cgo->cx, .go->.x,
go.mod->x.mod, ...) but must stay structurally isomorphic to the upstream
Go release locked in versions.json. This script applies the same formal
mapping as go2x (internal/packages.RenameRelPath) and reports any missing or
extra paths.

Usage:
    python .github/scripts/ci/check_layout.py
    python .github/scripts/ci/check_layout.py --include-untracked
    python .github/scripts/ci/check_layout.py --upstream-file FILE
    python .github/scripts/ci/check_layout.py --upstream-ref go1.27.5 --json
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
CI_DIR = Path(__file__).resolve().parent
DEFAULT_UPSTREAM_FILE = CI_DIR / "upstream-go1.27.5.tree.json"
VERSIONS_FILE = CI_DIR / "versions.json"

# X-specific CI metadata is the only allowed structural addition.
EXCEPTION_PREFIXES = (
    ".github/workflows/",
    ".github/scripts/",
)


def load_versions() -> dict:
    try:
        return json.loads(VERSIONS_FILE.read_text(encoding="utf-8"))
    except OSError:
        return {}


def replace_cgo(seg: str) -> str:
    """cgo -> cx, preserving the Go names gccgo and gcgort."""
    if "cgo" not in seg:
        return seg
    seg = seg.replace("gccgo", "\x00GCCGO\x00")
    seg = seg.replace("gcgort", "\x00GCGORT\x00")
    seg = seg.replace("cgo", "cx")
    seg = seg.replace("\x00GCCGO\x00", "gccgo")
    seg = seg.replace("\x00GCGORT\x00", "gcgort")
    return seg


def formal_path(path: str) -> str:
    """Map one upstream Go tree path to the X tree path."""
    parts = path.replace("\\", "/").split("/")
    out = []
    protected = False
    for i, seg in enumerate(parts):
        if seg in ("vendor", "testdata"):
            protected = True
        q = seg
        if not protected:
            if q == "go":
                q = "x"
            elif q == "gofmt":
                q = "xfmt"
        if q in ("go.mod", "go.sum", "go.work"):
            q = "x" + q[2:]
        else:
            q = replace_cgo(q)
        if i == len(parts) - 1 and q.endswith(".go"):
            q = q[:-3] + ".x"
        out.append(q)
    return "/".join(out)


def is_exception(path: str) -> bool:
    return path.startswith(EXCEPTION_PREFIXES)


def load_upstream_file(path: Path) -> tuple[str, list[str]]:
    data = json.loads(path.read_text(encoding="utf-8"))
    return data["ref"], data["paths"]


def fetch_upstream(ref: str) -> list[str]:
    """Fetch the recursive tree for a golang/go ref from GitHub."""
    url = f"https://api.github.com/repos/golang/go/git/trees/{ref}?recursive=1"
    req = urllib.request.Request(url, headers={"User-Agent": "x-lang-layout-check"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        data = json.load(resp)
    if data.get("truncated"):
        raise SystemExit(f"upstream tree for {ref} is truncated by GitHub")
    return [
        ent["path"]
        for ent in data.get("tree", [])
        if ent.get("type") == "blob"
    ]


def list_actual(include_untracked: bool) -> list[str]:
    cmd = ["git", "-C", str(ROOT), "-c", "core.quotePath=false", "ls-files", "--cached"]
    if include_untracked:
        cmd += ["--others", "--exclude-standard"]
    out = subprocess.check_output(cmd, text=True, encoding="utf-8")
    return sorted(set(line for line in out.splitlines() if line))


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--upstream-file", type=Path, default=DEFAULT_UPSTREAM_FILE,
                    help="locked upstream tree manifest")
    ap.add_argument("--upstream-ref", default="",
                    help="fetch this golang/go ref from GitHub instead of the manifest")
    ap.add_argument("--include-untracked", action="store_true",
                    help="include untracked files that are not ignored")
    ap.add_argument("--json", action="store_true", help="emit a JSON report")
    ap.add_argument("--limit", type=int, default=200,
                    help="maximum paths to print per section (default 200)")
    args = ap.parse_args()

    versions = load_versions()
    if args.upstream_ref:
        ref = args.upstream_ref
        upstream = fetch_upstream(ref)
    else:
        ref, upstream = load_upstream_file(args.upstream_file)
        locked = versions.get("upstream_go")
        if locked and locked != ref:
            raise SystemExit(
                f"upstream manifest is {ref}, but versions.json locks {locked}"
            )

    expected: dict[str, str] = {}
    collisions = []
    for path in upstream:
        mapped = formal_path(path)
        if mapped in expected and expected[mapped] != path:
            collisions.append((expected[mapped], path, mapped))
        expected[mapped] = path

    actual = {p for p in list_actual(args.include_untracked) if not is_exception(p)}
    missing = sorted(set(expected) - actual)
    extra = sorted(actual - set(expected))

    report = {
        "upstream": ref,
        "upstream_paths": len(upstream),
        "actual_paths": len(actual),
        "collisions": collisions,
        "missing": missing,
        "extra": extra,
    }

    if args.json:
        json.dump(report, sys.stdout, ensure_ascii=False, indent=2)
        sys.stdout.write("\n")
    else:
        print(f"upstream: {ref} ({len(upstream)} files)")
        print(f"x-lang:   {len(actual)} files (excluding CI metadata)")
        if collisions:
            print(f"\n{len(collisions)} mapping collision(s):")
            for a, b, mapped in collisions[: args.limit]:
                print(f"  {a} + {b} -> {mapped}")
        if missing:
            print(f"\n{len(missing)} missing path(s):")
            for p in missing[: args.limit]:
                print(f"  M {p}")
            if len(missing) > args.limit:
                print(f"  ... {len(missing) - args.limit} more")
        if extra:
            print(f"\n{len(extra)} extra path(s):")
            for p in extra[: args.limit]:
                print(f"  E {p}")
            if len(extra) > args.limit:
                print(f"  ... {len(extra) - args.limit} more")
        if not (collisions or missing or extra):
            print("\nlayout OK: 0 differences")

    return 1 if (collisions or missing or extra) else 0


if __name__ == "__main__":
    sys.exit(main())
