#!/usr/bin/env python3
"""Validate the generated X toolchain coverage tables.

Checks (for each of c/go/zig/rust):
  * inventory items are well-formed and have unique ``group/name`` keys;
  * every mapping entry is well-formed: covered => non-empty X counterparts,
    all tokens registered in x_cli_catalog.CATALOG; gap => empty X;
    non_goal => non-empty reason note; no mapping keys missing from inventory;
  * generated Markdown is UTF-8 without BOM, LF only, single trailing newline,
    relative links resolve;
  * summary numbers and the full-table row count / status distribution match
    the inventory and mapping;
  * the generated file equals the deterministic rendering of gen_tables.py.
Also checks x-cli.md and README.md encoding/links and README counts.

Usage:
    python -I compiler/tools/toolchain_coverage/verify_tables.py
Exit status 0 on success, 1 on any failed check.
"""

from __future__ import annotations

import re
import sys
import pathlib

if __package__ in (None, ""):
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common
import gen_tables
import x_cli_catalog

SUMMARY_PATTERNS = {
    "total": re.compile(r"^- 来源项总数：\*\*(\d+)\*\*$", re.M),
    "covered": re.compile(r"^- 有 X 对应（✅）：\*\*(\d+)\*\*$", re.M),
    "gap": re.compile(r"^- 未覆盖缺口（☐）：\*\*(\d+)\*\*$", re.M),
    "non_goal": re.compile(r"^- 非目标/不适用（—）：\*\*(\d+)\*\*$", re.M),
}


def parse_count(pattern: re.Pattern[str], text: str) -> int | None:
    m = pattern.search(text)
    return int(m.group(1)) if m else None


def verify_lang(lang: str) -> list[str]:
    problems: list[str] = []
    inv = common.load_inventory(lang)
    items = inv["items"]
    if not items:
        problems.append(f"{lang}: inventory has no items")
        return problems
    seen: set[str] = set()
    by_key: dict[str, dict] = {}
    for item in items:
        problems.extend(f"{lang}: {p}" for p in common.validate_item(item))
        key = common.item_key(item)
        if key in seen:
            problems.append(f"{lang}: duplicate inventory key {key}")
        seen.add(key)
        by_key[key] = item
    catalog = x_cli_catalog.tokens()
    if "" in catalog:
        problems.append("x_cli_catalog.CATALOG contains an empty token")
    for token, desc in x_cli_catalog.CATALOG.items():
        if not token.strip() or not str(desc).strip():
            problems.append(f"x_cli_catalog entry invalid: {token!r}")
        if token.split(" ", 1)[0] not in ("x", "env", "manifest"):
            problems.append(f"x_cli_catalog token prefix unknown: {token!r}")

    mapping = common.load_mapping(lang)
    unknown_keys = sorted(set(mapping) - seen)
    if unknown_keys:
        problems.append(f"{lang}: mapping has {len(unknown_keys)} keys not in inventory: {unknown_keys[:5]}")

    counts = {s: 0 for s in common.STATUS_ORDER}
    rendered_status: dict[str, str] = {}
    for key, item in by_key.items():
        entry = common.normalize_entry(mapping.get(key), key)
        status = entry["status"]
        counts[status] += 1
        rendered_status[key] = common.STATUS_MARK[status]
        alts = common.x_alternatives(entry["x"])
        if status == "covered":
            if not alts:
                problems.append(f"{lang}: covered item without X counterpart: {key}")
            for alt in alts:
                if alt not in catalog:
                    problems.append(f"{lang}: covered item {key} has unknown X token {alt!r}")
        elif status == "gap":
            if entry["x"]:
                problems.append(f"{lang}: gap item must have empty X counterpart: {key}")
        elif status == "non_goal":
            if not entry["note"]:
                problems.append(f"{lang}: non_goal item lacks a reason note: {key}")
            for alt in alts:
                if alt not in catalog:
                    problems.append(f"{lang}: non_goal item {key} has unknown X token {alt!r}")

    path = common.OUT / f"{lang}.md"
    if not path.exists():
        problems.append(f"{lang}: missing {path}")
        return problems
    problems.extend(common.check_markdown_bytes(path))
    problems.extend(common.check_relative_links(path))
    text = path.read_text(encoding="utf-8")

    total = len(items)
    for name in ("total", "covered", "gap", "non_goal"):
        got = parse_count(SUMMARY_PATTERNS[name], text)
        want = total if name == "total" else counts[name]
        if got != want:
            problems.append(f"{lang}: summary {name}={got} expected {want}")

    section = text.split(f"## 完整项表（{total} 行）", 1)
    if len(section) != 2:
        problems.append(f"{lang}: missing/wrong full table heading (N={total})")
    else:
        rows = [
            line
            for line in section[1].splitlines()
            if line.startswith("| ✅ ") or line.startswith("| ☐ ") or line.startswith("| — ")
        ]
        if len(rows) != total:
            problems.append(f"{lang}: full table has {len(rows)} data rows, expected {total}")
        dist = {"✅": 0, "☐": 0, "—": 0}
        for row in rows:
            mark = row.split(" ", 2)[1]
            if mark in dist:
                dist[mark] += 1
        for status, mark in common.STATUS_MARK.items():
            if dist[mark] != counts[status]:
                problems.append(
                    f"{lang}: full table mark {mark} count {dist[mark]} expected {counts[status]}"
                )

    expected = gen_tables.render_lang(lang)
    if text != expected:
        problems.append(f"{lang}: {path} differs from deterministic gen_tables output (rerun gen_tables.py)")

    # README row check
    readme = common.OUT / "README.md"
    if readme.exists():
        rtext = readme.read_text(encoding="utf-8")
        feasible = counts["covered"] + counts["gap"]
        pct = (100.0 * counts["covered"] / feasible) if feasible else 100.0
        marker = f"]({lang}.md) | {total} | {counts['covered']} | {counts['gap']} | {counts['non_goal']} | {pct:.2f}% |"
        if marker not in rtext:
            problems.append(f"{lang}: README summary row mismatch (expected {marker!r})")
    else:
        problems.append(f"{lang}: missing README.md")
    return problems


def verify_shared_docs() -> list[str]:
    problems: list[str] = []
    for name in ("README.md", "x-cli.md"):
        path = common.OUT / name
        if not path.exists():
            problems.append(f"missing {path}")
            continue
        problems.extend(common.check_markdown_bytes(path))
        problems.extend(common.check_relative_links(path))
    cli_path = common.OUT / "x-cli.md"
    if cli_path.exists():
        text = cli_path.read_text(encoding="utf-8")
        if text != gen_tables.render_cli_catalog():
            problems.append("x-cli.md differs from deterministic gen_tables output")
    readme = common.OUT / "README.md"
    if readme.exists():
        text = readme.read_text(encoding="utf-8")
        expected = gen_tables.render_readme(
            {
                lang: _summary(lang)
                for lang in gen_tables.LANGS
            }
        )
        if text != expected:
            problems.append("README.md differs from deterministic gen_tables output")
    return problems


def _summary(lang: str) -> dict:
    inv, _rows, total, counts = gen_tables.collect(lang)
    feasible = counts["covered"] + counts["gap"]
    pct = (100.0 * counts["covered"] / feasible) if feasible else 100.0
    return {
        "display": inv.get("baseline", {}).get("display", lang),
        "total": total,
        **counts,
        "pct": pct,
    }


def main() -> int:
    passed = 0
    issues: list[str] = []
    for lang in gen_tables.LANGS:
        probs = verify_lang(lang)
        if probs:
            issues.extend(probs)
            print(f"[FAIL] {lang}.md")
            for p in probs[:20]:
                print("   ", p)
            if len(probs) > 20:
                print(f"    ... {len(probs) - 20} more")
        else:
            passed += 1
            inv = common.load_inventory(lang)
            mapping = common.load_mapping(lang)
            counts = {s: 0 for s in common.STATUS_ORDER}
            for item in inv["items"]:
                key = common.item_key(item)
                counts[common.normalize_entry(mapping.get(key), key)["status"]] += 1
            print(
                f"[PASS] {lang}.md: {len(inv['items'])} rows, "
                f"{counts['covered']} covered, {counts['gap']} gap, {counts['non_goal']} non-goal, "
                f"UTF-8/no-BOM/LF/trailing-newline, checkmarks/counters consistent"
            )
    shared = verify_shared_docs()
    if shared:
        issues.extend(shared)
        print("[FAIL] README.md / x-cli.md")
        for p in shared[:20]:
            print("   ", p)
    else:
        print("[PASS] README.md / x-cli.md: encoding, links, deterministic content")
    print(f"== {passed} / {len(gen_tables.LANGS)} tables passed ==")
    return 1 if issues else 0


if __name__ == "__main__":
    sys.exit(main())
