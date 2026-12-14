"""抓取 pkg.go.dev/std 的包清单，存为 std_packages.json。

只需跑一次；之后翻译全程离线。
"""

from __future__ import annotations

import json
import pathlib
import re
import urllib.request

URL = "https://pkg.go.dev/std"
OUT = pathlib.Path(__file__).with_name("std_packages.json")


def main() -> int:
    req = urllib.request.Request(URL, headers={"User-Agent": "Mozilla/5.0"})
    html = urllib.request.urlopen(req, timeout=60).read().decode("utf-8", "replace")
    pkgs = sorted(set(re.findall(r'href="/([a-z][a-z0-9._/-]*?)@go[0-9.]+"', html)))
    if not pkgs:
        raise SystemExit("no packages found on pkg.go.dev/std")
    OUT.write_text(json.dumps(pkgs, indent=1), encoding="utf-8")
    print(f"wrote {len(pkgs)} packages to {OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
