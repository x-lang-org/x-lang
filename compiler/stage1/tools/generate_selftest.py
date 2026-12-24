#!/usr/bin/env python3
"""Generate the self-contained stage1 lexer selftest bundle.

Usage (from anywhere):
    python -I compiler/stage1/tools/generate_selftest.py

The stage0 compiler resolves imports only through the stdlib search path, and
stage1 sources live in compiler/stage1/src rather than stdlib.  To keep the
required zero-configuration invocation

    ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lexer_selftest.x

working, this script concatenates the declarations of src/stage1_token.x and
src/stage1_lexer.x (without their `module`/`import` lines) with the assertion
body from tests/lexer_selftest_body.x into tests/lexer_selftest.x.  The module
layout itself is verified separately with X_STDLIB=compiler/stage1/src via
tests/lexer_module_smoke.x.
"""

from __future__ import annotations

import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
STAGE1 = HERE.parent
SRC = STAGE1 / "src"
TESTS = STAGE1 / "tests"


def stripped_module(path: pathlib.Path, expected_module: str) -> str:
    text = path.read_text(encoding="utf-8")
    out: list[str] = []
    seen_module = False
    for line in text.splitlines():
        if not seen_module and line.strip() == f"module {expected_module}":
            seen_module = True
            continue
        if line.startswith("import "):
            continue
        out.append(line)
    if not seen_module:
        raise SystemExit(f"{path}: missing `module {expected_module}` line")
    return "\n".join(out).strip("\n")


def body_without_module_header(path: pathlib.Path) -> str:
    text = path.read_text(encoding="utf-8")
    lines = text.splitlines()
    out: list[str] = []
    for line in lines:
        if line.startswith("module "):
            continue
        out.append(line)
    return "\n".join(out).strip("\n")


def main() -> int:
    token = stripped_module(SRC / "stage1_token.x", "stage1_token")
    lexer = stripped_module(SRC / "stage1_lexer.x", "stage1_lexer")
    body = body_without_module_header(TESTS / "lexer_selftest_body.x")
    banner = """// X stage1 self-hosting compiler: lexer selftest (self-contained bundle)
//
// GENERATED FILE: do not edit directly.  Regenerate from
//   compiler/stage1/src/stage1_token.x
//   compiler/stage1/src/stage1_lexer.x
//   compiler/stage1/tests/lexer_selftest_body.x
// with:
//   python -I compiler/stage1/tools/generate_selftest.py
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lexer_selftest.x
//
// The bundle merges the stage1 token and lexer declarations into one module
// because the stage0 import loader only searches stdlib directories.  The
// modular layout is exercised separately by tests/lexer_module_smoke.x with
// X_STDLIB=compiler/stage1/src.

import errors
import filesystem
import floattext
import strings
import testing
"""
    parts = [
        banner,
        "\n// ---- begin bundled copy of src/stage1_token.x ----\n",
        token,
        "\n\n// ---- end bundled copy of src/stage1_token.x ----\n",
        "\n// ---- begin bundled copy of src/stage1_lexer.x ----\n",
        lexer,
        "\n\n// ---- end bundled copy of src/stage1_lexer.x ----\n",
        "\n// ---- begin selftest body (tests/lexer_selftest_body.x) ----\n",
        body,
        "\n",
    ]
    output = "".join(parts)
    output = output.replace("\r\n", "\n").replace("\r", "\n")
    if not output.endswith("\n"):
        output += "\n"
    target = TESTS / "lexer_selftest.x"
    target.write_text(output, encoding="utf-8", newline="\n")
    print(f"wrote {target} ({len(output)} chars)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
