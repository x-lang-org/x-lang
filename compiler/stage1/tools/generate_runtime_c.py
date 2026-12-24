#!/usr/bin/env python3
"""Generate compiler/stage1/src/stage1_runtime_c.x.

Usage (from anywhere):
    python -I compiler/stage1/tools/generate_runtime_c.py

The stage1 C23 codegen must emit byte-identical translation units to the
OCaml backend, including the embedded C runtime from
compiler/lib/runtime_source.ml and the Unicode tables from
compiler/lib/unicode_data.ml.  This script extracts the exact payloads of the
OCaml `{xc|...|xc}` raw string literals (everything between the delimiters,
without any newline trimming or escape processing) and writes them as X
constants:

    constant STAGE1_RUNTIME_C = ...
    constant STAGE1_UNICODE_DATA = ...

X raw string literals are delimited by backticks and cannot contain a
backtick, so the runtime payload is split at every backtick and the pieces are
concatenated with X double-quoted "`" fragments.  The Unicode payload has no
backticks and stays a single raw string.  X raw strings do not process
escapes or `{expr}` interpolation, so the payload bytes are preserved
verbatim (payloads are ASCII with LF line endings, verified below).

The generated file is UTF-8 without BOM and uses LF line endings.
"""

from __future__ import annotations

import hashlib
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
STAGE1 = HERE.parent
ROOT = STAGE1.parents[1]
LIB = ROOT / "compiler" / "lib"
TARGET = STAGE1 / "src" / "stage1_runtime_c.x"

MARKER = "let source = {xc|"
CLOSING = "|xc}"


def extract_payload(path: pathlib.Path) -> str:
    raw = path.read_bytes()
    if b"\r" in raw:
        raise SystemExit(f"{path}: unexpected CR byte (expected LF-only source)")
    text = raw.decode("utf-8")
    start = text.find(MARKER)
    if start < 0:
        raise SystemExit(f"{path}: missing `let source = {{xc|` marker")
    start += len(MARKER)
    end = text.find(CLOSING, start)
    if end < 0:
        raise SystemExit(f"{path}: missing closing `|xc}}` delimiter")
    # Ensure there is exactly one raw-string payload in the file.
    if text.find(MARKER, end) >= 0:
        raise SystemExit(f"{path}: multiple {{xc| payloads found")
    payload = text[start:end]
    if not payload.isascii():
        raise SystemExit(f"{path}: payload is not pure ASCII")
    return payload


def raw_piece(chunk: str) -> str:
    if chunk == "":
        return '""'
    return "`" + chunk + "`"


def x_string_expr(payload: str) -> str:
    chunks = payload.split("`")
    pieces: list[str] = []
    for index, chunk in enumerate(chunks):
        if index > 0:
            # A backtick cannot appear inside an X raw string; use an ordinary
            # double-quoted string containing the single backtick character.
            pieces.append('"`"')
        pieces.append(raw_piece(chunk))
    return " + ".join(pieces)


def main() -> int:
    runtime = extract_payload(LIB / "runtime_source.ml")
    unicode = extract_payload(LIB / "unicode_data.ml")

    if runtime.startswith("\n"):
        pass  # OCaml raw strings include the newline right after `{xc|`.
    runtime_pieces = runtime.count("`") + 1
    unicode_pieces = unicode.count("`") + 1

    header = """// X stage1 self-hosting compiler: embedded C23 runtime and Unicode tables
// (module stage1_runtime_c)
//
// GENERATED FILE: do not edit directly.  Regenerate with
//   python -I compiler/stage1/tools/generate_runtime_c.py
//
// STAGE1_RUNTIME_C and STAGE1_UNICODE_DATA hold the exact payloads of
// `Runtime_source.source` and `Unicode_data.source` from compiler/lib/*.ml
// (the characters between the `{xc|` and `|xc}` delimiters), so stage1 codegen
// emits byte-identical C translation units:
//   STAGE1_RUNTIME_C: @RUNTIME_LEN@ chars (@RUNTIME_PIECES@ raw-string pieces)
//   STAGE1_UNICODE_DATA: @UNICODE_LEN@ chars (@UNICODE_PIECES@ raw-string pieces)
// Payloads are ASCII with LF line endings and start with a newline because
// OCaml's raw string delimiter is followed immediately by a line break.

module stage1_runtime_c

constant STAGE1_RUNTIME_C = @RUNTIME_EXPR@

constant STAGE1_UNICODE_DATA = @UNICODE_EXPR@
"""

    body = header
    body = body.replace("@RUNTIME_LEN@", str(len(runtime)))
    body = body.replace("@RUNTIME_PIECES@", str(runtime_pieces))
    body = body.replace("@UNICODE_LEN@", str(len(unicode)))
    body = body.replace("@UNICODE_PIECES@", str(unicode_pieces))
    body = body.replace("@RUNTIME_EXPR@", x_string_expr(runtime))
    body = body.replace("@UNICODE_EXPR@", x_string_expr(unicode))
    data = body.encode("utf-8")
    if data.startswith(b"\xef\xbb\xbf"):
        raise SystemExit("internal error: BOM emitted")
    data = data.replace(b"\r\n", b"\n")
    if not data.endswith(b"\n"):
        data += b"\n"
    TARGET.write_bytes(data)

    print(
        f"wrote {TARGET} ({len(data)} bytes, "
        f"{len(body.splitlines())} lines, "
        f"runtime {len(runtime)} chars/{runtime_pieces} pieces, "
        f"unicode {len(unicode)} chars)"
    )
    print(f"runtime payload sha256: {hashlib.sha256(runtime.encode()).hexdigest()}")
    print(f"unicode payload sha256: {hashlib.sha256(unicode.encode()).hexdigest()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
