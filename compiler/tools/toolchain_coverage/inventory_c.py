#!/usr/bin/env python3
"""Build ``data/c_inventory.json`` from the host C toolchain help output.

Baseline (fixed by audit decision):

* C compiler driver = clang 22.1.8 as exposed by ``zig cc`` on this host.
* Companion GNU binutils tools ``ar``, ``ranlib``, ``nm``, ``objdump`` and
  ``strip`` at ``C:/msys64/ucrt64/bin/<tool>.exe``.

Run with ``python -I compiler/tools/toolchain_coverage/inventory_c.py``.
Only the standard library is used; all help text is captured through
``subprocess`` with an argument list (no shell), a timeout and
``encoding="utf-8", errors="replace"``.
"""

from __future__ import annotations

import pathlib
import re
import subprocess
import sys

if __package__ in (None, "") and str(pathlib.Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common

TIMEOUT_SECONDS = 120
ZIG = "zig"
BINUTILS_DIR = pathlib.Path("C:/msys64/ucrt64/bin")
COMPANION_TOOLS = ("ar", "ranlib", "nm", "objdump", "strip")


def _exec(argv: list[str]) -> subprocess.CompletedProcess[str]:
    try:
        return subprocess.run(
            argv,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=TIMEOUT_SECONDS,
            shell=False,
        )
    except FileNotFoundError as exc:
        raise SystemExit(f"required tool not found: {argv[0]!r}") from exc
    except subprocess.TimeoutExpired as exc:
        raise SystemExit(f"timed out after {TIMEOUT_SECONDS}s: {' '.join(argv)}") from exc


def capture_help(display: str, argv_prefix: list[str]) -> tuple[str, str]:
    """Run ``<prefix> --help`` (falling back to ``-h``) and return (text, source)."""
    fallback: tuple[str, str] | None = None
    for flag in ("--help", "-h"):
        proc = _exec([*argv_prefix, flag])
        text = proc.stdout if proc.stdout.strip() else proc.stderr
        source = f"{display} {flag}"
        if proc.returncode == 0 and text.strip():
            return text, source
        if text.strip():
            fallback = (text, source)
    if fallback is not None:
        return fallback
    raise SystemExit(f"no help output from {' '.join(argv_prefix)}")


def capture_version(argv: list[str], label: str) -> list[str]:
    proc = _exec(argv)
    text = proc.stdout if proc.stdout.strip() else proc.stderr
    if proc.returncode != 0 or not text.strip():
        raise SystemExit(f"failed to get version from {label} (exit {proc.returncode})")
    return [common.clean(line) for line in text.splitlines() if line.strip()]


def _command_item(group: str, name: str, syntax: str, detail: str) -> dict[str, str]:
    return {
        "group": group,
        "kind": "command",
        "name": name,
        "syntax": common.clean(syntax),
        "detail": common.clean(detail),
    }


def _merge_detail(previous: str, detail: str) -> str:
    if not detail or detail in previous:
        return previous
    if not previous:
        return detail
    return common.clean(previous + "; " + detail)


def _dedupe_options(group: str, raw_entries: list[list[str]], name_fn) -> tuple[list[dict[str, str]], int]:
    items: list[dict[str, str]] = []
    by_name: dict[str, dict[str, str]] = {}
    duplicates = 0
    for raw_syntax, raw_detail, *rest in raw_entries:
        syntax = common.clean(raw_syntax)
        detail = common.clean(raw_detail)
        name = common.clean(name_fn(syntax))
        if not name:
            raise SystemExit(f"empty option name in {group}: syntax={syntax!r}")
        if name in by_name:
            duplicates += 1
            previous = by_name[name]
            previous["detail"] = _merge_detail(previous["detail"], detail)
            continue
        item = {
            "group": group,
            "kind": "option",
            "name": name,
            "syntax": syntax,
            "detail": detail,
        }
        by_name[name] = item
        items.append(item)
    return items, duplicates


# ---------------------------------------------------------------------------
# clang driver (`zig cc --help`)


def _clang_option_name(syntax: str) -> str:
    """Primary spelling of a clang option column entry.

    Comma-separated aliases use the first alias; placeholders attached with
    ``=`` are stripped; tokens with spaces inside ``<...>`` are handled by
    taking the first whitespace token before stripping ``=...``.
    """
    first_alias = re.split(r",\s+", syntax, maxsplit=1)[0].strip()
    tokens = first_alias.split()
    if not tokens:
        return ""
    token = tokens[0]
    if "=" in token:
        token = token.split("=", 1)[0]
    return token


def parse_clang_help(text: str) -> tuple[list[dict[str, str]], int, int]:
    lines = text.splitlines()
    header_index = None
    for index, line in enumerate(lines):
        if line.strip() == "OPTIONS:":
            header_index = index
            break
    if header_index is None:
        raise SystemExit("zig cc --help: missing OPTIONS: section")

    raw_entries: list[dict[str, str]] = []
    for line in lines[header_index + 1 :]:
        # Option lines start at 2-space indent; continuation descriptions are
        # indented to the fixed description column (or deeper).
        if line.startswith("  ") and len(line) > 2 and line[2] != " ":
            if line[2] not in "-/":
                continue
            # The help formatter puts inline descriptions at column 26; an
            # option longer than that has its description on continuation lines.
            if len(line) > 26 and line[25] == " " and line[26] != " ":
                syntax = line[2:25].strip()
                detail = line[26:].strip()
            else:
                syntax = line[2:].strip()
                detail = ""
            if syntax:
                raw_entries.append({"syntax": syntax, "detail": detail})
        elif line.startswith("   ") and line.strip():
            if raw_entries:
                raw_entries[-1]["detail"] = common.clean(
                    raw_entries[-1]["detail"] + " " + line.strip()
                )
        # Blank lines and 0-indent subheaders (for example the trailing
        # "dxc compatibility options.:" heading) are ignored; options after
        # that subheader are still part of OPTIONS: and are parsed.

    if not raw_entries:
        raise SystemExit("zig cc --help: no options parsed from OPTIONS: section")

    options: list[dict[str, str]] = []
    by_name: dict[str, dict[str, str]] = {}
    duplicates = 0
    for raw in raw_entries:
        syntax = common.clean(raw["syntax"])
        detail = common.clean(raw["detail"])
        name = common.clean(_clang_option_name(syntax))
        if not name:
            raise SystemExit(f"zig cc --help: empty option name for syntax {syntax!r}")
        if name in by_name:
            duplicates += 1
            previous = by_name[name]
            previous["detail"] = _merge_detail(previous["detail"], detail)
            continue
        item = {
            "group": "clang",
            "kind": "option",
            "name": name,
            "syntax": syntax,
            "detail": detail,
        }
        by_name[name] = item
        options.append(item)
    return options, duplicates, len(raw_entries)


# ---------------------------------------------------------------------------
# companion GNU binutils tools


def _companion_option_name(syntax: str) -> str:
    """Primary option token from a binutils option column.

    Comma-separated aliases use the first alias; combined single-dash forms
    keep the first displayed token (for example ``-g -S -d --strip-debug``
    becomes ``-g``).  Argument placeholders attached with ``=`` or ``[=...]``
    are stripped from the name and kept in ``syntax``.
    """
    first_alias = syntax.split(",", 1)[0].strip()
    tokens = first_alias.split()
    if not tokens:
        return ""
    token = tokens[0]
    if "[=" in token:
        token = token.split("[=", 1)[0]
    elif "=" in token:
        token = token.split("=", 1)[0]
    return token


def _ar_option_name(syntax: str) -> str:
    # GNU ar documents bare operation letters and bracketed modifiers
    # (for example ``d``, ``m[ab]``, ``[a]``, ``[l <text> ]``, ``@<file>``).
    if syntax.startswith("["):
        return syntax
    return _companion_option_name(syntax)


def parse_ar_help(text: str) -> list[list[str]]:
    raw: list[list[str]] = []
    for line in text.splitlines():
        if not line.startswith("  "):
            continue
        body = line.strip()
        if body.startswith("No emulation"):
            continue
        parts = re.split(r"\s+-\s+", body, maxsplit=1)
        if len(parts) != 2:
            continue
        opt, detail = parts[0].strip(), parts[1].strip()
        if opt and detail:
            raw.append([opt, detail])
    return raw


def _parse_indented_option_table(text: str, split_line) -> list[list[str]]:
    """Parse nm/strip/ranlib style two-column help blocks."""
    raw: list[list[str]] = []
    started = False
    for line in text.splitlines():
        if not line.strip():
            if started:
                break
            continue
        indent = len(line) - len(line.lstrip(" "))
        if indent == 0:
            if started:
                break
            continue
        if indent == 1:
            # Intro/header lines such as " The options are:".
            continue
        stripped = line.strip()
        if stripped.startswith("-") or stripped.startswith("@"):
            opt, detail = split_line(line, indent)
            raw.append([opt, detail])
            started = True
        elif started:
            raw[-1][1] = common.clean(raw[-1][1] + " " + stripped)
    return raw


def _split_ranlib_line(line: str, indent: int) -> tuple[str, str]:
    if len(line) > 31 and line[30] == " " and line[31] != " ":
        return line[indent:31].strip(), line[31:].strip()
    return line.strip(), ""


def _split_strip_line(line: str, indent: int) -> tuple[str, str]:
    if len(line) > 35 and line[34] == " " and line[35] != " ":
        return line[indent:35].strip(), line[35:].strip()
    return line.strip(), ""


def _split_nm_line(line: str, indent: int) -> tuple[str, str]:
    if len(line) > 25 and line[24] == " " and line[25] != " ":
        return line[indent:25].strip(), line[25:].strip()
    # A few long options (such as --without-symbol-versions) extend past the
    # fixed description column and are separated by two spaces afterwards.
    for match in re.finditer(r" {2,}", line[indent:]):
        begin = indent + match.start()
        end = indent + match.end()
        if end < len(line) and line[end] != " ":
            return line[indent:begin].strip(), line[end:].strip()
    return line.strip(), ""


def parse_ranlib_help(text: str) -> list[list[str]]:
    return _parse_indented_option_table(text, _split_ranlib_line)


def parse_strip_help(text: str) -> list[list[str]]:
    return _parse_indented_option_table(text, _split_strip_line)


def parse_nm_help(text: str) -> list[list[str]]:
    return _parse_indented_option_table(text, _split_nm_line)


def _split_objdump_line(line: str, indent: int) -> tuple[str, str, int | None]:
    stripped = line.strip()
    # Multiline option syntax (the -W/--dwarf[...] entry) has an unclosed
    # bracket on its first physical line; its continuation lines are syntax.
    if stripped.count("[") > stripped.count("]"):
        return stripped, "", None
    # The help formatter uses several description columns in its blocks.
    for column in (27, 33, 37, 31):
        if len(line) > column and line[column - 1] == " " and line[column] != " ":
            opt = line[indent:column].strip()
            if opt:
                return opt, line[column:].strip(), column
    # Long option columns separated from the description by a space run.
    for match in re.finditer(r" {2,}", line[indent:]):
        begin = indent + match.start()
        end = indent + match.end()
        if end < len(line) and line[end] != " ":
            opt = line[indent:begin].strip()
            if opt:
                return opt, line[end:].strip(), end
    # Single-space separator after an over-width option column.
    for pos in range(indent + 1, len(line) - 1):
        nxt = line[pos + 1]
        if line[pos] == " " and nxt != " " and (nxt.isupper() or nxt in "(["):
            opt = line[indent:pos].strip()
            if opt:
                return opt, line[pos + 1 :].strip(), pos + 1
    return stripped, "", None


def parse_objdump_help(text: str) -> list[list[str]]:
    raw: list[list[str]] = []
    started = False
    current_column = 27
    for line in text.splitlines():
        if not line.strip():
            continue
        indent = len(line) - len(line.lstrip(" "))
        if indent == 0:
            if started:
                # Footer ("<tool>: supported targets ..."); stop before the
                # trailing disassembler-option value lists.
                break
            continue
        if indent == 1:
            # Section headers such as " The following switches are optional:".
            continue
        stripped = line.strip()
        if stripped.startswith("-") or stripped.startswith("@"):
            opt, detail, column = _split_objdump_line(line, indent)
            if column is None:
                column = current_column
            raw.append([opt, detail])
            current_column = column
            started = True
        elif started:
            if indent < current_column:
                raw[-1][0] = common.clean(raw[-1][0] + " " + stripped)
            else:
                raw[-1][1] = common.clean(raw[-1][1] + " " + stripped)
    return raw


COMPANION_PARSERS = {
    "ar": parse_ar_help,
    "ranlib": parse_ranlib_help,
    "nm": parse_nm_help,
    "objdump": parse_objdump_help,
    "strip": parse_strip_help,
}


def build_inventory() -> dict:
    clang_help, clang_source = capture_help("zig cc", [ZIG, "cc"])
    clang_version = capture_version([ZIG, "cc", "--version"], "zig cc --version")
    zig_version = capture_version([ZIG, "version"], "zig version")

    tool_versions: list[str] = [
        line for line in clang_version if not line.startswith("InstalledDir:")
    ]
    if zig_version:
        tool_versions.append(f"zig {common.clean(' '.join(zig_version))}")

    sources: list[str] = [clang_source]
    items: list[dict[str, str]] = []
    notes: list[str] = []

    clang_options, clang_duplicates, clang_raw_count = parse_clang_help(clang_help)
    items.append(_command_item("clang", "clang", "zig cc", "(clang driver help from zig cc --help)"))
    items.extend(clang_options)
    notes.append(
        "clang: parsed the OPTIONS: section of zig cc --help "
        f"({clang_raw_count} option entries, {len(clang_options)} unique names after merging "
        f"{clang_duplicates} duplicate-name entries); includes the trailing "
        "'dxc compatibility options.:' subsection and one slash-prefixed DXC flag "
        "(/hlsl-all-resources-bound); descriptions are joined from continuation lines; "
        "duplicate names keep the first syntax and merge non-empty details."
    )

    for tool in COMPANION_TOOLS:
        path = BINUTILS_DIR / f"{tool}.exe"
        if not path.exists():
            raise SystemExit(f"required tool not found: {path}")
        help_text, source = capture_help(tool, [str(path)])
        sources.append(source)
        version_lines = capture_version([str(path), "--version"], f"{tool} --version")
        if version_lines:
            tool_versions.append(version_lines[0])

        parser = COMPANION_PARSERS[tool]
        raw_entries = parser(help_text)
        name_fn = _ar_option_name if tool == "ar" else _companion_option_name
        options, duplicates = _dedupe_options(tool, raw_entries, name_fn)
        items.append(
            _command_item(tool, tool, tool, f"(GNU {tool} help from {source})")
        )
        items.extend(options)
        if not options:
            notes.append(
                f"{tool}: help output format was not parsed for flags; only the command row is included."
            )
        elif tool == "ar":
            notes.append(
                "ar: GNU ar help uses operation/modifier notation rather than leading-dash "
                "option lines; documented commands and modifiers (d, m[ab], [a], [l <text> ], "
                "@<file>) and long options (--target, --output, --record-libdeps, --thin, "
                "--plugin) were parsed as option rows; ar help does not list --help/-h itself "
                "and the usage-only -M MRI mode was not turned into a row."
            )
        elif tool == "objdump":
            notes.append(
                "objdump: parsed the main and optional flag blocks; trailing -M disassembler "
                "option values (x86-64, i386, att, intel, ...) and -P/--private values "
                "(header, sections) are parameters rather than flags and were excluded; "
                "the --unicode=[...] entry has no description in this help output. "
                f"{len(options)} unique options parsed ({duplicates} duplicate-name entries merged)."
            )
        else:
            notes.append(
                f"{tool}: parsed {len(options)} unique options from the two-column help "
                f"({duplicates} duplicate-name entries merged); aliases keep the first displayed "
                "token as name with all spellings in syntax."
            )

    notes.append(
        "No standalone clang/gcc is on PATH; clang 22.1.8 is the driver embedded in zig cc "
        "0.17.1; companion tools are GNU binutils 2.47.20260726 at C:/msys64/ucrt64/bin. "
        "Clang driver environment variables are not listed in zig cc --help and therefore "
        "have no rows. Versions were captured from zig cc --version, zig version and "
        "<tool> --version."
    )

    items.sort(
        key=lambda item: (
            item["group"].casefold(),
            item["group"],
            item["name"].casefold(),
            item["name"],
        )
    )

    seen: set[str] = set()
    for item in items:
        problems = common.validate_item(item)
        if problems:
            raise SystemExit("invalid inventory item: " + "; ".join(problems))
        if not item["name"].strip():
            raise SystemExit(f"empty item name: {item!r}")
        key = common.item_key(item)
        if key in seen:
            raise SystemExit(f"duplicate item key: {key}")
        seen.add(key)

    baseline = {
        "display": "clang 22.1.8 (zig cc) + GNU binutils ar/ranlib/nm/objdump/strip (msys64 ucrt64)",
        "tool_versions": tool_versions,
        "sources": sources,
        "notes": " ".join(notes),
    }
    return {"language": "c", "baseline": baseline, "items": items}


def main() -> int:
    inventory = build_inventory()
    path = common.inventory_path("c")
    common.write_json(path, inventory)
    items = inventory["items"]
    by_group: dict[str, int] = {}
    by_kind: dict[str, int] = {}
    for item in items:
        by_group[item["group"]] = by_group.get(item["group"], 0) + 1
        by_kind[item["kind"]] = by_kind.get(item["kind"], 0) + 1
    group_text = ", ".join(f"{g}={n}" for g, n in sorted(by_group.items()))
    kind_text = ", ".join(f"{k}={n}" for k, n in sorted(by_kind.items()))
    print(
        f"wrote {path.relative_to(common.ROOT)}: {len(items)} items "
        f"({kind_text}; {group_text})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
