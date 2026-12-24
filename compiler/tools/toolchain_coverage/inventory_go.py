#!/usr/bin/env python3
"""Build ``data/go_inventory.json`` from the local Go toolchain help output.

Usage (stdlib only, Python 3, isolated mode):
    python -I compiler/tools/toolchain_coverage/inventory_go.py

Coverage extracted from real local ``go`` output (Go 1.27.5, windows/amd64):
  * top-level commands and additional help topics from ``go help``;
  * per-command options from ``go help <command>``: structured flag lists,
    usage-line bracket flags and prose flag definitions; ``go help testflag``
    is merged into the ``go test`` group (duplicates keep the richer detail);
  * environment variables from ``go help environment`` headings, cross-checked
    against the names reported by ``go env``;
  * ``go.mod`` / ``go.work`` directives.  ``go help go.mod`` only points at the
    online reference in this Go release, so directives come from the ``GoMod``
    struct and editing-flag prose in ``go help mod edit`` (and ``GoWork`` /
    ``go help work`` + ``go help work edit`` for workspaces).

All detail strings are whitespace-collapsed local help text.  Output is sorted
by ``(group, name)`` and written as deterministic UTF-8 JSON with LF endings.
"""

from __future__ import annotations

import pathlib
import re
import subprocess
import sys
from collections import Counter

if __package__ in (None, ""):
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common

TIMEOUT_SECONDS = 60

FLAG_NAME_RE = re.compile(r"^(-[A-Za-z][A-Za-z0-9_-]*)")
FLAG_HEAD_RE = re.compile(r"^-[A-Za-z][A-Za-z0-9_-]*(?:=[^\s]*)?(?:\s+.+)?$")
FLAG_BODY = r"-[A-Za-z][A-Za-z0-9_-]*(?:=[A-Za-z0-9_./@:+~-]+)?"
FLAG_SEP = r"(?:\s*,\s*(?:and\s+)?|\s+and\s+)"
FLAG_LIST = FLAG_BODY + r"(?:" + FLAG_SEP + FLAG_BODY + r")+"


def run_go(*args: str) -> str:
    """Run the local ``go`` command and return stdout as UTF-8 text."""
    try:
        proc = subprocess.run(
            ["go", *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=TIMEOUT_SECONDS,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise SystemExit(f"cannot run go {' '.join(args)}: {exc}")
    if proc.returncode != 0:
        stderr = common.clean(proc.stderr)
        raise SystemExit(f"go {' '.join(args)} failed ({proc.returncode}): {stderr}")
    return proc.stdout


# ---------------------------------------------------------------------------
# `go help` index: commands and help topics


def parse_index_section(text: str, heading: str) -> list[tuple[str, str]]:
    lines = text.splitlines()
    start = None
    for idx, line in enumerate(lines):
        if line.strip() == heading:
            start = idx + 1
            break
    if start is None:
        raise SystemExit(f"go help: missing section {heading!r}")
    i = start
    while i < len(lines) and not lines[i].strip():
        i += 1
    entries: list[tuple[str, str]] = []
    while i < len(lines):
        raw = lines[i]
        if not raw.strip() or not raw.startswith("\t"):
            break
        parts = raw.strip().split(None, 1)
        if len(parts) != 2:
            raise SystemExit(f"go help: bad {heading!r} entry: {raw!r}")
        entries.append((parts[0], common.clean(parts[1])))
        i += 1
    if not entries:
        raise SystemExit(f"go help: empty section {heading!r}")
    return entries


# ---------------------------------------------------------------------------
# Per-command flag extraction


def indent_width(line: str) -> int:
    width = 0
    for ch in line:
        if ch == "\t":
            width = (width // 8 + 1) * 8
        elif ch == " ":
            width += 1
        else:
            break
    return width


def parse_structured_flags(text: str) -> list[tuple[str, str, str]]:
    """Parse tab/space indented flag-definition blocks.

    Handles both ``\\t-flag [arg]`` + ``\\t\\t description`` blocks (build,
    testflag, doc, generate, test) and two-space heading blocks followed by a
    tab-indented description (fix, vet).
    """
    lines = text.splitlines()
    n = len(lines)

    def is_heading(i: int) -> bool:
        stripped = lines[i].strip()
        if not stripped.startswith("-") or not FLAG_HEAD_RE.match(stripped):
            return False
        if i + 1 >= n or not lines[i + 1].strip():
            return False
        return indent_width(lines[i + 1]) > indent_width(lines[i])

    out: list[tuple[str, str, str]] = []
    i = 0
    while i < n:
        if is_heading(i):
            heading = lines[i].strip()
            name_match = FLAG_NAME_RE.match(heading)
            if not name_match:
                raise SystemExit(f"bad flag heading: {heading!r}")
            name = name_match.group(1)
            desc: list[str] = []
            j = i + 1
            while j < n:
                if not lines[j].strip() or is_heading(j):
                    break
                if indent_width(lines[j]) <= indent_width(lines[i]):
                    break
                desc.append(lines[j].strip())
                j += 1
            out.append((name, common.clean(heading), common.clean(" ".join(desc))))
            i = j
        else:
            i += 1
    return out


def parse_usage_flags(text: str) -> list[tuple[str, str]]:
    """Extract bracketed flags such as ``[-o output]`` from the usage line."""
    for line in text.splitlines():
        if line.startswith("usage:"):
            out: list[tuple[str, str]] = []
            for match in re.finditer(r"\[([^\]]*)\]", line):
                content = common.clean(match.group(1))
                if not content.startswith("-"):
                    continue
                name_match = FLAG_NAME_RE.match(content)
                if name_match:
                    out.append((name_match.group(1), content))
            return out
    return []


def paragraphs(text: str) -> list[str]:
    blocks: list[str] = []
    current: list[str] = []
    for line in text.splitlines():
        if line.strip():
            current.append(line.strip())
        elif current:
            blocks.append(common.clean(" ".join(current)))
            current = []
    if current:
        blocks.append(common.clean(" ".join(current)))
    return blocks


SENTENCE_SPLIT_RE = re.compile(r"(?<=[.!?])\s+(?=[A-Z0-9\"'(\[])")


def sentences(paragraph: str) -> list[str]:
    return [part for part in SENTENCE_SPLIT_RE.split(paragraph) if part.strip()]


SINGLE_FLAG_RE = re.compile(
    r"(?<![A-Za-z0-9_-])(?:The|the)\s+(" + FLAG_BODY + r")\s+(?:build\s+)?flags?\b"
)
THE_LIST_FLAG_RE = re.compile(
    r"(?<![A-Za-z0-9_-])(?:The|the)\s+(" + FLAG_LIST + r")\s+(?:build\s+)?flags?\b"
)
SUCH_AS_FLAG_RE = re.compile(
    r"(?<![A-Za-z0-9_-])(?:such as|including)\s+("
    + FLAG_BODY
    + r"(?:"
    + FLAG_SEP
    + FLAG_BODY
    + r")*)"
)

LEADING_SINGLE_WORDS = {"", "If", "When", "With"}


def parse_prose_flags(text: str) -> list[tuple[str, str, str, int]]:
    """Extract prose flag definitions.

    Returns ``(name, displayed_token, detail, priority)`` where higher
    priority means a more authoritative definition sentence.  A sentence
    starting with "The -x flag" (or "If the -x flag") has priority 3, other
    "the -x flag" mentions have priority 2, and list mentions ("the -x, -y
    flags", "such as ...", "including ...") have priority 1.
    """
    candidates: list[tuple[str, str, str, int]] = []
    for paragraph in paragraphs(text):
        parts = sentences(paragraph)
        per_sentence: list[tuple[list[tuple[str, str, int, int]], list[tuple[str, str]]]] = []
        for sentence in parts:
            singles: list[tuple[str, str, int, int]] = []
            for match in SINGLE_FLAG_RE.finditer(sentence):
                token = match.group(1)
                name_match = FLAG_NAME_RE.match(token)
                if not name_match:
                    continue
                prefix = sentence[: match.start()].strip()
                priority = 3 if prefix in LEADING_SINGLE_WORDS else 2
                singles.append((name_match.group(1), token, match.start(), priority))
            lists: list[tuple[str, str]] = []
            for match in THE_LIST_FLAG_RE.finditer(sentence):
                for token in re.findall(FLAG_BODY, match.group(1)):
                    lists.append((FLAG_NAME_RE.match(token).group(1), token))
            for match in SUCH_AS_FLAG_RE.finditer(sentence):
                for token in re.findall(FLAG_BODY, match.group(1)):
                    token = token.rstrip(".,;:")
                    name_match = FLAG_NAME_RE.match(token)
                    if name_match:
                        lists.append((name_match.group(1), token))
            per_sentence.append((singles, lists))
        for idx, (singles, lists) in enumerate(per_sentence):
            sentence = parts[idx]
            for name, token, _pos, priority in singles:
                end = idx + 1
                while end < len(parts):
                    # Stop when a later sentence defines a different flag.
                    if any(n2 != name for n2, _t2, _p2, _pr2 in per_sentence[end][0]):
                        break
                    end += 1
                detail = common.clean(" ".join(parts[idx:end]))
                candidates.append((name, token, detail, priority))
            for name, token in lists:
                candidates.append((name, token, common.clean(sentence), 1))
    return candidates


def collect_option_flags(cmd: str) -> list[tuple[str, str, str]]:
    text = run_go("help", cmd)
    structured = parse_structured_flags(text)
    usage = parse_usage_flags(text)
    prose = parse_prose_flags(text)
    if cmd == "test":
        testflag_text = run_go("help", "testflag")
        structured.extend(parse_structured_flags(testflag_text))
        prose.extend(parse_prose_flags(testflag_text))

    records: dict[str, dict[str, list]] = {}

    def record(name: str) -> dict[str, list]:
        return records.setdefault(name, {"structured": [], "usage": [], "prose": []})

    for name, syntax, detail in structured:
        record(name)["structured"].append((syntax, detail))
    for name, syntax in usage:
        record(name)["usage"].append(syntax)
    for name, token, detail, priority in prose:
        record(name)["prose"].append((priority, token, detail))

    result: list[tuple[str, str, str]] = []
    for name, rec in records.items():
        structured_entries = rec["structured"]
        usage_entries = rec["usage"]
        prose_entries = rec["prose"]
        if structured_entries:
            best_syntax, best_detail = max(structured_entries, key=lambda item: len(item[1]))
        elif usage_entries:
            best_syntax = usage_entries[0]
            best_detail = ""
        else:
            best_syntax, best_detail = "", ""
        if prose_entries:
            best_prose = max(prose_entries, key=lambda item: (item[0], len(item[2])))
            if not structured_entries:
                best_detail = best_prose[2]
            if not best_syntax:
                best_syntax = best_prose[1]
        if not best_syntax or not best_detail:
            raise SystemExit(
                f"go help {cmd}: no syntax/detail for flag {name} "
                f"(syntax={best_syntax!r}, detail={len(best_detail)} chars)"
            )
        result.append((name, common.clean(best_syntax), common.clean(best_detail)))
    return result


# ---------------------------------------------------------------------------
# Environment variables


ENV_HEADING_RE = re.compile(r"^[A-Z][A-Z0-9_]*(?:\s*,\s*[A-Z][A-Z0-9_]*)*$")


def parse_environment_help(text: str) -> dict[str, str]:
    lines = text.splitlines()
    out: dict[str, str] = {}
    i = 0
    while i < len(lines):
        line = lines[i]
        if line.startswith("\t") and not line.startswith("\t\t"):
            heading = line.strip()
            if ENV_HEADING_RE.match(heading):
                names = [part.strip() for part in heading.split(",")]
                desc: list[str] = []
                j = i + 1
                while j < len(lines) and lines[j].startswith("\t\t"):
                    desc.append(lines[j].strip())
                    j += 1
                detail = common.clean(" ".join(desc))
                if not detail:
                    raise SystemExit(f"go help environment: empty description for {heading}")
                for name in names:
                    if name in out:
                        raise SystemExit(f"go help environment: duplicate variable {name}")
                    out[name] = detail
                i = j
                continue
        i += 1
    if not out:
        raise SystemExit("go help environment: no environment variables parsed")
    return out


def parse_go_env_names(text: str) -> set[str]:
    names: set[str] = set()
    for line in text.splitlines():
        match = re.match(r"^\s*(?:set\s+)?([A-Z][A-Z0-9_]*)=", line)
        if match:
            names.add(match.group(1))
    return names


# ---------------------------------------------------------------------------
# go.mod / go.work directives


def struct_fields(text: str, type_name: str) -> list[str]:
    lines = text.splitlines()
    for idx, line in enumerate(lines):
        if line.strip().startswith(f"type {type_name} struct {{"):
            fields: list[str] = []
            j = idx + 1
            while j < len(lines):
                stripped = lines[j].strip()
                if stripped == "}":
                    break
                if stripped and not stripped.startswith("//"):
                    parts = stripped.split()
                    if len(parts) >= 2:
                        fields.append(parts[0])
                j += 1
            if not fields:
                raise SystemExit(f"type {type_name}: no fields parsed")
            return fields
    raise SystemExit(f"go help output: type {type_name} struct not found")


def directive_detail_from_edit_help(text: str, directive: str) -> str | None:
    pattern = re.compile(
        r"^The\s+-" + re.escape(directive) + r"(?:=[^\s]+)?(?=\s)"
    )
    for paragraph in paragraphs(text):
        for sentence in sentences(paragraph):
            if not pattern.match(sentence):
                continue
            match = re.search(r"\bflags?\s+(.*)$", sentence)
            if match:
                return match.group(1).strip().rstrip(".")
    return None


def directive_detail_from_work_help(text: str) -> dict[str, str]:
    out: dict[str, str] = {}
    pattern = re.compile(r"^The\s+([A-Za-z][A-Za-z0-9_]*)\s+directive\s+(.*)$")
    for paragraph in paragraphs(text):
        for sentence in sentences(paragraph):
            match = pattern.match(sentence)
            if match:
                out.setdefault(match.group(1), match.group(2).strip().rstrip("."))
    return out


def collect_manifest_items() -> list[tuple[str, str, str]]:
    # go help go.mod in Go 1.27.5 is prose only; run it for the record and use
    # the GoMod JSON struct plus editing flag prose from `go help mod edit`.
    run_go("help", "go.mod")
    mod_edit = run_go("help", "mod", "edit")
    mod_fields = struct_fields(mod_edit, "GoMod")
    mod_items: list[tuple[str, str, str]] = []
    for field in mod_fields:
        directive = field.lower()
        detail = directive_detail_from_edit_help(mod_edit, directive)
        if not detail:
            raise SystemExit(f"go help mod edit: no description for go.mod directive {directive!r}")
        mod_items.append(("go.mod", directive, detail))

    work_help = run_go("help", "work")
    work_edit = run_go("help", "work", "edit")
    work_fields = struct_fields(work_edit, "GoWork")
    work_prose = directive_detail_from_work_help(work_help)
    work_items: list[tuple[str, str, str]] = []
    for field in work_fields:
        directive = field.lower()
        detail = work_prose.get(directive) or directive_detail_from_edit_help(work_edit, directive)
        if not detail:
            raise SystemExit(f"go help work: no description for go.work directive {directive!r}")
        work_items.append(("go.work", directive, detail))
    return mod_items + work_items


# ---------------------------------------------------------------------------
# Inventory assembly


def main() -> int:
    version_lines = [common.clean(line) for line in run_go("version").splitlines() if line.strip()]
    if not version_lines:
        raise SystemExit("go version produced no output")
    version_line = version_lines[0]
    prefix = "go version "
    display = version_line[len(prefix):].strip() if version_line.startswith(prefix) else version_line

    help_index = run_go("help")
    commands = parse_index_section(help_index, "The commands are:")
    topics = parse_index_section(help_index, "Additional help topics:")

    items: list[dict[str, str]] = []
    seen: set[str] = set()

    def add_item(group: str, kind: str, name: str, syntax: str, detail: str) -> None:
        item = {
            "group": common.clean(group),
            "kind": kind,
            "name": common.clean(name),
            "syntax": common.clean(syntax),
            "detail": common.clean(detail),
        }
        problems = common.validate_item(item)
        if problems:
            raise SystemExit("; ".join(problems))
        if not item["syntax"] or not item["detail"]:
            raise SystemExit(f"inventory item has empty syntax/detail: {item!r}")
        key = common.item_key(item)
        if key in seen:
            raise SystemExit(f"duplicate inventory item: {key}")
        seen.add(key)
        items.append(item)

    for name, detail in commands:
        add_item("go", "command", name, f"go {name}", detail)
    for name, detail in topics:
        add_item("go topics", "topic", name, f"go help {name}", detail)

    for name, _detail in commands:
        for flag_name, syntax, flag_detail in collect_option_flags(name):
            add_item(f"go {name}", "option", flag_name, syntax, flag_detail)

    env_text = run_go("help", "environment")
    env_vars = parse_environment_help(env_text)
    env_names = parse_go_env_names(run_go("env"))
    for name, detail in env_vars.items():
        add_item("go env", "env", name, name, detail)

    for group, directive, detail in collect_manifest_items():
        add_item(group, "manifest", directive, directive, detail)

    items.sort(key=lambda item: (item["group"], item["name"]))

    doc_env = set(env_vars)
    extra_env = sorted(env_names - doc_env)
    missing_env = sorted(doc_env - env_names)
    extra_text = ", ".join(extra_env) if extra_env else "none"
    notes = (
        "Extracted from the local Go 1.27.5 (windows/amd64) toolchain. Commands and help "
        "topics come from `go help`; per-command options combine structured flag lists, "
        "usage-line brackets and prose flag definitions from `go help <command>`, with "
        "`go help testflag` merged into `go test` (duplicate names keep the richer "
        "description). Shared build flags referenced only as \"[build flags]\" are listed "
        "once under `go build`; commands whose own help explicitly names build flags "
        "(fix, vet, tool) keep those mentioned flags. `go help go.mod` is prose-only in "
        "Go 1.27.5 and does not enumerate directives, so go.mod directive names and "
        "descriptions come from the GoMod struct and editing-flag prose in "
        "`go help mod edit`; go.work directives come from `go help work` prose plus the "
        "GoWork struct and editing flags in `go help work edit` (Go 1.27.5 has no "
        "go.work `ignore` directive). Environment variables are the headings of "
        "`go help environment` (combined headings such as GOPRIVATE/GONOPROXY/GONOSUMDB "
        "are split), cross-checked against `go env`: `go env` reports "
        f"{len(extra_env)} extra undocumented name(s) ({extra_text}) and omits "
        f"{len(missing_env)} documented name(s) that are unset or platform-specific. "
        "Details are whitespace-collapsed local help text; no online docs were fetched."
    )

    payload = {
        "language": "go",
        "baseline": {
            "display": display,
            "tool_versions": version_lines,
            "sources": [
                "go version",
                "go help",
                "go help <cmd>",
                "go help testflag",
                "go help environment",
                "go help go.mod",
                "go help mod edit",
                "go help work",
                "go help work edit",
                "go env",
            ],
            "notes": notes,
        },
        "items": items,
    }

    out_path = common.inventory_path("go")
    common.write_json(out_path, payload)

    kind_counts = Counter(item["kind"] for item in items)
    group_counts = Counter(item["group"] for item in items)
    try:
        shown = out_path.relative_to(common.ROOT).as_posix()
    except ValueError:
        shown = out_path.as_posix()
    print(
        f"wrote {shown}: {len(items)} items "
        f"(groups={len(group_counts)}, kinds={dict(sorted(kind_counts.items()))})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
