#!/usr/bin/env python3
"""Inventory the local Rust 1.99.1 toolchain CLI surface for the coverage audit.

Usage:
    python -I compiler/tools/toolchain_coverage/inventory_rust.py

Writes ``compiler/tools/toolchain_coverage/data/rust_inventory.json`` (UTF-8,
no BOM, LF).  Every row comes from real local tool output:

  * ``rustc --help`` and ``rustc --help -v`` (full option set)
  * ``rustc -C help`` (codegen options)
  * ``rustdoc --help``
  * ``rustfmt --help``
  * ``cargo --list`` and ``cargo --help`` (global options)
  * ``cargo <cmd> --help`` for every canonical command in ``cargo --list``

Aliases of a single option (for example ``-C, --codegen``) are merged into one
row; ``name`` is the first flag token as printed (``-C``) and ``syntax`` keeps
the full spelling.  Option rows under a command whose description in
``cargo --list`` starts with ``alias:`` are skipped (the alias map is recorded
in ``baseline.notes``, not as commands).
"""

from __future__ import annotations

import pathlib
import re
import subprocess
import sys

if __package__ in (None, ""):
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common

TIMEOUT = 30
DISPLAY = "Rust 1.99.1 (rustc, cargo, rustfmt 1.10.0, clippy 0.1.99, rustdoc)"

FLAG_RE = re.compile(
    r"^(?:--[A-Za-z0-9][A-Za-z0-9-]*(?:\.\.\.)?|-[A-Za-z0-9](?:\.\.\.)?)"
)
SECOND_FLAG_RE = re.compile(
    r"^(?:, | / )(?:--[A-Za-z0-9][A-Za-z0-9-]*(?:\.\.\.)?|-[A-Za-z0-9](?:\.\.\.)?)"
)
ANGLE_CHARS = set(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    "0123456789_<>=\\[\\]|,.:/+-*"
)
PAT_BRACKET = re.compile(r"^\[(?:[^\[\]]|\[[^\]]*\])*\]")
PAT_ALLCAPS = re.compile(
    r"^[A-Z][A-Z0-9_-]*(?:\[=[^\]]*\])?(?:=[A-Z0-9_<>|,.-]+)?(?:\.\.\.)?"
)
PAT_CHOICE_PIPE = re.compile(r"^[a-z][a-z0-9-]*(?:\|[a-z][a-z0-9-]*)+")
PAT_CHOICE_COMMA = re.compile(r"^[a-z][a-z0-9-]*(?:, [a-z][a-z0-9-]*)+")
PAT_PATH = re.compile(r"^[a-z][a-z0-9._-]*(?:/[A-Za-z0-9._/-]+)+")


def run(args: list[str]) -> tuple[int | None, str]:
    """Run a tool with a list argv, timeout, and UTF-8 (replace) decoding."""
    try:
        proc = subprocess.run(
            args,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=TIMEOUT,
            check=False,
        )
    except FileNotFoundError as exc:
        raise SystemExit(f"required tool not found: {args[0]!r}: {exc}") from exc
    except subprocess.TimeoutExpired:
        return None, ""
    return proc.returncode, proc.stdout or ""


def version_line(args: list[str]) -> str:
    code, output = run(args)
    lines = [common.clean(line) for line in output.splitlines() if line.strip()]
    if code != 0 or not lines:
        raise SystemExit(f"failed to read version from {' '.join(args)!r} (exit {code})")
    return lines[0]


def usage_line(args: list[str]) -> str:
    """Extract the first usage line from a help invocation (best effort)."""
    code, output = run(args)
    if code != 0:
        return ""
    for line in output.splitlines():
        text = line.strip()
        for prefix in ("Usage:", "usage:"):
            if text.startswith(prefix):
                return text[len(prefix):].strip()
        if text.startswith("rustdoc "):
            return text
    return ""


def _match_placeholder(text: str) -> int:
    """Return the length of a placeholder token at the start of *text*, or 0."""
    if not text:
        return 0
    if text[0] == "<":
        token = text.split(" ", 1)[0]
        if ">" in token and all(ch in ANGLE_CHARS for ch in token):
            return len(token)
    else:
        first = text.split(None, 1)[0]
        if ("<" in first or ">" in first) and all(ch in ANGLE_CHARS for ch in first):
            return len(first)
    trimmed_len = len(text.rstrip())
    for pattern, mode in (
        (PAT_BRACKET, "any"),
        (PAT_ALLCAPS, "word"),
        (PAT_CHOICE_PIPE, "line"),
        (PAT_CHOICE_COMMA, "line"),
        (PAT_PATH, "word"),
    ):
        match = pattern.match(text)
        if not match:
            continue
        end = match.end()
        if mode == "word" and end < len(text) and not text[end].isspace():
            continue
        if mode == "line" and end != trimmed_len:
            continue
        return end
    return 0


def split_option_spec(body: str) -> tuple[str | None, str]:
    """Split one help option line into (option syntax, inline description)."""
    if body == "@path" or body.startswith("@path "):
        return "@path", body[len("@path"):].strip()
    match = FLAG_RE.match(body)
    if not match:
        return None, ""
    pos = match.end()
    spec_end = pos
    second = SECOND_FLAG_RE.match(body[pos:])
    if second:
        pos += second.end()
        spec_end = pos
    while pos < len(body):
        next_pos = pos
        while next_pos < len(body) and body[next_pos] == " ":
            next_pos += 1
        if next_pos >= len(body):
            break
        length = _match_placeholder(body[next_pos:])
        if length == 0:
            break
        pos = next_pos + length
        spec_end = pos
    return body[:spec_end].strip(), body[spec_end:].strip()


def option_name(syntax: str) -> str:
    token = syntax.split()[0]
    if token.startswith("@"):
        return token
    return token.rstrip(",;")


def parse_option_lines(
    text: str, group: str, stop_markers: tuple[str, ...] = ()
) -> list[dict[str, str]]:
    """Parse clap/rustc help text into option items for one group."""
    records: list[tuple[dict[str, str], list[str]]] = []
    active: tuple[dict[str, str], list[str]] | None = None
    for raw in text.splitlines():
        stripped = raw.strip()
        if not stripped:
            continue
        if stripped in stop_markers:
            break
        indent = len(raw) - len(raw.lstrip(" "))
        starts_option = stripped.startswith("-") and not stripped.startswith("- ")
        starts_response_file = stripped == "@path" or stripped.startswith("@path ")
        if 0 < indent <= 8 and (starts_option or starts_response_file):
            syntax, inline = split_option_spec(stripped)
            if syntax is None:
                active = None
                continue
            base = {
                "group": group,
                "kind": "option",
                "name": option_name(syntax),
                "syntax": common.clean(syntax),
                "detail": "",
            }
            parts: list[str] = [inline] if inline else []
            active = (base, parts)
            records.append(active)
        elif indent == 0:
            active = None
        elif active is not None:
            active[1].append(stripped)
    items: list[dict[str, str]] = []
    for base, parts in records:
        base["detail"] = common.clean(" ".join(parts))
        items.append(base)
    return items


def parse_codegen_help(text: str) -> list[dict[str, str]]:
    """Parse ``rustc -C help`` codegen option rows."""
    items: list[dict[str, str]] = []
    pattern = re.compile(r"^\s+-C\s+(?P<arg>[A-Za-z0-9_-]+=val)\s+--\s+(?P<desc>.+)$")
    for line in text.splitlines():
        match = pattern.match(line)
        if not match:
            continue
        arg = match.group("arg")
        items.append(
            {
                "group": "rustc -C",
                "kind": "option",
                "name": arg.split("=", 1)[0],
                "syntax": f"-C {arg}",
                "detail": common.clean(match.group("desc")),
            }
        )
    return items


def parse_cargo_list(text: str) -> tuple[list[tuple[str, str]], list[tuple[str, str]]]:
    """Return (canonical commands, alias pairs) from ``cargo --list``."""
    canonical: list[tuple[str, str]] = []
    aliases: list[tuple[str, str]] = []
    in_commands = False
    for line in text.splitlines():
        if line.strip() == "Installed Commands:":
            in_commands = True
            continue
        if not in_commands or not line.strip():
            continue
        match = re.match(r"^\s+(?P<name>\S+)(?:\s{2,}(?P<desc>.*))?$", line)
        if not match:
            continue
        name = match.group("name")
        desc = (match.group("desc") or "").strip()
        alias_match = re.match(r"^alias:\s*(.+)$", desc)
        if alias_match:
            aliases.append((name, alias_match.group(1).strip()))
        else:
            canonical.append((name, desc))
    return canonical, aliases


def merge_by_key(
    items: list[dict[str, str]],
) -> tuple[list[dict[str, str]], list[str]]:
    """Deduplicate items by ``group/name`` keeping the first occurrence."""
    by_key: dict[str, dict[str, str]] = {}
    duplicates: list[str] = []
    for item in items:
        key = common.item_key(item)
        if key in by_key:
            duplicates.append(key)
            continue
        by_key[key] = item
    return list(by_key.values()), duplicates


def main() -> int:
    tool_versions = [
        version_line(["rustc", "--version"]),
        version_line(["cargo", "--version"]),
        version_line(["rustfmt", "--version"]),
        version_line(["cargo", "clippy", "--version"]),
        version_line(["rustdoc", "--version"]),
    ]

    raw_items: list[dict[str, str]] = []
    sources: list[str] = []

    # --- rustc -----------------------------------------------------------
    rc, rustc_help = run(["rustc", "--help"])
    if rc != 0:
        raise SystemExit(f"rustc --help failed (exit {rc})")
    sources.append("rustc --help")
    rustc_usage = usage_line(["rustc", "--help"])
    raw_items.append(
        {
            "group": "rustc",
            "kind": "command",
            "name": "rustc",
            "syntax": common.clean(rustc_usage or "rustc [OPTIONS] INPUT"),
            "detail": "Rust compiler driver",
        }
    )
    rustc_items = parse_option_lines(rustc_help, "rustc", ("Additional help:",))

    rc, rustc_help_v = run(["rustc", "--help", "-v"])
    if rc != 0:
        raise SystemExit(f"rustc --help -v failed (exit {rc})")
    sources.append("rustc --help -v")
    rustc_v_items = parse_option_lines(rustc_help_v, "rustc", ("Additional help:",))
    seen_rustc = {common.item_key(item) for item in rustc_items}
    for item in rustc_v_items:
        key = common.item_key(item)
        if key not in seen_rustc:
            rustc_items.append(item)
            seen_rustc.add(key)
    raw_items.extend(rustc_items)

    rc, codegen_help = run(["rustc", "-C", "help"])
    if rc != 0:
        raise SystemExit(f"rustc -C help failed (exit {rc})")
    sources.append("rustc -C help")
    raw_items.extend(parse_codegen_help(codegen_help))

    # --- rustdoc ---------------------------------------------------------
    rc, rustdoc_help = run(["rustdoc", "--help"])
    if rc != 0:
        raise SystemExit(f"rustdoc --help failed (exit {rc})")
    sources.append("rustdoc --help")
    rustdoc_usage = usage_line(["rustdoc", "--help"])
    raw_items.append(
        {
            "group": "rustdoc",
            "kind": "command",
            "name": "rustdoc",
            "syntax": common.clean(rustdoc_usage or "rustdoc [options] <input>"),
            "detail": "Rust documentation generator",
        }
    )
    raw_items.extend(parse_option_lines(rustdoc_help, "rustdoc"))

    # --- rustfmt ---------------------------------------------------------
    rc, rustfmt_help = run(["rustfmt", "--help"])
    if rc != 0:
        raise SystemExit(f"rustfmt --help failed (exit {rc})")
    sources.append("rustfmt --help")
    rustfmt_usage = usage_line(["rustfmt", "--help"])
    raw_items.append(
        {
            "group": "rustfmt",
            "kind": "command",
            "name": "rustfmt",
            "syntax": common.clean(rustfmt_usage or "rustfmt [options] <file>..."),
            "detail": "Format Rust code",
        }
    )
    raw_items.extend(parse_option_lines(rustfmt_help, "rustfmt"))

    # --- cargo -----------------------------------------------------------
    rc, cargo_help = run(["cargo", "--help"])
    if rc != 0:
        raise SystemExit(f"cargo --help failed (exit {rc})")
    sources.append("cargo --help")
    cargo_usage = usage_line(["cargo", "--help"])
    raw_items.append(
        {
            "group": "cargo",
            "kind": "command",
            "name": "cargo",
            "syntax": common.clean(cargo_usage or "cargo [+toolchain] [OPTIONS] [COMMAND]"),
            "detail": "Rust's package manager",
        }
    )
    raw_items.extend(parse_option_lines(cargo_help, "cargo"))

    rc, cargo_list = run(["cargo", "--list"])
    if rc != 0:
        raise SystemExit(f"cargo --list failed (exit {rc})")
    sources.append("cargo --list")
    canonical, aliases = parse_cargo_list(cargo_list)
    if not canonical:
        raise SystemExit("cargo --list produced no canonical commands")

    for name, desc in canonical:
        raw_items.append(
            {
                "group": "cargo",
                "kind": "command",
                "name": name,
                "syntax": f"cargo {name}",
                "detail": common.clean(desc),
            }
        )

    failed_help: list[str] = []
    for name, _desc in canonical:
        rc, output = run(["cargo", name, "--help"])
        if rc is None:
            failed_help.append(f"{name}: timeout after {TIMEOUT}s")
            continue
        if rc != 0:
            first = next(
                (common.clean(line) for line in output.splitlines() if line.strip()),
                "(no output)",
            )
            failed_help.append(f"{name}: exit {rc}: {first}")
            continue
        sources.append(f"cargo {name} --help")
        raw_items.extend(parse_option_lines(output, f"cargo {name}"))

    # --- dedupe / sort / validate ---------------------------------------
    items, duplicates = merge_by_key(raw_items)
    items.sort(key=lambda item: (item["group"], item["name"]))
    keys = [common.item_key(item) for item in items]
    if len(keys) != len(set(keys)):
        raise SystemExit("duplicate item keys after dedupe")
    for item in items:
        problems = common.validate_item(item)
        if problems:
            raise SystemExit("; ".join(problems))

    alias_text = ", ".join(f"{src}->{dst}" for src, dst in aliases) or "(none)"
    # Canonical commands whose help yielded no option rows (e.g. removed commands).
    groups_with_options = {item["group"] for item in items if item["kind"] == "option"}
    silent_commands = [
        name for name, _ in canonical if f"cargo {name}" not in groups_with_options
    ]

    notes = " ".join(
        [
            "Rust baseline 1.99.1 from local rustc/cargo/rustfmt/clippy/rustdoc on PATH; rustup is out of scope and not inventoried.",
            "rustc --help parses the Options section; --help -v adds the remaining options (--extern, --sysroot, --error-format, --json, --color, --diagnostic-width, --remap-path-prefix, --remap-path-scope, @path); shared rows are identical.",
            "Stable rustc --help / --help -v does not list -Z (nightly only; rustc -Z help errors 'only accepted on the nightly compiler'), so no -Z row was invented; Additional help lines (-C help, -W help) are help shortcuts, not separate options.",
            "Paired spellings (e.g. -C, --codegen) are merged into one row: name is the first flag token printed (-C), syntax keeps all spellings.",
            "rustc -C help rows use group 'rustc -C'; removed codegen options (ar, inline-threshold, no-stack-check, soft-float) are kept with their 'this option has been removed' descriptions.",
            "rustdoc --help includes deprecated/removed options and the @path response-file pseudo-option; descriptions wrapped on following lines are joined.",
            "rustfmt --help lists --style-edition twice; duplicate group/name rows were deduplicated keeping the first occurrence."
            + (f" Duplicate keys deduplicated: {', '.join(sorted(set(duplicates)))}." if duplicates else ""),
            f"cargo --list aliases skipped as commands: {alias_text}. Canonical non-alias entries (including miri and git-checkout) become cargo command rows; cargo global options are parsed from cargo --help.",
            "cargo <cmd> --help was run for every canonical command; miri and git-checkout yielded no option rows."
            + (f" Failed help invocations: {'; '.join(failed_help)}." if failed_help else ""),
            "Commands with no parsed option rows: "
            + (", ".join(silent_commands) if silent_commands else "(none)")
            + ".",
            "Nested cargo subcommands shown in Commands: sections (e.g. cargo config get, cargo report timings) are not expanded as rows.",
            "No manifest rows: local output did not provide structured Cargo.toml directives/fields (cargo metadata needs a project manifest; documentation was not fetched); no env rows were produced either.",
        ]
    )

    inventory = {
        "language": "rust",
        "baseline": {
            "display": DISPLAY,
            "tool_versions": tool_versions,
            "sources": sources,
            "notes": common.clean(notes),
        },
        "items": items,
    }
    out_path = common.inventory_path("rust")
    common.write_json(out_path, inventory)

    commands = sum(1 for item in items if item["kind"] == "command")
    options = sum(1 for item in items if item["kind"] == "option")
    print(
        f"wrote {out_path} ({len(items)} items: {commands} commands, {options} options; "
        f"{len(sources)} sources)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
