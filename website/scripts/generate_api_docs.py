#!/usr/bin/env python3
"""Generate static JSON API documentation for X language builtins & stdlib.

Parses all 455 .x files under stdlib/ (Python 3 stdlib only, deterministic output)
and writes:
  - website/public/api/data/modules.json
  - website/public/api/data/search.json
  - website/public/api/data/m/<module>.json  (builtins.json + 455 stdlib modules)
"""

from __future__ import annotations

import datetime as dt
import glob
import hashlib
import json
import os
import re
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
import upstream_docs
import zh_translations

REPO_ROOT = Path(__file__).resolve().parents[2]
STDLIB_ROOT = REPO_ROOT / "stdlib"
OUT_ROOT = REPO_ROOT / "website" / "public" / "api" / "data"
MOD_OUT = OUT_ROOT / "m"
ZH_DOCS_PATH = Path(__file__).resolve().parent / "zh_docs.json"
GITHUB_BLOB_BASE = "https://github.com/x-lang-org/x-lang/blob/research/"

KIND_CODE = {
    "function": "f",
    "record": "r",
    "choice": "c",
    "interface": "i",
    "newtype": "t",
    "alias": "t",
    "constant": "k",
    "method": "f",
}

DECL_RE = re.compile(
    r"^(?:(export)\s+)?"
    r"(?:(naked)\s+)?"
    r"(function|record|choice|interface|newtype|alias|constant)\s+"
    r"([A-Za-z_][A-Za-z0-9_]*)\b"
)
MODULE_RE = re.compile(r"^module\s+([A-Za-z_][A-Za-z0-9_.]*)")
IMPORT_RE = re.compile(r'^import\s+(?:"([^"]+)"|([A-Za-z_][A-Za-z0-9_.]*))(?:\s+as\s+([A-Za-z_][A-Za-z0-9_]*))?')

BUILTIN_ITEMS: list[dict[str, Any]] = [
    {
        "kind": "function",
        "name": "print",
        "qualified": "print",
        "sig": "function print(values: any...)",
        "doc": "Writes formatted values separated by spaces followed by a newline to stdout.",
        "line": 585,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "write_string",
        "qualified": "write_string",
        "sig": "function write_string(text: string)",
        "doc": "Writes raw string text directly to stdout without appending a newline.",
        "line": 585,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "string",
        "qualified": "string",
        "sig": "function string(value: any) -> string",
        "doc": "Converts any X value into its canonical textual representation. Also used by string interpolation \"{expr}\".",
        "line": 585,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "length",
        "qualified": "length",
        "sig": "function length(collection: any) -> integer",
        "doc": "Returns the number of elements in a list, map, or Unicode scalars in a string.",
        "line": 587,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "abs",
        "qualified": "abs",
        "sig": "function abs(x: integer | float) -> integer | float",
        "doc": "Returns the absolute value of an integer or floating-point number.",
        "line": 587,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "sqrt",
        "qualified": "sqrt",
        "sig": "function sqrt(x: float) -> float",
        "doc": "Returns the square root of a floating-point number.",
        "line": 585,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "format_fixed",
        "qualified": "format_fixed",
        "sig": "function format_fixed(value: float, precision: integer) -> string",
        "doc": "Formats a floating-point value in fixed-point decimal notation with the specified number of fractional digits.",
        "line": 585,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "parse_integer",
        "qualified": "parse_integer",
        "sig": "function parse_integer(text: string) -> integer",
        "doc": "Parses a decimal integer string into an integer value.",
        "line": 587,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "clock_seconds",
        "qualified": "clock_seconds",
        "sig": "function clock_seconds() -> float",
        "doc": "Returns a monotonic timestamp in seconds for lightweight timing and benchmarking.",
        "line": 585,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "argument_integer",
        "qualified": "argument_integer",
        "sig": "function argument_integer(index: integer, fallback: integer) -> integer",
        "doc": "Reads command-line argument at 1-based index as an integer, returning fallback if missing or omitted.",
        "line": 586,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "argument_string",
        "qualified": "argument_string",
        "sig": "function argument_string(index: integer, fallback: string) -> string",
        "doc": "Reads command-line argument at 1-based index as a string, returning fallback if missing.",
        "line": 586,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "read_stdin_all",
        "qualified": "read_stdin_all",
        "sig": "function read_stdin_all() -> string",
        "doc": "Reads all available bytes from standard input until EOF and returns them as a string.",
        "line": 587,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "new_string_builder",
        "qualified": "new_string_builder",
        "sig": "function new_string_builder() -> StringBuilder",
        "doc": "Creates a new growable mutable string buffer for efficient repeated appends.",
        "line": 586,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "exit_program",
        "qualified": "exit_program",
        "sig": "function exit_program(code: integer)",
        "doc": "Terminates the current process immediately with the given exit status code.",
        "line": 587,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "record",
        "name": "StringBuilder",
        "qualified": "StringBuilder",
        "sig": (
            "record StringBuilder {\n"
            "    function append(mutable self, value: any)\n"
            "    function append_string(mutable self, text: string)\n"
            "    function append_integer(mutable self, value: integer)\n"
            "    function append_char(mutable self, ch: character)\n"
            "    function append_byte(mutable self, byte: integer)\n"
            "    function clear(mutable self)\n"
            "    function length(self) -> integer\n"
            "    function to_string(self) -> string\n"
            "}"
        ),
        "doc": "Built-in growable string buffer type. Created via new_string_builder() or StringBuilder().",
        "line": 586,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "record",
        "name": "Channel",
        "qualified": "Channel",
        "sig": (
            "record Channel<T> {\n"
            "    // Also directional: Channel<send: T>, Channel<receive: T>\n"
            "    function send(mutable self, value: T)\n"
            "    function receive(mutable self) -> T\n"
            "}"
        ),
        "doc": "Built-in unbuffered synchronous channel. send() blocks until paired with receive(). Directional views are enforced at type-check time.",
        "line": 605,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "list.push",
        "qualified": "list.push",
        "sig": "method [T].push(mutable self, value: T)",
        "doc": "Mutating method that appends an element to the end of a list.",
        "line": 605,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "list.pop",
        "qualified": "list.pop",
        "sig": "method [T].pop(mutable self) -> T",
        "doc": "Mutating method that removes and returns the last element of a list.",
        "line": 605,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "list.clear",
        "qualified": "list.clear",
        "sig": "method [T].clear(mutable self)",
        "doc": "Mutating method that removes all elements from a list or map.",
        "line": 605,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "list.length",
        "qualified": "list.length",
        "sig": "method [T].length(self) -> integer",
        "doc": "Returns the element count of a list, map, or string.",
        "line": 605,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "map.set",
        "qualified": "map.set",
        "sig": "method {K: V}.set(mutable self, key: K, value: V)",
        "doc": "Mutating method that inserts or updates a key-value entry in a map.",
        "line": 605,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "string.length",
        "qualified": "string.length",
        "sig": "method string.length(self) -> integer",
        "doc": "Returns the number of Unicode scalar values in a string.",
        "line": 605,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "Channel.send",
        "qualified": "Channel.send",
        "sig": "method Channel<T>.send(mutable self, value: T)",
        "doc": "Sends value on the channel, blocking until a receiver pairs with it.",
        "line": 605,
        "internal": False,
        "exported": True,
    },
    {
        "kind": "function",
        "name": "Channel.receive",
        "qualified": "Channel.receive",
        "sig": "method Channel<T>.receive(mutable self) -> T",
        "doc": "Receives and returns the next value from the channel, blocking until a sender pairs with it.",
        "line": 605,
        "internal": False,
        "exported": True,
    },
]


def strip_comment_marker(line: str) -> str:
    s = line.strip()
    if s.startswith("///"):
        rest = s[3:]
    elif s.startswith("//"):
        rest = s[2:]
    else:
        return s
    return rest[1:] if rest.startswith(" ") else rest


def first_summary_sentence(doc: str, fallback: str = "") -> str:
    if not doc:
        return fallback
    for line in doc.splitlines():
        t = line.strip()
        if not t:
            continue
        # Strip common "X standard library: ..." prefix for concise cards
        m = re.match(r"^X standard library(?:\s+compatibility layer)?\s*:\s*(.+)", t)
        if m:
            t = m.group(1).strip()
        t = re.sub(r"\s*\(module\s+[A-Za-z0-9_]+\)\.?$", "", t)
        t = t.rstrip(".")
        # Keep first sentence if very long
        if len(t) > 160:
            t = t[:157].rstrip() + "..."
        return t
    return fallback


def compute_line_depths(lines: list[str]) -> list[tuple[int, bool]]:
    """Return (brace_depth_at_line_start, in_block_or_raw_string) for each line."""
    result: list[tuple[int, bool]] = []
    depth = 0
    in_block_comment = False
    in_raw_string = False

    # Stack for interpolated double-quoted strings:
    # Each entry is the brace depth of the `{` that opened the interpolation.
    interp_stack: list[int] = []

    for line in lines:
        result.append((depth, in_block_comment or in_raw_string or bool(interp_stack)))
        i = 0
        n = len(line)
        in_str = False
        in_char = False

        while i < n:
            ch = line[i]
            nxt = line[i + 1] if i + 1 < n else ""

            if in_block_comment:
                if ch == "*" and nxt == "/":
                    in_block_comment = False
                    i += 2
                    continue
                i += 1
                continue

            if in_raw_string:
                if ch == "`":
                    in_raw_string = False
                i += 1
                continue

            if in_str:
                if ch == "\\":
                    i += 2
                    continue
                if ch == "{":
                    if nxt == "{":
                        i += 2
                        continue
                    # Enter interpolation expression
                    interp_stack.append(depth)
                    depth += 1
                    in_str = False
                    i += 1
                    continue
                if ch == "}":
                    if nxt == "}":
                        i += 2
                        continue
                if ch == '"':
                    in_str = False
                i += 1
                continue

            if in_char:
                if ch == "\\":
                    i += 2
                    continue
                if ch == "'":
                    in_char = False
                i += 1
                continue

            # Normal code state
            if ch == "/" and nxt == "/":
                break
            if ch == "/" and nxt == "*":
                in_block_comment = True
                i += 2
                continue
            if ch == "`":
                in_raw_string = True
                i += 1
                continue
            if ch == '"':
                in_str = True
                i += 1
                continue
            if ch == "'":
                in_char = True
                i += 1
                continue
            if ch == "{":
                depth += 1
                i += 1
                continue
            if ch == "}":
                depth = max(0, depth - 1)
                if interp_stack and depth == interp_stack[-1]:
                    interp_stack.pop()
                    in_str = True
                i += 1
                continue
            i += 1

    return result


def clean_ws(text: str) -> str:
    return re.sub(r"[ \t]+", " ", text).strip()


def truncate_text(text: str, limit: int = 240) -> str:
    if len(text) <= limit:
        return text
    return text[: limit - 3].rstrip() + "..."


def extract_function_sig(lines: list[str], start: int) -> str:
    buf: list[str] = []
    paren = 0
    bracket = 0
    angle = 0
    for idx in range(start, min(len(lines), start + 40)):
        raw = lines[idx]
        # Strip trailing line comment outside quotes simply
        part = raw.split("//", 1)[0] if '"' not in raw and "`" not in raw else raw
        stop = False
        out_chars: list[str] = []
        in_str = False
        i = 0
        while i < len(part):
            c = part[i]
            if in_str:
                out_chars.append(c)
                if c == "\\" and i + 1 < len(part):
                    out_chars.append(part[i + 1])
                    i += 2
                    continue
                if c == '"':
                    in_str = False
                i += 1
                continue
            if c == '"':
                in_str = True
                out_chars.append(c)
            elif c == "(":
                paren += 1
                out_chars.append(c)
            elif c == ")":
                paren = max(0, paren - 1)
                out_chars.append(c)
            elif c == "[":
                bracket += 1
                out_chars.append(c)
            elif c == "]":
                bracket = max(0, bracket - 1)
                out_chars.append(c)
            elif c == "<":
                angle += 1
                out_chars.append(c)
            elif c == ">":
                if angle > 0 and (i == 0 or part[i - 1] not in ("-", "=")):
                    angle -= 1
                out_chars.append(c)
            elif c == "{" and paren == 0 and bracket == 0:
                stop = True
                break
            else:
                out_chars.append(c)
            i += 1
        chunk = clean_ws("".join(out_chars))
        if chunk:
            buf.append(chunk)
        if stop:
            break
    sig = " ".join(buf)
    sig = re.sub(r"\s*,\s*", ", ", sig)
    sig = re.sub(r"\(\s+", "(", sig)
    sig = re.sub(r"\s+\)", ")", sig)
    return sig


def extract_block_sig(
    lines: list[str], start: int, kind: str, max_lines: int = 80
) -> str:
    header_parts: list[str] = []
    body_lines: list[str] = []
    found_open = False
    depth = 0
    total_captured = 0

    for idx in range(start, min(len(lines), start + 600)):
        raw = lines[idx]
        stripped = raw.strip()
        if not found_open:
            if "{" in stripped:
                before, after = stripped.split("{", 1)
                if before.strip():
                    header_parts.append(before.strip())
                found_open = True
                depth = 1
                # Check if closed on the same line (e.g. `record Empty {}`)
                if "}" in after:
                    inner = after.split("}", 1)[0].strip()
                    hdr = clean_ws(" ".join(header_parts))
                    if not inner:
                        return f"{hdr} {{}}"
                    return f"{hdr} {{\n    {inner}\n}}"
            else:
                if stripped:
                    header_parts.append(stripped)
            continue

        # Inside block
        if depth == 1:
            if stripped == "}":
                break
            if stripped.startswith("}"):
                break
            if stripped and not stripped.startswith("//"):
                # Method inside record/interface: capture signature only
                if re.match(r"^(?:export\s+)?(?:naked\s+)?function\s+", stripped):
                    msig = extract_function_sig(lines, idx)
                    if total_captured < max_lines:
                        body_lines.append("    " + msig)
                        total_captured += 1
                else:
                    # Field or choice variant
                    item_txt = stripped.rstrip(",")
                    if "{" in item_txt:
                        item_txt = item_txt.split("{", 1)[0].strip()
                    if total_captured < max_lines:
                        body_lines.append("    " + truncate_text(clean_ws(item_txt), 180))
                        total_captured += 1

        # Update brace depth crudely outside line comments & double quotes
        code_part = raw.split("//", 1)[0]
        in_str = False
        i = 0
        while i < len(code_part):
            c = code_part[i]
            if in_str:
                if c == "\\" and i + 1 < len(code_part):
                    i += 2
                    continue
                if c == '"':
                    in_str = False
                i += 1
                continue
            if c == '"':
                in_str = True
            elif c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
                if depth <= 0:
                    break
            i += 1
        if depth <= 0:
            break

    hdr = clean_ws(" ".join(header_parts))
    if not body_lines:
        return f"{hdr} {{}}"
    if total_captured >= max_lines:
        body_lines.append("    // ... (see source for remaining entries)")
    return hdr + " {\n" + "\n".join(body_lines) + "\n}"


def extract_constant_sig(lines: list[str], start: int) -> str:
    first = lines[start].strip()
    # Remove trailing inline comment only if obviously outside quotes
    if "//" in first and '"' not in first and "`" not in first:
        first = first.split("//", 1)[0].strip()
    if "=" in first:
        # Check if balanced brackets/parens on the same line
        opens = first.count("[") + first.count("(") + first.count("{")
        closes = first.count("]") + first.count(")") + first.count("}")
        if opens > closes:
            lhs = first.split("=", 1)[0].strip()
            rhs = first.split("=", 1)[1].strip()
            sig = f"{lhs} = {rhs} ..."
            return truncate_text(sig, 200)
        return truncate_text(first, 200)
    return truncate_text(first, 200)


def extract_single_line_sig(lines: list[str], start: int) -> str:
    text = lines[start].strip()
    if "//" in text and '"' not in text and "`" not in text:
        text = text.split("//", 1)[0].strip()
    return truncate_text(text, 220)


def derive_qualified(mod_name: str, name: str, kind: str) -> str:
    if kind == "function":
        prefix = mod_name + "_"
        if name.startswith(prefix) and len(name) > len(prefix):
            return f"{mod_name}.{name[len(prefix):]}"
    if kind == "constant":
        prefix = mod_name.upper() + "_"
        if name.startswith(prefix) and len(name) > len(prefix):
            return f"{mod_name}.{name[len(prefix):]}"
    return name


def is_internal_symbol(name: str, mod_name: str) -> bool:
    low = name.lower()
    if name.startswith("_"):
        return True
    if "_internal_" in low or "_impl_" in low or "_helper_" in low:
        return True
    return False


def parse_module_file(path: Path) -> dict[str, Any]:
    rel = path.relative_to(REPO_ROOT).as_posix()
    rel_stdlib = path.relative_to(STDLIB_ROOT).as_posix()
    parts = rel_stdlib.split("/")
    layer = parts[0] if len(parts) > 1 else "core"
    category = f"{parts[0]}/{parts[1]}" if len(parts) > 2 else layer
    default_mod = path.stem

    text = path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()
    depths = compute_line_depths(lines)

    mod_name = default_mod
    module_doc_lines: list[str] = []
    seen_module_or_decl = False
    imports: list[str] = []
    pending_doc: list[str] = []
    raw_items: list[dict[str, Any]] = []
    has_any_export = False

    for idx, line in enumerate(lines):
        depth, in_special = depths[idx]
        if depth != 0 or in_special:
            continue

        stripped = line.strip()
        if not stripped:
            if not seen_module_or_decl and pending_doc and not module_doc_lines:
                module_doc_lines = list(pending_doc)
            pending_doc = []
            continue

        if stripped.startswith("//"):
            pending_doc.append(strip_comment_marker(stripped))
            continue

        mm = MODULE_RE.match(stripped)
        if mm:
            if not module_doc_lines and pending_doc:
                module_doc_lines = list(pending_doc)
            pending_doc = []
            mod_name = mm.group(1).split(".")[-1]
            seen_module_or_decl = True
            continue

        im = IMPORT_RE.match(stripped)
        if im:
            seen_module_or_decl = True
            pending_doc = []
            imp = (im.group(1) or im.group(2) or "").split("/")[-1].split(".")[-1]
            if imp and imp not in imports:
                imports.append(imp)
            continue

        dm = DECL_RE.match(stripped)
        if dm:
            seen_module_or_decl = True
            is_export = bool(dm.group(1))
            if is_export:
                has_any_export = True
            kind = dm.group(3)
            name = dm.group(4)
            doc = "\n".join(pending_doc).strip()
            pending_doc = []

            if kind == "function":
                sig = extract_function_sig(lines, idx)
            elif kind in ("record", "choice", "interface"):
                sig = extract_block_sig(lines, idx, kind)
            elif kind == "constant":
                sig = extract_constant_sig(lines, idx)
            else:
                sig = extract_single_line_sig(lines, idx)

            raw_items.append(
                {
                    "kind": kind,
                    "name": name,
                    "qualified": derive_qualified(mod_name, name, kind),
                    "sig": sig,
                    "doc": doc,
                    "line": idx + 1,
                    "internal": is_internal_symbol(name, mod_name),
                    "exported": is_export,
                }
            )
            continue

        # Any other top-level line breaks pending doc attachment
        pending_doc = []

    # Re-derive exported flag for legacy modules (no `export` keyword anywhere => all public)
    if not has_any_export:
        for it in raw_items:
            it["exported"] = True

    module_doc = "\n".join(module_doc_lines).strip()
    summary = first_summary_sentence(module_doc, f"X stdlib module {mod_name} ({category})")

    counts = {"fn": 0, "rec": 0, "ch": 0, "iface": 0, "ty": 0, "const": 0}
    for it in raw_items:
        k = it["kind"]
        if k == "function":
            counts["fn"] += 1
        elif k == "record":
            counts["rec"] += 1
        elif k == "choice":
            counts["ch"] += 1
        elif k == "interface":
            counts["iface"] += 1
        elif k in ("newtype", "alias"):
            counts["ty"] += 1
        elif k == "constant":
            counts["const"] += 1

    return {
        "name": mod_name,
        "layer": layer,
        "category": category,
        "path": rel,
        "source_url": GITHUB_BLOB_BASE + rel,
        "lines": len(lines),
        "summary": summary,
        "doc": module_doc,
        "imports": sorted(imports),
        "has_exports": has_any_export,
        "counts": counts,
        "items": raw_items,
    }


def build_builtins_module() -> dict[str, Any]:
    counts = {"fn": 0, "rec": 0, "ch": 0, "iface": 0, "ty": 0, "const": 0}
    for it in BUILTIN_ITEMS:
        if it["kind"] == "function":
            counts["fn"] += 1
        elif it["kind"] == "record":
            counts["rec"] += 1
    return {
        "name": "builtins",
        "layer": "builtin",
        "category": "builtins",
        "path": "compiler/lib/lower.ml",
        "source_url": GITHUB_BLOB_BASE + "compiler/lib/lower.ml#L584-L607",
        "lines": 0,
        "summary": "Core built-in functions, StringBuilder, Channel<T>, and built-in container methods.",
        "doc": (
            "Always available without any import statement.\n"
            "Documents the user-facing built-in functions, types, and mutating methods defined in compiler/lib/lower.ml."
        ),
        "imports": [],
        "has_exports": True,
        "counts": counts,
        "items": BUILTIN_ITEMS,
    }


def main() -> None:
    MOD_OUT.mkdir(parents=True, exist_ok=True)
    # Remove stale module JSONs
    for old in MOD_OUT.glob("*.json"):
        old.unlink()

    files = sorted(Path(p) for p in glob.glob(str(STDLIB_ROOT / "**" / "*.x"), recursive=True))
    modules_data: list[dict[str, Any]] = [build_builtins_module()]
    for f in files:
        modules_data.append(parse_module_file(f))

    # Ensure deterministic sort: builtins first, then layer/category/name
    layer_order = {"builtin": 0, "core": 1, "platform": 2, "ext": 3}
    modules_data.sort(key=lambda m: (layer_order.get(m["layer"], 9), m["category"], m["name"]))

    # Enrich stdlib items with upstream C23 / Go / Zig / Rust docs from local toolchains
    doc_sources = upstream_docs.enrich_modules(modules_data)

    # Attach Simplified Chinese module metadata and built-in docs. Upstream
    # docstrings keep their authoritative source language; built-ins and module
    # summaries are localized end to end.
    for mod in modules_data:
        summary_zh = zh_translations.MODULE_SUMMARIES_ZH.get(mod["name"])
        if summary_zh:
            mod["summary_zh"] = summary_zh
        if mod["name"] == "builtins":
            mod["doc_zh"] = zh_translations.BUILTIN_MODULE_DOC_ZH
            for it in mod["items"]:
                doc_zh = zh_translations.BUILTIN_DOCS_ZH.get(it["name"])
                if doc_zh:
                    it["doc_zh"] = doc_zh

    # Attach cached Simplified Chinese translations for every remaining module
    # and symbol docstring (see translate_zh_docs.py).
    zh_docs: dict[str, str] = {}
    if ZH_DOCS_PATH.is_file():
        zh_docs = json.loads(ZH_DOCS_PATH.read_text(encoding="utf-8"))

    def zh_for(text: str) -> str:
        if not text or not zh_docs:
            return ""
        key = hashlib.sha256(text.encode("utf-8")).hexdigest()[:16]
        return zh_docs.get(key, "")

    for mod in modules_data:
        if mod.get("doc") and not mod.get("doc_zh"):
            translated = zh_for(mod["doc"])
            if translated:
                mod["doc_zh"] = translated
        for it in mod["items"]:
            if it.get("doc") and not it.get("doc_zh"):
                translated = zh_for(it["doc"])
                if translated:
                    it["doc_zh"] = translated

    # Aggregate stats
    stats = {
        "modules": len(modules_data),
        "stdlib_modules": len(files),
        "functions": 0,
        "records": 0,
        "choices": 0,
        "interfaces": 0,
        "types": 0,
        "constants": 0,
        "documented": sum(doc_sources.values()),
        "doc_sources": doc_sources,
    }
    categories_map: dict[str, dict[str, Any]] = {}
    module_index: list[dict[str, Any]] = []
    search_modules: list[str] = []
    search_symbols: list[list[Any]] = []

    for mod_idx, mod in enumerate(modules_data):
        c = mod["counts"]
        stats["functions"] += c["fn"]
        stats["records"] += c["rec"]
        stats["choices"] += c["ch"]
        stats["interfaces"] += c["iface"]
        stats["types"] += c["ty"]
        stats["constants"] += c["const"]

        cat = mod["category"]
        if cat not in categories_map:
            categories_map[cat] = {"id": cat, "layer": mod["layer"], "count": 0}
        categories_map[cat]["count"] += 1

        module_index.append(
            {
                "name": mod["name"],
                "layer": mod["layer"],
                "category": mod["category"],
                "path": mod["path"],
                "lines": mod["lines"],
                "summary": mod["summary"],
                **(
                    {"summary_zh": mod["summary_zh"]}
                    if mod.get("summary_zh")
                    else {}
                ),
                "counts": c,
                "imports": mod["imports"],
            }
        )

        search_modules.append(mod["name"])
        for it in mod["items"]:
            search_symbols.append(
                [
                    mod_idx,
                    KIND_CODE.get(it["kind"], "f"),
                    it["name"],
                    it["line"],
                    1 if it["internal"] else 0,
                ]
            )

        out_path = MOD_OUT / f"{mod['name']}.json"
        out_path.write_text(
            json.dumps(mod, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )

    categories = list(categories_map.values())
    generated_at = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d")

    modules_json = {
        "generated_at": generated_at,
        "stats": stats,
        "categories": categories,
        "modules": module_index,
    }
    (OUT_ROOT / "modules.json").write_text(
        json.dumps(modules_json, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )

    search_json = {
        "modules": search_modules,
        "symbols": search_symbols,
    }
    (OUT_ROOT / "search.json").write_text(
        json.dumps(search_json, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )

    # Print summary
    mod_size = (OUT_ROOT / "modules.json").stat().st_size
    search_size = (OUT_ROOT / "search.json").stat().st_size
    largest = max(MOD_OUT.glob("*.json"), key=lambda p: p.stat().st_size)
    print(f"Generated {stats['modules']} modules ({stats['stdlib_modules']} stdlib + builtins)")
    print(
        f"Stats: fn={stats['functions']} rec={stats['records']} ch={stats['choices']} "
        f"iface={stats['interfaces']} ty={stats['types']} const={stats['constants']} "
        f"total_symbols={len(search_symbols)}"
    )
    print(
        f"Sizes: modules.json={mod_size/1024:.1f} KiB, "
        f"search.json={search_size/1024/1024:.2f} MiB, "
        f"largest_module={largest.name} ({largest.stat().st_size/1024/1024:.2f} MiB)"
    )


if __name__ == "__main__":
    main()
