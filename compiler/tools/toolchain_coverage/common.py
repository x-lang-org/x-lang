#!/usr/bin/env python3
"""Shared helpers for the X toolchain coverage audit (standard library only).

Run with ``python -I`` from anywhere.  The audit compares the public
command-line surfaces of four reference toolchains (clang 22 + companion
binutils tools, Go 1.27.5, Zig 0.17.1, Rust 1.99.1) against X's ``x``
toolchain.  Inventories are JSON files under ``data/``; mappings live in
``map_<lang>.py``; ``gen_tables.py`` renders Markdown tables under
``doc/toolchain-coverage/``; ``verify_tables.py`` re-checks every number and
checkmark against the inventories, mappings and the X CLI catalog.

Item schema (one row per logical command / option / environment variable /
manifest / help topic):

    {"group": "go build", "kind": "option", "name": "-o",
     "syntax": "-o file", "detail": "force build to write ..."}

A stable key is ``group + "/" + name`` and must be unique inside one
inventory.  ``kind`` is one of ``command``, ``option``, ``env``,
``manifest``, ``topic``; ``detail`` is cleaned single-line text.
"""

from __future__ import annotations

import json
import pathlib
import sys
from typing import Any

BASE = pathlib.Path(__file__).resolve().parent
ROOT = BASE.parents[2]
DATA = BASE / "data"
OUT = ROOT / "doc" / "toolchain-coverage"

AUDIT_DATE = "2026-12-24"

KINDS = {
    "command": "命令",
    "option": "选项",
    "env": "环境变量",
    "manifest": "清单",
    "topic": "主题",
}

STATUS_MARK = {"covered": "✅", "gap": "☐", "non_goal": "—"}
STATUS_ORDER = ("covered", "gap", "non_goal")

LANGUAGES = ("c", "go", "zig", "rust")


def clean(value: Any) -> str:
    """Collapse whitespace/control characters into single spaces."""
    text = "" if value is None else str(value)
    text = text.replace("\r\n", " ").replace("\r", " ").replace("\n", " ")
    text = text.replace("\t", " ")
    text = "".join(" " if (ord(ch) < 32 or ord(ch) == 127) else ch for ch in text)
    return " ".join(text.split())


def esc(text: Any) -> str:
    """Escape text for a Markdown table cell (backslashes first, then pipes)."""
    return clean(text).replace("\\", "\\\\").replace("|", "\\|")


def code(text: Any) -> str:
    """Render text as a Markdown code span safe inside a GFM table cell."""
    text = esc(text)
    runs = __import__("re").findall(r"`+", text)
    fence = "`" * (max((len(r) for r in runs), default=0) + 1)
    if fence == "`":
        return "`" + text + "`"
    needs_pad = (
        text.startswith("`")
        or text.endswith("`")
        or (text.startswith(" ") and text.endswith(" ") and bool(text.strip(" ")))
    )
    pad = " " if needs_pad else ""
    return fence + pad + text + pad + fence


def item_key(item: dict[str, Any]) -> str:
    return f"{item['group']}/{item['name']}"


def validate_item(item: dict[str, Any]) -> list[str]:
    problems: list[str] = []
    for key in ("group", "kind", "name", "syntax", "detail"):
        if key not in item:
            problems.append(f"missing field {key!r}: {item!r}")
    if problems:
        return problems
    if not isinstance(item["group"], str) or not item["group"].strip():
        problems.append(f"empty group: {item!r}")
    if item["kind"] not in KINDS:
        problems.append(f"unknown kind {item['kind']!r} in {item['group']}/{item['name']}")
    if not isinstance(item["name"], str) or not item["name"].strip():
        problems.append(f"empty name: {item!r}")
    if not isinstance(item["syntax"], str):
        problems.append(f"syntax must be a string: {item!r}")
    if not isinstance(item["detail"], str):
        problems.append(f"detail must be a string: {item!r}")
    return problems


def inventory_path(lang: str) -> pathlib.Path:
    return DATA / f"{lang}_inventory.json"


def load_inventory(lang: str) -> dict[str, Any]:
    path = inventory_path(lang)
    if not path.exists():
        raise SystemExit(f"missing inventory: {path} (run inventory_{lang}.py first)")
    with path.open("r", encoding="utf-8") as handle:
        data = json.load(handle)
    if not isinstance(data, dict) or not isinstance(data.get("items"), list):
        raise SystemExit(f"bad inventory shape in {path}")
    return data


def write_json(path: pathlib.Path, obj: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(obj, ensure_ascii=False, indent=2, sort_keys=False) + "\n"
    path.write_text(text, encoding="utf-8", newline="\n")


def write_text(path: pathlib.Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    if not text.endswith("\n"):
        text += "\n"
    path.write_text(text, encoding="utf-8", newline="\n")


def check_markdown_bytes(path: pathlib.Path) -> list[str]:
    """Check UTF-8 without BOM, LF only, single trailing newline."""
    problems: list[str] = []
    raw = path.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        problems.append(f"{path}: UTF-8 BOM present")
    if b"\r" in raw:
        problems.append(f"{path}: CR/CRLF line endings present")
    if not raw.endswith(b"\n"):
        problems.append(f"{path}: missing trailing newline")
    if raw.endswith(b"\n\n"):
        problems.append(f"{path}: extra blank line at end of file")
    try:
        raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        problems.append(f"{path}: not valid UTF-8: {exc}")
    return problems


def check_relative_links(path: pathlib.Path) -> list[str]:
    problems: list[str] = []
    import re

    text = path.read_text(encoding="utf-8")
    for match in re.finditer(r"\[[^\]]*\]\(([^)]+)\)", text):
        target = match.group(1).strip()
        if target.startswith(("http://", "https://", "#", "mailto:")):
            continue
        target = target.split("#")[0]
        if not target:
            continue
        if target.startswith("<") and target.endswith(">"):
            target = target[1:-1]
        candidate = (path.parent / target).resolve()
        if not candidate.exists() and not candidate.with_suffix(".md").exists():
            problems.append(f"{path}: broken relative link {target!r}")
    return problems


def load_mapping(lang: str) -> dict[str, dict[str, Any]]:
    """Import ``map_<lang>.py`` and return its ``MAPPING`` dict."""
    import importlib

    if str(BASE) not in sys.path:
        sys.path.insert(0, str(BASE))
    module = importlib.import_module(f"map_{lang}")
    mapping = getattr(module, "MAPPING", None)
    if not isinstance(mapping, dict):
        raise SystemExit(f"map_{lang}.py must define a dict MAPPING")
    return mapping


def normalize_entry(entry: Any, key: str) -> dict[str, Any]:
    """Normalize a mapping entry to {'status', 'x', 'note'}.

    Accepted forms:
      {"status": "covered"|"gap"|"non_goal", "x": "...", "note": "..."}
      ("covered"|"gap"|"non_goal", "x", "note")
    """
    if entry is None:
        return {"status": "gap", "x": "", "note": ""}
    if isinstance(entry, dict):
        status = str(entry.get("status", "gap"))
        x = clean(entry.get("x", ""))
        note = clean(entry.get("note", ""))
    elif isinstance(entry, (tuple, list)) and len(entry) == 3:
        status, x, note = entry
        x = clean(x)
        note = clean(note)
    else:
        raise SystemExit(f"bad mapping entry for {key}: {entry!r}")
    if status not in STATUS_MARK:
        raise SystemExit(f"bad status for {key}: {status!r}")
    return {"status": status, "x": x, "note": note}


def x_alternatives(x: str) -> list[str]:
    """Split an X counterpart cell into alternatives on ' / '."""
    return [part.strip() for part in x.split(" / ") if part.strip()]
