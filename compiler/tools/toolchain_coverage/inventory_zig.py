#!/usr/bin/env python3
"""Extract the Zig 0.17.1 toolchain CLI inventory from local `zig` help output.

Usage:
    python -I compiler/tools/toolchain_coverage/inventory_zig.py

Writes ``data/zig_inventory.json`` (UTF-8, LF, deterministic).  Every row is
one command, option, environment variable or help topic evidenced by the
local tool's output; nothing is invented.  `zig cc` / `zig c++` delegate to
the clang C/C++ driver whose option surface is inventoried in the C table
(`c_inventory.json`, clang 22.1.8 from the same `zig cc --help`); they are
recorded as command rows only, with the boundary noted in `baseline.notes`.
"""

from __future__ import annotations

import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

if __package__ in (None, ""):
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common

ZIG = shutil.which("zig") or "zig"


def run(args: list[str], cwd: str | None = None, timeout: int = 25) -> tuple[int, str]:
    try:
        proc = subprocess.run(
            [ZIG] + args,
            cwd=cwd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
        )
        return proc.returncode, proc.stdout or ""
    except subprocess.TimeoutExpired:
        return -9, f"<timeout after {timeout}s>"
    except OSError as exc:
        return -1, f"<os error: {exc}>"


def parse_commands(help_text: str) -> list[tuple[str, str]]:
    commands: list[tuple[str, str]] = []
    in_commands = False
    for raw in help_text.splitlines():
        line = raw.rstrip()
        if line.strip() == "Commands:":
            in_commands = True
            continue
        if in_commands:
            if line.strip().startswith("General Options:"):
                break
            m = re.match(r"^\s{2}([a-z][a-z0-9+-]*)\s{2,}(.+)$", line)
            if m:
                commands.append((m.group(1), common.clean(m.group(2))))
    return commands


def parse_options(text: str) -> list[tuple[str, str, str]]:
    """Parse Zig-style option lines: leading `-`, two-column aligned help."""
    rows: list[tuple[str, str, str]] = []
    seen: set[str] = set()
    current: dict | None = None

    def flush() -> None:
        nonlocal current
        if current is not None:
            name = current["name"]
            if name and name not in seen:
                seen.add(name)
                rows.append((name, current["syntax"], current["detail"]))
            current = None

    for raw in text.splitlines():
        line = raw.rstrip()
        if not line.strip():
            continue
        indent = len(line) - len(line.lstrip(" "))
        stripped = line.strip()
        if indent <= 2 and not stripped.startswith("-"):
            # Section heading / usage / non-option block resets option context.
            flush()
            continue
        if indent <= 3 and stripped.startswith("-"):
            flush()
            rest = stripped
            rest_cut = 0
            # Split option spec tokens from description.  Option spec tokens may
            # include comma-separated aliases and bracketed arguments.
            head_tokens: list[str] = []
            while rest:
                m_sp = re.search(r"\s+", rest)
                if m_sp is None:
                    tok, tail = rest, ""
                else:
                    tok, tail = rest[: m_sp.start()], rest[m_sp.end() :]
                head_tokens.append(tok)
                rest = tail
                # Peek at next token: consume if it continues the spec.
                nxt = rest.split(None, 1)[0] if rest else ""
                if not nxt:
                    break
                if tok.endswith(",") and (nxt.startswith("-") or nxt.startswith("[")):
                    continue
                if nxt.startswith("["):
                    continue
                break
            if not head_tokens:
                continue
            syntax = " ".join(head_tokens)
            desc = rest.strip()
            name = head_tokens[0].rstrip(",")
            # Description column: absolute column of the remaining text.
            desc_col = indent + len(syntax) + 1
            if desc:
                # find exact column where desc starts in the original line
                pos = line.rfind(desc)
                if pos >= 0:
                    desc_col = pos
            current = {
                "name": name,
                "syntax": common.clean(syntax),
                "detail": common.clean(desc),
                "desc_col": desc_col,
            }
            continue
        if current is not None and indent >= current["desc_col"]:
            current["detail"] = common.clean(current["detail"] + " " + stripped)
            continue
        # Other indented lines (e.g. examples, table rows) are ignored.
    flush()
    return rows


def parse_env(text: str) -> list[tuple[str, str]]:
    env: list[tuple[str, str]] = []
    in_env = False
    for raw in text.splitlines():
        line = raw.rstrip()
        stripped = line.strip()
        if not in_env:
            if stripped.startswith(".env = .{"):
                in_env = True
            continue
        if stripped in ("},", "}"):
            break
        m = re.match(r"^\s*\.([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$", line)
        if m:
            env.append((m.group(1), m.group(2).rstrip(",").strip()))
    return env


def main() -> int:
    rc_ver, ver = run(["version"], timeout=15)
    version = ver.strip().splitlines()[-1].strip() if ver.strip() else "unknown"
    notes: list[str] = []
    items: list[dict] = []

    rc_help, help_text = run(["help"], timeout=20)
    if rc_help != 0:
        raise SystemExit(f"zig help failed ({rc_help}): {help_text[:200]}")
    commands = parse_commands(help_text)
    for name, detail in commands:
        items.append(
            {
                "group": "zig",
                "kind": "command",
                "name": name,
                "syntax": f"zig {name}",
                "detail": detail,
            }
        )
    # Top-level general options in `zig help`.
    general_block = help_text.split("General Options:", 1)
    if len(general_block) == 2:
        for opt_name, syntax, detail in parse_options("  " + general_block[1].lstrip()):
            items.append(
                {"group": "zig", "kind": "option", "name": opt_name, "syntax": syntax, "detail": detail}
            )

    skip_option_commands = {
        "std": "opens the standard library documentation in a browser; not probed",
        "cc": "clang C driver drop-in; its option surface is inventoried in the C table (same zig cc --help), not duplicated here",
        "c++": "clang C++ driver drop-in; outside X language scope and clang options are in the C table",
        "zen": "prints a static quotation; no command options",
    }
    for name, _detail in commands:
        if name in skip_option_commands:
            notes.append(f"zig {name}: skipped option help ({skip_option_commands[name]})")
            continue
        if name == "help":
            continue
        if name == "build":
            temp = tempfile.mkdtemp(prefix="zig_inventory_")
            try:
                rc_init, init_out = run(["init"], cwd=temp, timeout=60)
                if rc_init != 0:
                    notes.append(f"zig build: zig init failed ({rc_init}); build options not extracted")
                    continue
                rc, text = run(["build", "--help"], cwd=temp, timeout=90)
            finally:
                shutil.rmtree(temp, ignore_errors=True)
        else:
            rc, text = run([name, "--help"], timeout=25)
        if rc != 0 or not text.strip():
            notes.append(f"zig {name} --help: exit {rc}, no options parsed")
            continue
        opts = parse_options(text)
        if not opts:
            notes.append(f"zig {name} --help: no option-like lines found in output")
        for opt_name, syntax, detail in opts:
            items.append(
                {
                    "group": f"zig {name}",
                    "kind": "option",
                    "name": opt_name,
                    "syntax": syntax,
                    "detail": detail,
                }
            )
    # Environment variables from `zig env`.
    rc_env, env_text = run(["env"], timeout=20)
    if rc_env == 0:
        env_pairs = parse_env(env_text)
        for env_name, _value in env_pairs:
            items.append(
                {
                    "group": "zig env",
                    "kind": "env",
                    "name": env_name,
                    "syntax": env_name,
                    "detail": "zig env .env entry (null when unset)",
                }
            )
        notes.append(f"zig env: parsed {len(env_pairs)} .env names")
    else:
        notes.append(f"zig env failed ({rc_env})")

    # Deduplicate and validate.
    by_key: dict[str, dict] = {}
    for item in items:
        problems = common.validate_item(item)
        if problems:
            raise SystemExit(f"invalid inventory item: {problems}")
        key = common.item_key(item)
        if key in by_key:
            continue
        by_key[key] = item
    ordered = sorted(
        by_key.values(),
        key=lambda it: (it["group"].casefold(), it["group"], it["name"].casefold(), it["name"]),
    )
    inventory = {
        "language": "zig",
        "baseline": {
            "display": f"Zig {version}",
            "tool_versions": [version],
            "sources": [
                "zig help",
                "zig <command> --help",
                "zig init + zig build --help (temp dir)",
                "zig env",
            ],
            "notes": "; ".join(notes),
        },
        "items": ordered,
    }
    common.write_json(common.inventory_path("zig"), inventory)
    print(f"wrote data/zig_inventory.json: {len(ordered)} items")
    return 0


if __name__ == "__main__":
    sys.exit(main())
