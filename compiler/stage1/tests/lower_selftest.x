// X stage1 self-hosting compiler: lowering selftest (self-contained bundle)
//
// GENERATED FILE: do not edit directly.  Regenerate from
//   compiler/stage1/src/stage1_token.x
//   compiler/stage1/src/stage1_lexer.x
//   compiler/stage1/src/stage1_layout.x
//   compiler/stage1/src/stage1_ast.x
//   compiler/stage1/src/stage1_parser.x
//   compiler/stage1/src/stage1_xir.x
//   compiler/stage1/src/stage1_stdlib_loader.x
//   compiler/stage1/src/stage1_interface_check.x
//   compiler/stage1/src/stage1_lower.x
//   compiler/stage1/tests/lower_selftest_body.x
// with:
//   python -I compiler/stage1/tools/lower_generate_selftest.py
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lower_selftest.x
//
// The bundle merges the stage1 token, lexer, layout, AST, parser, XIR,
// stdlib loader, interface checker and lowering declarations into one module
// because the stage0 import loader only searches stdlib directories.

import bytes
import errors
import filesystem
import floattext
import lists
import maps
import math
import os
import path
import strings
import testing

// ---- begin bundled copy of src/stage1_token.x ----
// X stage1 self-hosting compiler: token and fragment definitions (module stage1_token)
//
// This module defines the lexical token representation shared by the stage1
// lexer (src/lexer.x), later stage1 passes, and tests.  It mirrors the token
// kinds of compiler/lib/lexer.ml:
//   Ident, Kw, Int, Float, Char, Str (fragments), Raw, Op, Underscore,
//   Newline, Sep, Eof.
// Stage1 stores decoded values where practical (integer/float/character code,
// literal text, raw string text) and keeps interpolation source spans as
// separate fragments for the parser to scan.


// A double-quoted string literal is an ordered list of fragments.  Literal
// fragments carry decoded text (escapes resolved, {{ and }} collapsed);
// interpolation fragments carry the raw source between the braces together
// with the line/column (UTF-8 byte column, matching stage0) and scalar offset
// of the first character after the opening brace.
choice Stage1StringFragment {
    literal(text: string),
    interpolation(source: string, line: integer, column: integer, offset: integer),
}

choice Stage1TokenKind {
    keyword(name: string),
    identifier(name: string),
    integer_literal(value: integer),
    float_literal(value: float),
    character_literal(value: integer),
    string_literal(fragments: [Stage1StringFragment]),
    raw_string_literal(value: string),
    operator(text: string),
    underscore,
    newline,
    statement_separator,
    eof,
}

// Positions: line and column are 1-based; column counts UTF-8 bytes exactly
// like the OCaml lexer.  Offset is a 0-based Unicode scalar index into the
// source string (X strings are indexed by scalar).
record Stage1Token {
    kind: Stage1TokenKind,
    line: integer,
    column: integer,
    offset: integer,
}

record Stage1LexError {
    message: string,
    line: integer,
    column: integer,
    offset: integer,
}

function stage1_token_make(kind: Stage1TokenKind, line: integer, column: integer, offset: integer) -> Stage1Token {
    return Stage1Token(kind: kind, line: line, column: column, offset: offset)
}

// Short machine-readable tag for a token kind, used by tests and tooling.
function stage1_token_kind_tag(kind: Stage1TokenKind) -> string {
    when kind is {
        Stage1TokenKind.keyword(name: _) => { return "keyword" }
        Stage1TokenKind.identifier(name: _) => { return "identifier" }
        Stage1TokenKind.integer_literal(value: _) => { return "integer_literal" }
        Stage1TokenKind.float_literal(value: _) => { return "float_literal" }
        Stage1TokenKind.character_literal(value: _) => { return "character_literal" }
        Stage1TokenKind.string_literal(fragments: _) => { return "string_literal" }
        Stage1TokenKind.raw_string_literal(value: _) => { return "raw_string_literal" }
        Stage1TokenKind.operator(text: _) => { return "operator" }
        Stage1TokenKind.underscore => { return "underscore" }
        Stage1TokenKind.newline => { return "newline" }
        Stage1TokenKind.statement_separator => { return "statement_separator" }
        Stage1TokenKind.eof => { return "eof" }
    }
    return "unknown"
}

function stage1_token_kind_is_newline(kind: Stage1TokenKind) -> boolean {
    when kind is {
        Stage1TokenKind.newline => { return true }
        _ => { return false }
    }
    return false
}

function stage1_token_fragment_tag(fragment: Stage1StringFragment) -> string {
    when fragment is {
        Stage1StringFragment.literal(text: _) => { return "literal" }
        Stage1StringFragment.interpolation(source: _, line: _, column: _, offset: _) => { return "interpolation" }
    }
    return "unknown"
}

// Formats a non-negative Unicode scalar as uppercase hexadecimal with at least
// four digits (U+0041, U+03B1, U+1F600), matching Printf "%04X".
function stage1_token_hex_code(value: integer) -> string {
    let digits = "0123456789ABCDEF"
    let mutable width = 4
    if value > 65535 then {
        if value > 1048575 then {
            width = 6
        } else {
            width = 5
        }
    }
    let mutable out = new_string_builder()
    let mutable shift = (width - 1) * 4
    while shift >= 0 {
        out.append_char(digits[(value >> shift) & 15])
        shift -= 4
    }
    return out.to_string()
}

function stage1_token_describe_kind(kind: Stage1TokenKind) -> string {
    when kind is {
        Stage1TokenKind.keyword(name: k) => { return "keyword `" + k + "`" }
        Stage1TokenKind.identifier(name: n) => { return "identifier `" + n + "`" }
        Stage1TokenKind.integer_literal(value: v) => { return "integer literal `" + string(v) + "`" }
        Stage1TokenKind.float_literal(value: v) => { return "float literal `" + string(v) + "`" }
        Stage1TokenKind.character_literal(value: c) => { return "character literal U+" + stage1_token_hex_code(c) }
        Stage1TokenKind.string_literal(fragments: _) => { return "string literal" }
        Stage1TokenKind.raw_string_literal(value: _) => { return "raw string literal" }
        Stage1TokenKind.operator(text: op) => { return "`" + op + "`" }
        Stage1TokenKind.underscore => { return "`_`" }
        Stage1TokenKind.newline => { return "line break" }
        Stage1TokenKind.statement_separator => { return "statement separator" }
        Stage1TokenKind.eof => { return "end of file" }
    }
    return "unknown token"
}

function stage1_token_describe(token: Stage1Token) -> string {
    return stage1_token_describe_kind(token.kind)
}

// Trivia-capturing scan results used by the canonical formatter (xfmt).
// Offsets are 0-based Unicode scalar indices into the source string and line /
// column positions match the scanner (1-based, UTF-8 byte columns).
choice Stage1LexCommentKind {
    line_comment,
    doc_comment,
    block_comment,
}

record Stage1LexComment {
    ckind: Stage1LexCommentKind,
    ctext: string,
    line: integer,
    column: integer,
    offset: integer,
    cend_offset: integer,
    cend_line: integer,
}

record Stage1LexTokenSpan {
    ts_token: Stage1Token,
    ts_start: integer,
    ts_end: integer,
    ts_end_line: integer,
}

record Stage1LexScan {
    tokens: [Stage1Token],
    spans: [Stage1LexTokenSpan],
    comments: [Stage1LexComment],
}

// ---- end bundled copy of src/stage1_token.x ----

// ---- begin bundled copy of src/stage1_lexer.x ----
// X stage1 self-hosting compiler: lexer (module stage1_lexer)
//
// A from-scratch X port of the OCaml lexer in compiler/lib/lexer.ml.
// It produces the raw token stream with Newline tokens retained; the layout
// pass that classifies line breaks as statement separators belongs to the
// parser/layout layer (planned stage1_layout).
//
// Usage:
//   import stage1_lexer
//   when stage1_lexer.tokenize(source) is {
//       Result.ok(value: tokens) => { ... }
//       Result.error(problem: e) => { ... }
//   }
//
// Positions: line and column are 1-based and column counts UTF-8 bytes exactly
// like the OCaml lexer.  offset is the 0-based Unicode scalar index into the
// source string (X strings index by scalar).  Errors carry the same fields.



constant STAGE1_LEXER_KEYWORDS: [string] = [
    "module", "import", "export", "function", "record", "choice", "interface",
    "newtype", "alias", "constant", "let", "mutable", "self", "if", "then",
    "else", "when", "while", "loop", "for", "in", "break", "continue",
    "return", "type", "named", "is", "as", "where", "and", "or", "not",
    "true", "false", "none", "until", "through", "from", "concurrently",
    "wait", "any", "try", "catch", "finally", "throw", "asm", "naked",
    "naked_asm",
]

// Two-character and longer operators in stage0 longest-match order.
constant STAGE1_LEXER_LONG_OPERATORS: [string] = [
    "<<=", ">>=", "...", "..<", "..=", "=>", "->", "==", "!=", "<=", ">=",
    "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<", ">>", "&&", "||",
    "++", "--", "::", ":=", "..", "<>", "&^", "<-",
]

constant STAGE1_LEXER_SINGLE_OPERATORS = "+-*/%<>=&|^~.,:;()[]{{}}"

record Stage1LexerScanner {
    source: string,
    total: integer,
    index: integer,
    line: integer,
    column: integer,
}

function stage1_lexer_scanner(source: string) -> Stage1LexerScanner {
    return Stage1LexerScanner(source: source, total: source.length(), index: 0, line: 1, column: 1)
}

function stage1_lexer_fail_at(line: integer, column: integer, offset: integer, message: string) {
    throw Stage1LexError(message: message, line: line, column: column, offset: offset)
}

function stage1_lexer_fail(sc: Stage1LexerScanner, message: string) {
    throw Stage1LexError(message: message, line: sc.line, column: sc.column, offset: sc.index)
}

// ---------------------------------------------------------------- positions

function stage1_lexer_code_at(sc: Stage1LexerScanner, at: integer) -> integer {
    if at < 0 or at >= sc.total then {
        return -1
    }
    return sc.source[at] as integer
}

function stage1_lexer_utf8_width(code: integer) -> integer {
    if code < 128 then {
        return 1
    }
    if code < 2048 then {
        return 2
    }
    if code < 65536 then {
        return 3
    }
    return 4
}

// Advances one Unicode scalar.  Line/column updates follow compiler/lib/lexer.ml
// advance_byte: '\n' starts a new line, a lone '\r' starts a new line, and a
// CRLF pair counts '\r' as a column step and '\n' as the line break.  Columns
// count UTF-8 bytes so non-ASCII scalars advance column by their byte width.
function stage1_lexer_advance(mutable sc: Stage1LexerScanner) {
    if sc.index >= sc.total then {
        return
    }
    let code = sc.source[sc.index] as integer
    sc.index += 1
    if code == 10 then {
        sc.line += 1
        sc.column = 1
    } else if code == 13 then {
        if sc.index < sc.total and (sc.source[sc.index] as integer) == 10 then {
            sc.column += 1
        } else {
            sc.line += 1
            sc.column = 1
        }
    } else {
        sc.column += stage1_lexer_utf8_width(code)
    }
}

function stage1_lexer_advance_n(mutable sc: Stage1LexerScanner, count: integer) {
    let mutable k = 0
    while k < count {
        stage1_lexer_advance(sc)
        k += 1
    }
}

function stage1_lexer_advance_newline(mutable sc: Stage1LexerScanner) {
    let first = sc.source[sc.index] as integer
    stage1_lexer_advance(sc)
    if first == 13 and sc.index < sc.total and (sc.source[sc.index] as integer) == 10 then {
        stage1_lexer_advance(sc)
    }
}

// ---------------------------------------------------------------- character classes

function stage1_lexer_is_digit_code(code: integer) -> boolean {
    return code >= 48 and code <= 57
}

function stage1_lexer_is_ascii_letter_code(code: integer) -> boolean {
    return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
}

function stage1_lexer_is_hex_code(code: integer) -> boolean {
    return stage1_lexer_is_digit_code(code) or (code >= 97 and code <= 102) or (code >= 65 and code <= 70)
}

function stage1_lexer_hex_value(code: integer) -> integer {
    if code >= 48 and code <= 57 then {
        return code - 48
    }
    if code >= 97 and code <= 102 then {
        return code - 97 + 10
    }
    return code - 65 + 10
}

// Mathematical symbol policy of the X notation (compiler/lib/lexer.ml
// is_math_symbol): these scalars are reserved and never identifier characters.
function stage1_lexer_is_math_symbol_code(code: integer) -> boolean {
    return (code >= 0x2190 and code <= 0x22FF) or (code >= 0x2A00 and code <= 0x2AFF) or code == 0x2200 or code == 0x2203 or code == 0x2208 or code == 0x2209 or code == 0x2260 or code == 0x2264 or code == 0x2265 or code == 0x00AC or code == 0x00B1 or code == 0x00D7 or code == 0x00F7
}

function stage1_lexer_math_hint(code: integer) -> string {
    if code == 0x2260 then { return "`!=`" }
    if code == 0x2264 then { return "`<=`" }
    if code == 0x2265 then { return "`>=`" }
    if code == 0x2208 then { return "`in`" }
    if code == 0x00AC then { return "`not`" }
    if code == 0x2200 or code == 0x2203 then { return "plain `for`/`when` code" }
    return "ASCII operators or English words"
}

// Identifier rules follow compiler/lib/lexer.ml ident_start_cp/ident_continue_cp:
// ASCII letters, '_' and any non-ASCII scalar except mathematical symbols.
function stage1_lexer_is_ident_start_code(code: integer) -> boolean {
    if stage1_lexer_is_ascii_letter_code(code) or code == 95 then {
        return true
    }
    if code <= 127 then {
        return false
    }
    return not stage1_lexer_is_math_symbol_code(code)
}

function stage1_lexer_is_ident_continue_code(code: integer) -> boolean {
    if stage1_lexer_is_digit_code(code) then {
        return true
    }
    return stage1_lexer_is_ident_start_code(code)
}

function stage1_lexer_is_keyword(word: string) -> boolean {
    let words = STAGE1_LEXER_KEYWORDS
    let mutable i = 0
    while i < words.length() {
        if words[i] == word then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lexer_matches_at(sc: Stage1LexerScanner, offset: integer, text: string) -> boolean {
    let length = text.length()
    if offset < 0 or offset + length > sc.total then {
        return false
    }
    let mutable i = 0
    while i < length {
        if sc.source[offset + i] != text[i] then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_lexer_in_char_set(chars: string, code: integer) -> boolean {
    let mutable i = 0
    while i < chars.length() {
        if (chars[i] as integer) == code then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lexer_strip_underscores(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch != '_' then {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- numbers

function stage1_lexer_digit_valid(radix: integer, code: integer) -> boolean {
    if code < 0 then {
        return false
    }
    if radix == 16 then {
        return stage1_lexer_is_hex_code(code)
    }
    if radix == 10 then {
        return stage1_lexer_is_digit_code(code)
    }
    if radix == 8 then {
        return code >= 48 and code <= 55
    }
    if radix == 2 then {
        return code == 48 or code == 49
    }
    return false
}

// Scans a digit run with single underscores allowed strictly between digits.
// Returns the number of digits and advances sc past the run.
function stage1_lexer_scan_digit_run(mutable sc: Stage1LexerScanner, radix: integer) -> integer {
    let mutable count = 0
    let mutable previous_digit = false
    let mutable scanning = true
    while scanning {
        if sc.index >= sc.total then {
            scanning = false
        } else {
            let code = sc.source[sc.index] as integer
            let valid = stage1_lexer_digit_valid(radix, code)
            if valid then {
                count += 1
                previous_digit = true
                stage1_lexer_advance(sc)
            } else if code == 95 then {
                let next_code = stage1_lexer_code_at(sc, sc.index + 1)
                if not previous_digit or not stage1_lexer_digit_valid(radix, next_code) then {
                    stage1_lexer_fail(sc, "an underscore in a number must sit between two digits")
                }
                previous_digit = false
                stage1_lexer_advance(sc)
            } else {
                scanning = false
            }
        }
    }
    return count
}

function stage1_lexer_radix_bits(radix: integer) -> integer {
    if radix == 16 then {
        return 4
    }
    if radix == 8 then {
        return 3
    }
    return 1
}

// Parses digits in radix 10 (strictly <= INT64_MAX) or radix 16/8/2 (wraps at
// 64 bits like OCaml Int64.of_string; more than 64 significant bits error).
function stage1_lexer_parse_radix_value(clean: string, radix: integer) -> Result<integer, boolean> {
    let length = clean.length()
    let mutable i = 0
    if radix == 10 then {
        let mutable acc = 0
        while i < length {
            let digit = (clean[i] as integer) - 48
            if acc > (9223372036854775807 - digit) / 10 then {
                return Result.error(problem: true)
            }
            acc = acc * 10 + digit
            i += 1
        }
        return Result.ok(value: acc)
    }
    let bits = stage1_lexer_radix_bits(radix)
    let mutable acc = 0
    let mutable significant = false
    let mutable bit_total = 0
    while i < length {
        let digit = stage1_lexer_hex_value(clean[i] as integer)
        if significant then {
            bit_total += bits
            acc = (acc << bits) | digit
        } else if digit != 0 then {
            significant = true
            let mutable d = digit
            let mutable count = 0
            while d > 0 {
                d = d >> 1
                count += 1
            }
            bit_total = count
            acc = digit
        }
        if bit_total > 64 then {
            return Result.error(problem: true)
        }
        i += 1
    }
    return Result.ok(value: acc)
}

// Computes the decimal exponent of the leading significant digit for a cleaned
// float literal (used only to distinguish overflow to infinity from underflow
// to zero when floattext reports out-of-range, matching OCaml float_of_string).
function stage1_lexer_leading_decimal_exponent(clean: string) -> integer {
    let length = clean.length()
    let mutable i = 0
    if i < length and ((clean[i] as integer) == 43 or (clean[i] as integer) == 45) then {
        i += 1
    }
    let mutable int_digits = 0
    let mutable total_digits = 0
    let mutable first_nonzero = -1
    while i < length and stage1_lexer_is_digit_code(clean[i] as integer) {
        let code = clean[i] as integer
        if first_nonzero < 0 and code != 48 then {
            first_nonzero = total_digits
        }
        total_digits += 1
        int_digits += 1
        i += 1
    }
    if i < length and (clean[i] as integer) == 46 then {
        i += 1
        while i < length and stage1_lexer_is_digit_code(clean[i] as integer) {
            let code = clean[i] as integer
            if first_nonzero < 0 and code != 48 then {
                first_nonzero = total_digits
            }
            total_digits += 1
            i += 1
        }
    }
    let mutable explicit = 0
    if i < length and ((clean[i] as integer) == 101 or (clean[i] as integer) == 69) then {
        i += 1
        let mutable negative = false
        if i < length and ((clean[i] as integer) == 43 or (clean[i] as integer) == 45) then {
            if (clean[i] as integer) == 45 then {
                negative = true
            }
            i += 1
        }
        while i < length and stage1_lexer_is_digit_code(clean[i] as integer) {
            let digit = (clean[i] as integer) - 48
            if explicit < 1000000 then {
                explicit = explicit * 10 + digit
                if explicit > 1000000 then {
                    explicit = 1000000
                }
            }
            i += 1
        }
        if negative then {
            explicit = 0 - explicit
        }
    }
    if first_nonzero < 0 then {
        return -1000000
    }
    return explicit + int_digits - first_nonzero - 1
}

function stage1_lexer_parse_float_text(clean: string) -> Result<float, boolean> {
    let parsed = floattext.parse(clean)
    let (status, value) = parsed
    if status == 0 then {
        return Result.ok(value: value)
    }
    if status == 1 then {
        return Result.error(problem: true)
    }
    let leading = stage1_lexer_leading_decimal_exponent(clean)
    if leading >= 308 then {
        return Result.ok(value: 1.0 / 0.0)
    }
    return Result.ok(value: 0.0)
}

function stage1_lexer_scan_number(mutable sc: Stage1LexerScanner) -> Stage1Token {
    let start_line = sc.line
    let start_column = sc.column
    let start_offset = sc.index
    let c0 = stage1_lexer_code_at(sc, sc.index)
    let c1 = stage1_lexer_code_at(sc, sc.index + 1)
    if c0 == 48 and (c1 == 120 or c1 == 88 or c1 == 98 or c1 == 66 or c1 == 111 or c1 == 79) then {
        stage1_lexer_advance(sc)
        stage1_lexer_advance(sc)
        let mutable radix = 8
        if c1 == 120 or c1 == 88 then {
            radix = 16
        } else if c1 == 98 or c1 == 66 then {
            radix = 2
        }
        let digits = stage1_lexer_scan_digit_run(sc, radix)
        if digits == 0 then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "this number needs at least one digit after its base prefix")
        }
        let raw = sc.source[from start_offset until sc.index]
        let clean = stage1_lexer_strip_underscores(sc.source[from start_offset + 2 until sc.index])
        let parsed = stage1_lexer_parse_radix_value(clean, radix)
        when parsed is {
            Result.ok(value: number) => {
                return stage1_token_make(Stage1TokenKind.integer_literal(value: number),
                    start_line, start_column, start_offset)
            }
            Result.error(problem: _) => {
                stage1_lexer_fail_at(start_line, start_column, start_offset,
                    "this integer literal is too large for a 64-bit integer")
            }
        }
    }
    if c0 == 48 and stage1_lexer_is_digit_code(c1) then {
        stage1_lexer_fail_at(start_line, start_column, start_offset,
            "a decimal integer may start with 0 only when it is just 0; remove the leading zero")
    }
    stage1_lexer_scan_digit_run(sc, 10)
    let mutable is_float = false
    if sc.index < sc.total and (sc.source[sc.index] as integer) == 46 and stage1_lexer_is_digit_code(stage1_lexer_code_at(sc, sc.index + 1)) then {
        is_float = true
        stage1_lexer_advance(sc)
        stage1_lexer_scan_digit_run(sc, 10)
    }
    let next = stage1_lexer_code_at(sc, sc.index)
    if next == 101 or next == 69 then {
        let n1 = stage1_lexer_code_at(sc, sc.index + 1)
        let n2 = stage1_lexer_code_at(sc, sc.index + 2)
        if stage1_lexer_is_digit_code(n1) or ((n1 == 43 or n1 == 45) and stage1_lexer_is_digit_code(n2)) then {
            is_float = true
            stage1_lexer_advance(sc)
            let after = stage1_lexer_code_at(sc, sc.index)
            if after == 43 or after == 45 then {
                stage1_lexer_advance(sc)
            }
            stage1_lexer_scan_digit_run(sc, 10)
        }
    }
    let raw = sc.source[from start_offset until sc.index]
    let clean = stage1_lexer_strip_underscores(raw)
    if is_float then {
        let parsed = stage1_lexer_parse_float_text(clean)
        when parsed is {
            Result.ok(value: number) => {
                return stage1_token_make(Stage1TokenKind.float_literal(value: number),
                    start_line, start_column, start_offset)
            }
            Result.error(problem: _) => {
                stage1_lexer_fail_at(start_line, start_column, start_offset,
                    "this float literal is not valid")
            }
        }
    }
    let integer_result = stage1_lexer_parse_radix_value(clean, 10)
    when integer_result is {
        Result.ok(value: number) => {
            return stage1_token_make(Stage1TokenKind.integer_literal(value: number),
                start_line, start_column, start_offset)
        }
        Result.error(problem: _) => {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "this integer literal is too large for a 64-bit integer")
        }
    }
    return stage1_token_make(Stage1TokenKind.integer_literal(value: 0),
        start_line, start_column, start_offset)
}

// ---------------------------------------------------------------- escapes and literals

// Reads an escape after the backslash (sc.index points at the letter after
// '\'), appends decoded bytes/scalars to out, and returns the scalar value.
function stage1_lexer_read_escape(mutable sc: Stage1LexerScanner, mutable out: StringBuilder) -> integer {
    if sc.index >= sc.total then {
        stage1_lexer_fail(sc, "this escape sequence is incomplete")
    }
    let code = sc.source[sc.index] as integer
    if code == 110 then {
        stage1_lexer_advance(sc)
        out.append_byte(10)
        return 10
    }
    if code == 114 then {
        stage1_lexer_advance(sc)
        out.append_byte(13)
        return 13
    }
    if code == 116 then {
        stage1_lexer_advance(sc)
        out.append_byte(9)
        return 9
    }
    if code == 92 then {
        stage1_lexer_advance(sc)
        out.append_byte(92)
        return 92
    }
    if code == 34 then {
        stage1_lexer_advance(sc)
        out.append_byte(34)
        return 34
    }
    if code == 39 then {
        stage1_lexer_advance(sc)
        out.append_byte(39)
        return 39
    }
    if code == 48 then {
        stage1_lexer_advance(sc)
        out.append_byte(0)
        return 0
    }
    if code == 97 then {
        stage1_lexer_advance(sc)
        out.append_byte(7)
        return 7
    }
    if code == 98 then {
        stage1_lexer_advance(sc)
        out.append_byte(8)
        return 8
    }
    if code == 102 then {
        stage1_lexer_advance(sc)
        out.append_byte(12)
        return 12
    }
    if code == 118 then {
        stage1_lexer_advance(sc)
        out.append_byte(11)
        return 11
    }
    if code == 120 then {
        stage1_lexer_advance(sc)
        let h1 = stage1_lexer_code_at(sc, sc.index)
        let h2 = stage1_lexer_code_at(sc, sc.index + 1)
        if not (stage1_lexer_is_hex_code(h1) and stage1_lexer_is_hex_code(h2)) then {
            stage1_lexer_fail(sc, "`\\x` needs exactly two hexadecimal digits, like `\\x41`")
        }
        let value = stage1_lexer_hex_value(h1) * 16 + stage1_lexer_hex_value(h2)
        stage1_lexer_advance(sc)
        stage1_lexer_advance(sc)
        out.append_byte(value)
        return value
    }
    if code == 117 or code == 85 then {
        let mutable digits = 4
        if code == 85 then {
            digits = 8
        }
        let letter = code
        stage1_lexer_advance(sc)
        let mutable cp = 0
        let mutable k = 0
        while k < digits {
            let ch = stage1_lexer_code_at(sc, sc.index)
            if not stage1_lexer_is_hex_code(ch) then {
                let name = letter as character
                stage1_lexer_fail(sc,
                    "`\\" + string(name) + "` needs exactly " + string(digits) + " hexadecimal digits")
            }
            cp = cp * 16 + stage1_lexer_hex_value(ch)
            stage1_lexer_advance(sc)
            k += 1
        }
        if cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF) then {
            stage1_lexer_fail(sc, "this Unicode escape is not a valid Unicode scalar value")
        }
        out.append_char(cp as character)
        return cp
    }
    stage1_lexer_fail(sc,
        "`\\" + string(code as character)
        + "` is not an escape sequence; use one of \\n \\r \\t \\\\ \\\" \\' \\0 \\xHH \\uHHHH \\UHHHHHHHH")
    return 0
}

function stage1_lexer_scan_string(mutable sc: Stage1LexerScanner) -> Stage1Token {
    let start_line = sc.line
    let start_column = sc.column
    let start_offset = sc.index
    stage1_lexer_advance(sc)
    let mutable fragments: [Stage1StringFragment] = []
    let mutable buffer = new_string_builder()
    let mutable scanning = true
    while scanning {
        if sc.index >= sc.total then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "this string literal is not closed; add a closing `\"`")
        }
        let code = sc.source[sc.index] as integer
        if code == 34 then {
            if buffer.length() > 0 then {
                fragments.push(Stage1StringFragment.literal(text: buffer.to_string()))
                buffer.clear()
            }
            stage1_lexer_advance(sc)
            scanning = false
        } else if code == 10 or code == 13 then {
            stage1_lexer_fail(sc, "a string literal cannot cross a line; close it before the line break")
        } else if code == 92 then {
            stage1_lexer_advance(sc)
            stage1_lexer_read_escape(sc, buffer)
        } else if code == 123 then {
            let next = stage1_lexer_code_at(sc, sc.index + 1)
            if next == 123 then {
                stage1_lexer_advance(sc)
                stage1_lexer_advance(sc)
                buffer.append_char('{')
            } else {
                stage1_lexer_advance(sc)
                if buffer.length() > 0 then {
                    fragments.push(Stage1StringFragment.literal(text: buffer.to_string()))
                    buffer.clear()
                }
                let expr_line = sc.line
                let expr_column = sc.column
                let expr_offset = sc.index
                stage1_lexer_skip_braced_expr(sc)
                let close_offset = sc.index - 1
                let sub = sc.source[from expr_offset until close_offset]
                fragments.push(Stage1StringFragment.interpolation(
                    source: sub, line: expr_line, column: expr_column, offset: expr_offset))
            }
        } else if code == 125 then {
            let next = stage1_lexer_code_at(sc, sc.index + 1)
            if next == 125 then {
                stage1_lexer_advance(sc)
                stage1_lexer_advance(sc)
                buffer.append_char('}')
            } else {
                stage1_lexer_fail(sc, "a single `}}` in a string is not allowed; write `}}}}` for a literal brace")
            }
        } else {
            buffer.append_char(code as character)
            stage1_lexer_advance(sc)
        }
    }
    return stage1_token_make(
        Stage1TokenKind.string_literal(fragments: fragments),
        start_line, start_column, start_offset)
}

// Skips a nested double-quoted string inside an interpolation (opening quote
// at sc.index), mirroring compiler/lib/lexer.ml skip_double_string.
function stage1_lexer_skip_double_string(mutable sc: Stage1LexerScanner) {
    stage1_lexer_advance(sc)
    let mutable scanning = true
    while scanning {
        if sc.index >= sc.total then {
            stage1_lexer_fail(sc, "this string literal is not closed; add a closing `\"`")
        }
        let c = sc.source[sc.index] as integer
        if c == 34 then {
            stage1_lexer_advance(sc)
            scanning = false
        } else if c == 92 then {
            stage1_lexer_advance(sc)
            if sc.index < sc.total then {
                stage1_lexer_advance(sc)
            }
        } else if c == 123 and stage1_lexer_code_at(sc, sc.index + 1) == 123 then {
            stage1_lexer_advance(sc)
            stage1_lexer_advance(sc)
        } else if c == 125 and stage1_lexer_code_at(sc, sc.index + 1) == 125 then {
            stage1_lexer_advance(sc)
            stage1_lexer_advance(sc)
        } else if c == 123 then {
            stage1_lexer_advance(sc)
            stage1_lexer_skip_braced_expr(sc)
        } else if c == 10 or c == 13 then {
            stage1_lexer_fail(sc, "a string literal cannot cross a line; close it before the line break")
        } else {
            stage1_lexer_advance(sc)
        }
    }
}

function stage1_lexer_skip_char_literal(mutable sc: Stage1LexerScanner) {
    stage1_lexer_advance(sc)
    let mutable scanning = true
    while scanning and sc.index < sc.total {
        let c = sc.source[sc.index] as integer
        if c == 39 then {
            stage1_lexer_advance(sc)
            scanning = false
        } else if c == 92 then {
            stage1_lexer_advance(sc)
            if sc.index < sc.total then {
                stage1_lexer_advance(sc)
            }
        } else if c == 10 or c == 13 then {
            stage1_lexer_fail(sc, "a character literal cannot cross a line; close it with `'`")
        } else {
            stage1_lexer_advance(sc)
        }
    }
    if scanning then {
        stage1_lexer_fail(sc, "this character literal is not closed; add `'`")
    }
}

function stage1_lexer_skip_raw_string(mutable sc: Stage1LexerScanner) {
    stage1_lexer_advance(sc)
    let mutable scanning = true
    while scanning and sc.index < sc.total {
        let c = sc.source[sc.index] as integer
        if c == 96 then {
            stage1_lexer_advance(sc)
            scanning = false
        } else {
            stage1_lexer_advance(sc)
        }
    }
    if scanning then {
        stage1_lexer_fail(sc, "this raw string is not closed; add a closing backtick")
    }
}

// Skips a braced interpolation expression; sc.index is just after the opening
// '{'.  Mirrors compiler/lib/lexer.ml skip_braced_expr.
function stage1_lexer_skip_braced_expr(mutable sc: Stage1LexerScanner) {
    let mutable depth = 1
    while depth > 0 {
        if sc.index >= sc.total then {
            stage1_lexer_fail(sc, "string interpolation is missing its closing `}}`")
        }
        let c = sc.source[sc.index] as integer
        if c == 123 then {
            depth += 1
            stage1_lexer_advance(sc)
        } else if c == 125 then {
            depth -= 1
            stage1_lexer_advance(sc)
        } else if c == 34 then {
            stage1_lexer_skip_double_string(sc)
        } else if c == 39 then {
            stage1_lexer_skip_char_literal(sc)
        } else if c == 96 then {
            stage1_lexer_skip_raw_string(sc)
        } else if c == 47 and stage1_lexer_code_at(sc, sc.index + 1) == 47 then {
            stage1_lexer_advance(sc)
            stage1_lexer_advance(sc)
            while sc.index < sc.total {
                let k = sc.source[sc.index] as integer
                if k == 10 or k == 13 then {
                    break
                }
                stage1_lexer_advance(sc)
            }
        } else if c == 47 and stage1_lexer_code_at(sc, sc.index + 1) == 42 then {
            stage1_lexer_advance(sc)
            stage1_lexer_advance(sc)
            let mutable closed = false
            while sc.index < sc.total and not closed {
                if (sc.source[sc.index] as integer) == 42 and stage1_lexer_code_at(sc, sc.index + 1) == 47 then {
                    stage1_lexer_advance(sc)
                    stage1_lexer_advance(sc)
                    closed = true
                } else {
                    stage1_lexer_advance(sc)
                }
            }
            if not closed then {
                stage1_lexer_fail(sc, "this block comment is not closed; add `*/`")
            }
        } else {
            stage1_lexer_advance(sc)
        }
    }
}

function stage1_lexer_scan_char(mutable sc: Stage1LexerScanner) -> Stage1Token {
    let start_line = sc.line
    let start_column = sc.column
    let start_offset = sc.index
    stage1_lexer_advance(sc)
    if sc.index >= sc.total then {
        stage1_lexer_fail_at(start_line, start_column, start_offset,
            "this character literal is not closed; add `'`")
    }
    if (sc.source[sc.index] as integer) == 39 then {
        stage1_lexer_fail_at(start_line, start_column, start_offset,
            "a character literal must contain exactly one character")
    }
    let mutable cp = 0
    if (sc.source[sc.index] as integer) == 92 then {
        stage1_lexer_advance(sc)
        let mutable scratch = new_string_builder()
        cp = stage1_lexer_read_escape(sc, scratch)
    } else {
        let code = sc.source[sc.index] as integer
        if code == 10 or code == 13 then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "a character literal must stay on one line")
        }
        cp = code
        stage1_lexer_advance(sc)
    }
    if sc.index >= sc.total or (sc.source[sc.index] as integer) != 39 then {
        stage1_lexer_fail(sc, "a character literal must contain exactly one character before `'`")
    }
    stage1_lexer_advance(sc)
    return stage1_token_make(Stage1TokenKind.character_literal(value: cp),
        start_line, start_column, start_offset)
}

function stage1_lexer_scan_raw_string(mutable sc: Stage1LexerScanner) -> Stage1Token {
    let start_line = sc.line
    let start_column = sc.column
    let start_offset = sc.index
    stage1_lexer_advance(sc)
    let mutable buffer = new_string_builder()
    let mutable closed = false
    while sc.index < sc.total and not closed {
        let code = sc.source[sc.index] as integer
        if code == 96 then {
            stage1_lexer_advance(sc)
            closed = true
        } else if code == 13 then {
            stage1_lexer_advance(sc)
            if sc.index < sc.total and (sc.source[sc.index] as integer) == 10 then {
                stage1_lexer_advance(sc)
            }
            buffer.append_char('\n')
        } else {
            buffer.append_char(code as character)
            stage1_lexer_advance(sc)
        }
    }
    if not closed then {
        stage1_lexer_fail_at(start_line, start_column, start_offset,
            "this raw string is not closed; add a closing backtick")
    }
    return stage1_token_make(Stage1TokenKind.raw_string_literal(value: buffer.to_string()),
        start_line, start_column, start_offset)
}

// ---------------------------------------------------------------- identifiers and operators

function stage1_lexer_scan_identifier(mutable sc: Stage1LexerScanner) -> Stage1Token {
    let start_line = sc.line
    let start_column = sc.column
    let start_offset = sc.index
    let first = stage1_lexer_code_at(sc, sc.index)
    if stage1_lexer_is_math_symbol_code(first) then {
        stage1_lexer_fail(sc,
            "the mathematical symbol U+" + stage1_token_hex_code(first)
            + " is not part of the X notation; use " + stage1_lexer_math_hint(first))
    }
    stage1_lexer_advance(sc)
    let mutable scanning = true
    while scanning and sc.index < sc.total {
        let code = sc.source[sc.index] as integer
        if code <= 127 then {
            if stage1_lexer_is_ident_continue_code(code) then {
                stage1_lexer_advance(sc)
            } else {
                scanning = false
            }
        } else if stage1_lexer_is_math_symbol_code(code) then {
            stage1_lexer_fail(sc,
                "the mathematical symbol U+" + stage1_token_hex_code(code)
                + " is not part of the X notation; use " + stage1_lexer_math_hint(code))
        } else if stage1_lexer_is_ident_continue_code(code) then {
            stage1_lexer_advance(sc)
        } else {
            scanning = false
        }
    }
    let word = sc.source[from start_offset until sc.index]
    if word == "_" then {
        return stage1_token_make(Stage1TokenKind.underscore,
            start_line, start_column, start_offset)
    }
    if stage1_lexer_is_keyword(word) then {
        return stage1_token_make(Stage1TokenKind.keyword(name: word),
            start_line, start_column, start_offset)
    }
    return stage1_token_make(Stage1TokenKind.identifier(name: word),
        start_line, start_column, start_offset)
}

function stage1_lexer_scan_operator(mutable sc: Stage1LexerScanner) -> Stage1Token {
    let start_line = sc.line
    let start_column = sc.column
    let start_offset = sc.index
    let ops = STAGE1_LEXER_LONG_OPERATORS
    let mutable chosen = ""
    let mutable i = 0
    while i < ops.length() and chosen == "" {
        if stage1_lexer_matches_at(sc, sc.index, ops[i]) then {
            chosen = ops[i]
        }
        i += 1
    }
    if chosen != "" then {
        stage1_lexer_advance_n(sc, chosen.length())
        if chosen == ".." or chosen == "..<" or chosen == "..=" or chosen == "..." then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "`" + chosen + "` is not X notation; use `until` (exclusive) or `through` (inclusive), and slices use `from ... until/through ...`")
        }
        if chosen == "++" or chosen == "--" then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "X has no `" + chosen + "`; write `x += 1` or `x -= 1`")
        }
        if chosen == "&&" then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "use the word `and` instead of `&&`")
        }
        if chosen == "||" then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "use the word `or` instead of `||`")
        }
        if chosen == "<>" then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "use `!=` for not-equal comparisons")
        }
        if chosen == "::" then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "use `.` instead of `::` to name a member")
        }
        if chosen == ":=" then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "X has no `:=`; declare a binding with `let name = value`")
        }
        if chosen == "<-" then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "use `channel.send(value)` and `channel.receive()` instead of `<-`")
        }
        if chosen == "&^" then {
            stage1_lexer_fail_at(start_line, start_column, start_offset,
                "X has no `&^` operator; combine `&` and `~` explicitly")
        }
        return stage1_token_make(Stage1TokenKind.operator(text: chosen),
            start_line, start_column, start_offset)
    }
    let code = sc.source[sc.index] as integer
    if stage1_lexer_in_char_set(STAGE1_LEXER_SINGLE_OPERATORS, code) then {
        stage1_lexer_advance(sc)
        return stage1_token_make(Stage1TokenKind.operator(text: string(code as character)),
            start_line, start_column, start_offset)
    }
    if code == 33 then {
        stage1_lexer_fail_at(start_line, start_column, start_offset,
            "use the word `not` instead of `!` (X keeps `!=` for not-equal)")
    }
    if code == 92 then {
        stage1_lexer_fail_at(start_line, start_column, start_offset,
            "`\\` cannot appear outside a string or character literal")
    }
    if code > 127 and stage1_lexer_is_math_symbol_code(code) then {
        stage1_lexer_fail_at(start_line, start_column, start_offset,
            "the mathematical symbol U+" + stage1_token_hex_code(code)
            + " is not part of the X notation; use " + stage1_lexer_math_hint(code))
    }
    stage1_lexer_fail_at(start_line, start_column, start_offset,
        "this character (U+" + stage1_token_hex_code(code) + ") is not part of the X language here")
    return stage1_token_make(Stage1TokenKind.eof, start_line, start_column, start_offset)
}

// ---------------------------------------------------------------- tokenize

// Lexes source into raw tokens (Newline tokens retained, comments skipped).
// Never throws: lexical errors are returned as Result.error with position.
function stage1_lexer_tokenize_raw(source: string) -> Result<[Stage1Token], Stage1LexError> {
    try {
        let mutable sc = stage1_lexer_scanner(source)
        // Ignore an optional UTF-8 BOM (U+FEFF) without shifting line 1 column 1.
        if sc.total > 0 and (sc.source[0] as integer) == 65279 then {
            sc.index = 1
        }
        let mutable tokens: [Stage1Token] = []
        let mutable running = true
        while running {
            if sc.index >= sc.total then {
                tokens.push(stage1_token_make(Stage1TokenKind.eof,
                    sc.line, sc.column, sc.index))
                running = false
            } else {
                let p_line = sc.line
                let p_column = sc.column
                let p_offset = sc.index
                let code = sc.source[sc.index] as integer
                let next = stage1_lexer_code_at(sc, sc.index + 1)
                if code == 32 or code == 9 or code == 12 then {
                    stage1_lexer_advance(sc)
                } else if code == 10 or code == 13 then {
                    stage1_lexer_advance_newline(sc)
                    tokens.push(stage1_token_make(Stage1TokenKind.newline,
                        p_line, p_column, p_offset))
                } else if code == 47 and next == 47 then {
                    stage1_lexer_advance(sc)
                    stage1_lexer_advance(sc)
                    while sc.index < sc.total {
                        let k = sc.source[sc.index] as integer
                        if k == 10 or k == 13 then {
                            break
                        }
                        stage1_lexer_advance(sc)
                    }
                } else if code == 47 and next == 42 then {
                    stage1_lexer_advance(sc)
                    stage1_lexer_advance(sc)
                    let mutable closed = false
                    while sc.index < sc.total and not closed {
                        if (sc.source[sc.index] as integer) == 42 and stage1_lexer_code_at(sc, sc.index + 1) == 47 then {
                            stage1_lexer_advance(sc)
                            stage1_lexer_advance(sc)
                            closed = true
                        } else {
                            stage1_lexer_advance(sc)
                        }
                    }
                    if not closed then {
                        stage1_lexer_fail_at(p_line, p_column, p_offset,
                            "this block comment is not closed; add `*/`")
                    }
                } else if code == 34 then {
                    tokens.push(stage1_lexer_scan_string(sc))
                } else if code == 39 then {
                    tokens.push(stage1_lexer_scan_char(sc))
                } else if code == 96 then {
                    tokens.push(stage1_lexer_scan_raw_string(sc))
                } else if stage1_lexer_is_digit_code(code) then {
                    tokens.push(stage1_lexer_scan_number(sc))
                } else if stage1_lexer_is_ident_start_code(code) then {
                    tokens.push(stage1_lexer_scan_identifier(sc))
                } else {
                    tokens.push(stage1_lexer_scan_operator(sc))
                }
            }
        }
        return Result.ok(value: tokens)
    } catch e: Stage1LexError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1LexError(message: "unreachable", line: 0, column: 0, offset: 0))
}

// Public API alias: lexer.tokenize(source) -> Result<[Token], LexError>.
function stage1_lexer_tokenize(source: string) -> Result<[Stage1Token], Stage1LexError> {
    return stage1_lexer_tokenize_raw(source)
}

// Trivia-capturing scanner used by stage1_fmt: returns the raw token stream
// together with each token's exact source span (scalar start/end offsets and
// ending line) and every comment in source order.  Skipping comments and
// producing tokens otherwise matches stage1_lexer_tokenize_raw byte-for-byte.
function stage1_lexer_scan_source(source: string) -> Result<Stage1LexScan, Stage1LexError> {
    try {
        let mutable sc = stage1_lexer_scanner(source)
        if sc.total > 0 and (sc.source[0] as integer) == 65279 then {
            sc.index = 1
        }
        let mutable tokens: [Stage1Token] = []
        let mutable spans: [Stage1LexTokenSpan] = []
        let mutable comments: [Stage1LexComment] = []
        let mutable running = true
        while running {
            let p_line = sc.line
            let p_column = sc.column
            let p_offset = sc.index
            if sc.index >= sc.total then {
                let tok = stage1_token_make(Stage1TokenKind.eof, sc.line, sc.column, sc.index)
                tokens.push(tok)
                spans.push(Stage1LexTokenSpan(
                    ts_token: tok, ts_start: p_offset, ts_end: sc.index, ts_end_line: sc.line))
                running = false
            } else {
                let code = sc.source[sc.index] as integer
                let next = stage1_lexer_code_at(sc, sc.index + 1)
                if code == 32 or code == 9 or code == 12 then {
                    stage1_lexer_advance(sc)
                } else if code == 10 or code == 13 then {
                    stage1_lexer_advance_newline(sc)
                    let tok = stage1_token_make(Stage1TokenKind.newline, p_line, p_column, p_offset)
                    tokens.push(tok)
                    spans.push(Stage1LexTokenSpan(
                        ts_token: tok, ts_start: p_offset, ts_end: sc.index, ts_end_line: sc.line))
                } else if code == 47 and next == 47 then {
                    stage1_lexer_advance(sc)
                    stage1_lexer_advance(sc)
                    while sc.index < sc.total {
                        let k = sc.source[sc.index] as integer
                        if k == 10 or k == 13 then {
                            break
                        }
                        stage1_lexer_advance(sc)
                    }
                    let text = sc.source[from p_offset until sc.index]
                    let mutable kind = Stage1LexCommentKind.line_comment
                    if text.length() >= 3 and text[2] == '/' then {
                        kind = Stage1LexCommentKind.doc_comment
                    }
                    comments.push(Stage1LexComment(
                        ckind: kind, ctext: text,
                        line: p_line, column: p_column, offset: p_offset,
                        cend_offset: sc.index, cend_line: sc.line))
                } else if code == 47 and next == 42 then {
                    stage1_lexer_advance(sc)
                    stage1_lexer_advance(sc)
                    let mutable closed = false
                    while sc.index < sc.total and not closed {
                        if (sc.source[sc.index] as integer) == 42 and stage1_lexer_code_at(sc, sc.index + 1) == 47 then {
                            stage1_lexer_advance(sc)
                            stage1_lexer_advance(sc)
                            closed = true
                        } else {
                            stage1_lexer_advance(sc)
                        }
                    }
                    if not closed then {
                        stage1_lexer_fail_at(p_line, p_column, p_offset,
                            "this block comment is not closed; add `*/`")
                    }
                    let text = sc.source[from p_offset until sc.index]
                    comments.push(Stage1LexComment(
                        ckind: Stage1LexCommentKind.block_comment, ctext: text,
                        line: p_line, column: p_column, offset: p_offset,
                        cend_offset: sc.index, cend_line: sc.line))
                } else {
                    let mutable tok = stage1_token_make(Stage1TokenKind.eof, p_line, p_column, p_offset)
                    if code == 34 then {
                        tok = stage1_lexer_scan_string(sc)
                    } else if code == 39 then {
                        tok = stage1_lexer_scan_char(sc)
                    } else if code == 96 then {
                        tok = stage1_lexer_scan_raw_string(sc)
                    } else if stage1_lexer_is_digit_code(code) then {
                        tok = stage1_lexer_scan_number(sc)
                    } else if stage1_lexer_is_ident_start_code(code) then {
                        tok = stage1_lexer_scan_identifier(sc)
                    } else {
                        tok = stage1_lexer_scan_operator(sc)
                    }
                    tokens.push(tok)
                    spans.push(Stage1LexTokenSpan(
                        ts_token: tok, ts_start: p_offset, ts_end: sc.index, ts_end_line: sc.line))
                }
            }
        }
        return Result.ok(value: Stage1LexScan(tokens: tokens, spans: spans, comments: comments))
    } catch e: Stage1LexError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1LexError(message: "unreachable", line: 0, column: 0, offset: 0))
}

// ---- end bundled copy of src/stage1_lexer.x ----

// ---- begin bundled copy of src/stage1_layout.x ----
// X stage1 self-hosting compiler: layout pass (module stage1_layout)
//
// A from-scratch X port of `can_end_statement` and `layout` in
// compiler/lib/lexer.ml.  It consumes the raw token stream produced by
// stage1_lexer (Newline tokens retained, `;` still an operator) and yields the
// parser-facing stream:
//
//   - Newline tokens are dropped.  At paren/bracket depth 0 a line break
//     becomes a StatementSeparator when the previous significant token can
//     end a statement; inside `(...)` / `[...]` line breaks are ignored.
//   - `{` saves the current paren depth and resets it to 0 so brace blocks
//     (including function bodies passed as call arguments) get their own
//     statement layout; `}` restores the saved depth.
//   - `;` becomes a StatementSeparator regardless of depth.
//   - A `}` followed (after any line breaks) by `else`, `catch`, or `finally`
//     continues the statement, so the line break does not produce a separator.
//   - Consecutive separators are deduplicated: emit_sep only fires when the
//     last emitted token was not a separator.
//   - Eof is emitted unchanged.
//   - Every emitted token keeps its original line/column/offset position; a
//     synthesized separator takes the position of the newline or `;` token
//     that caused it.
//
// Usage:
//   import stage1_layout
//   let laid_out = stage1_layout.apply_layout(tokens)
// (or call stage1_layout_apply_layout(tokens) directly).



// True when token is an operator with exactly the given text.
function stage1_layout_token_is_operator(token: Stage1Token, text: string) -> boolean {
    when token.kind is {
        Stage1TokenKind.operator(text: operator_text) => { return operator_text == text }
        _ => { return false }
    }
    return false
}

// True when token is a keyword with exactly the given name.
function stage1_layout_token_is_keyword(token: Stage1Token, name: string) -> boolean {
    when token.kind is {
        Stage1TokenKind.keyword(name: keyword_name) => { return keyword_name == name }
        _ => { return false }
    }
    return false
}

function stage1_layout_token_is_newline(token: Stage1Token) -> boolean {
    when token.kind is {
        Stage1TokenKind.newline => { return true }
        _ => { return false }
    }
    return false
}

function stage1_layout_token_is_statement_separator(token: Stage1Token) -> boolean {
    when token.kind is {
        Stage1TokenKind.statement_separator => { return true }
        _ => { return false }
    }
    return false
}

function stage1_layout_token_is_eof(token: Stage1Token) -> boolean {
    when token.kind is {
        Stage1TokenKind.eof => { return true }
        _ => { return false }
    }
    return false
}

// Port of compiler/lib/lexer.ml `can_end_statement`:
//   Ident _ | Int _ | Float _ | Char _ | Str _ | Raw _ | Underscore -> true
//   Kw k -> k in [true; false; none; self; return; break; continue; any]
//           || prev_prev_prev_keyword_after_dot
//   Op ")" | Op "]" | Op "}" -> true
//   _ -> false
// `after_dot` is true when the significant token before `token` is Op ".".
function stage1_layout_can_end_statement(token: Stage1Token, after_dot: boolean) -> boolean {
    when token.kind is {
        Stage1TokenKind.identifier(name: _) => { return true }
        Stage1TokenKind.integer_literal(value: _) => { return true }
        Stage1TokenKind.float_literal(value: _) => { return true }
        Stage1TokenKind.character_literal(value: _) => { return true }
        Stage1TokenKind.string_literal(fragments: _) => { return true }
        Stage1TokenKind.raw_string_literal(value: _) => { return true }
        Stage1TokenKind.underscore => { return true }
        Stage1TokenKind.keyword(name: keyword_name) => {
            if after_dot then {
                return true
            }
            if keyword_name == "true" then { return true }
            if keyword_name == "false" then { return true }
            if keyword_name == "none" then { return true }
            if keyword_name == "self" then { return true }
            if keyword_name == "return" then { return true }
            if keyword_name == "break" then { return true }
            if keyword_name == "continue" then { return true }
            if keyword_name == "any" then { return true }
            return false
        }
        Stage1TokenKind.operator(text: operator_text) => {
            return operator_text == ")" or operator_text == "]" or operator_text == "}}"
        }
        Stage1TokenKind.newline => { return false }
        Stage1TokenKind.statement_separator => { return false }
        Stage1TokenKind.eof => { return false }
    }
    return false
}

function stage1_layout_make_separator(at: Stage1Token) -> Stage1Token {
    return Stage1Token(kind: Stage1TokenKind.statement_separator, line: at.line, column: at.column, offset: at.offset)
}

// Mutable pass state; records are reference values so `mutable` parameters
// propagate field updates and list mutations back to the caller.
record Stage1LayoutState {
    out: [Stage1Token],
    paren_depth: integer,
    brace_stack: [integer],
    prev_sig: Option<Stage1Token>,
    prev2_sig: Option<Stage1Token>,
    last_emitted_was_sep: boolean,
}

// Port of compiler/lib/lexer.ml `emit`: pushes a token and updates the
// separator flag (Sep keeps it true, Eof leaves it untouched, anything else
// clears it).
function stage1_layout_emit(mutable st: Stage1LayoutState, token: Stage1Token) {
    st.out.push(token)
    if stage1_layout_token_is_statement_separator(token) then {
        st.last_emitted_was_sep = true
    } else if stage1_layout_token_is_eof(token) then {
        // Eof neither marks nor clears the separator state.
    } else {
        st.last_emitted_was_sep = false
    }
}

function stage1_layout_emit_sep(mutable st: Stage1LayoutState, at: Stage1Token) {
    if not st.last_emitted_was_sep then {
        stage1_layout_emit(st, stage1_layout_make_separator(at))
    }
}

function stage1_layout_append_significant(mutable st: Stage1LayoutState, token: Stage1Token) {
    stage1_layout_emit(st, token)
    st.prev2_sig = st.prev_sig
    st.prev_sig = Option.some(value: token)
}

// Port of compiler/lib/lexer.ml `layout`.  Input: raw tokens from
// stage1_lexer.tokenize (ending in Eof).  Output: tokens with Newline removed,
// statement boundaries as StatementSeparator, and `;` rewritten.
function stage1_layout_apply_layout(tokens: [Stage1Token]) -> [Stage1Token] {
    let total = tokens.length()
    let mutable st = Stage1LayoutState(
        out: [],
        paren_depth: 0,
        brace_stack: [],
        prev_sig: Option.none,
        prev2_sig: Option.none,
        last_emitted_was_sep: false)
    let mutable i = 0
    while i < total {
        let t = tokens[i]
        if stage1_layout_token_is_newline(t) then {
            if st.paren_depth == 0 then {
                when st.prev_sig is {
                    Option.some(value: previous) => {
                        let mutable after_dot = false
                        when st.prev2_sig is {
                            Option.some(value: before_previous) => {
                                if stage1_layout_token_is_operator(before_previous, ".") then {
                                    after_dot = true
                                }
                            }
                            Option.none => { }
                        }
                        if stage1_layout_can_end_statement(previous, after_dot) then {
                            // Look ahead past line breaks for the `}` + else/catch/finally exception.
                            let mutable j = i + 1
                            while j < total and stage1_layout_token_is_newline(tokens[j]) {
                                j += 1
                            }
                            let mutable continuation = false
                            if stage1_layout_token_is_operator(previous, "}}") then {
                                if j < total then {
                                    let next = tokens[j]
                                    if stage1_layout_token_is_keyword(next, "else") or stage1_layout_token_is_keyword(next, "catch") or stage1_layout_token_is_keyword(next, "finally") then {
                                        continuation = true
                                    }
                                }
                            }
                            if not continuation then {
                                stage1_layout_emit_sep(st, t)
                            }
                        }
                    }
                    Option.none => { }
                }
            }
        } else if stage1_layout_token_is_operator(t, ";") then {
            stage1_layout_emit_sep(st, t)
        } else if stage1_layout_token_is_operator(t, "(") or stage1_layout_token_is_operator(t, "[") then {
            st.paren_depth += 1
            stage1_layout_append_significant(st, t)
        } else if stage1_layout_token_is_operator(t, ")") or stage1_layout_token_is_operator(t, "]") then {
            if st.paren_depth > 0 then {
                st.paren_depth -= 1
            }
            stage1_layout_append_significant(st, t)
        } else if stage1_layout_token_is_operator(t, "{{") then {
            st.brace_stack.push(st.paren_depth)
            st.paren_depth = 0
            stage1_layout_append_significant(st, t)
        } else if stage1_layout_token_is_operator(t, "}}") then {
            if st.brace_stack.length() > 0 then {
                let restored = st.brace_stack[st.brace_stack.length() - 1]
                st.brace_stack.pop()
                st.paren_depth = restored
            }
            stage1_layout_append_significant(st, t)
        } else if stage1_layout_token_is_eof(t) then {
            stage1_layout_emit(st, t)
        } else {
            stage1_layout_append_significant(st, t)
        }
        i += 1
    }
    return st.out
}

// ---- end bundled copy of src/stage1_layout.x ----

// ---- begin bundled copy of src/stage1_ast.x ----
// X stage1 self-hosting compiler: AST types and dump (module stage1_ast)
//
// A from-scratch X port of the core subset of compiler/lib/ast.ml used by
// stage1_parser and the selftests.  Positions are 1-based line / UTF-8 byte
// column pairs carried by every expression, statement, declaration and
// pattern-bearing node.  Inline assembly (`e_inline_asm`) and top-level
// `asm` declarations (`d_global_asm`) are modelled like OCaml's
// EInlineAsm / DGlobalAsm.
//
// `stage1_ast_dump(program)` renders a deterministic, indented textual dump
// used by tests/parser_selftest.x.  Expressions, types and patterns use a
// compact tagged single-line form so operator precedence and nesting are
// unambiguous; blocks and declarations are emitted one per line with
// two-space indentation.



record Stage1AstPos {
    line: integer,
    column: integer,
}

choice Stage1AstTyp {
    basic(name: string),
    named(name: string, args: [Stage1AstTyp]),
    list_of(elem: Stage1AstTyp),
    array_of(elem: Stage1AstTyp, length: integer),
    map_of(key: Stage1AstTyp, value: Stage1AstTyp),
    tuple_of(items: [Stage1AstTyp]),
    union_of(items: [Stage1AstTyp]),
    func_of(args: [Stage1AstTyp], ret: Stage1AstTyp),
    channel_of(elem: Stage1AstTyp, direction: Option<string>),
    infer,
}

choice Stage1AstStrFrag {
    str_lit(text: string),
    str_interp(expr: Stage1AstExpr),
}

choice Stage1AstLiteral {
    int_lit(value: integer),
    float_lit(value: float),
    bool_lit(value: boolean),
    char_lit(value: integer),
    string_lit(fragments: [Stage1AstStrFrag]),
    raw_string_lit(value: string),
    none_lit,
}

record Stage1AstCallArg {
    arg_name: Option<string>,
    arg_value: Stage1AstExpr,
}

choice Stage1AstSliceStart {
    slice_start_omitted,
    slice_start_from(value: Stage1AstExpr),
}

choice Stage1AstSliceStop {
    slice_stop_omitted,
    slice_stop_until(value: Stage1AstExpr),
    slice_stop_through(value: Stage1AstExpr),
}

record Stage1AstMapEntry {
    map_key: Stage1AstExpr,
    map_value: Stage1AstExpr,
}

record Stage1AstAsmOperand {
    ao_constraint: string,
    ao_expr: Stage1AstExpr,
    ao_pos: Stage1AstPos,
}

record Stage1AstInlineAsm {
    ia_template: string,
    ia_outputs: [Stage1AstAsmOperand],
    ia_inputs: [Stage1AstAsmOperand],
    ia_clobbers: [string],
    ia_naked: boolean,
    ia_pos: Stage1AstPos,
}

record Stage1AstExpr {
    desc: Stage1AstExprDesc,
    pos: Stage1AstPos,
}

choice Stage1AstExprDesc {
    e_lit(lit: Stage1AstLiteral),
    e_unit,
    e_var(name: string),
    e_self,
    e_unary(op: string, operand: Stage1AstExpr),
    e_binary(op: string, left: Stage1AstExpr, right: Stage1AstExpr),
    e_range(start: Stage1AstExpr, stop: Stage1AstExpr, inclusive: boolean),
    e_is(value: Stage1AstExpr, ty: Stage1AstTyp),
    e_as(value: Stage1AstExpr, ty: Stage1AstTyp),
    e_call(callee: Stage1AstExpr, args: [Stage1AstCallArg]),
    e_method_call(receiver: Stage1AstExpr, name: string, args: [Stage1AstCallArg]),
    e_member(receiver: Stage1AstExpr, name: string),
    e_index(target: Stage1AstExpr, index: Stage1AstExpr),
    e_slice(target: Stage1AstExpr, start_kind: Stage1AstSliceStart, stop_kind: Stage1AstSliceStop),
    e_list(items: [Stage1AstExpr]),
    e_map(entries: [Stage1AstMapEntry]),
    e_tuple(items: [Stage1AstExpr]),
    e_anon_func(value: Stage1AstFuncDecl),
    e_channel_new(elem: Stage1AstTyp, direction: Option<string>),
    e_inline_asm(value: Stage1AstInlineAsm),
}

record Stage1AstPatArg {
    pat_name: Option<string>,
    pat_value: Stage1AstPattern,
}

choice Stage1AstPattern {
    p_wild,
    p_lit(lit: Stage1AstLiteral),
    p_var(name: string),
    p_qual(segments: [string], args: Option<[Stage1AstPatArg]>),
    p_type(ty: Stage1AstTyp, name: Option<string>),
    p_tuple(items: [Stage1AstPattern]),
}

choice Stage1AstBinding {
    b_name(name: string),
    b_wild,
    b_tuple(items: [Stage1AstBinding]),
}

record Stage1AstWhenArm {
    arm_patterns: [Stage1AstPattern],
    arm_guard: Option<Stage1AstExpr>,
    arm_body: [Stage1AstStmt],
    arm_pos: Stage1AstPos,
}

record Stage1AstCatchClause {
    catch_name: Option<string>,
    catch_type: Option<Stage1AstTyp>,
    catch_body: [Stage1AstStmt],
    catch_pos: Stage1AstPos,
}

record Stage1AstWaitClause {
    wait_binding: Option<Stage1AstPattern>,
    wait_expr: Stage1AstExpr,
    wait_body: [Stage1AstStmt],
    wait_pos: Stage1AstPos,
}

record Stage1AstStmt {
    desc: Stage1AstStmtDesc,
    pos: Stage1AstPos,
}

choice Stage1AstStmtDesc {
    s_let(is_mutable: boolean, binding: Stage1AstBinding, ty: Option<Stage1AstTyp>, value: Stage1AstExpr),
    s_assign(target: Stage1AstExpr, op: string, value: Stage1AstExpr),
    s_expr(value: Stage1AstExpr),
    s_if(cond: Stage1AstExpr, then_block: [Stage1AstStmt], else_block: Option<[Stage1AstStmt]>),
    s_while(cond: Stage1AstExpr, body: [Stage1AstStmt]),
    s_loop(body: [Stage1AstStmt]),
    s_labeled(label: string, inner: Stage1AstStmt),
    s_for(bindings: [string], iterable: Stage1AstExpr, body: [Stage1AstStmt]),
    s_when(subject: Stage1AstExpr, arms: [Stage1AstWhenArm]),
    s_break(label: Option<string>),
    s_continue(label: Option<string>),
    s_return(value: Option<Stage1AstExpr>),
    s_throw(value: Stage1AstExpr),
    s_try(body: [Stage1AstStmt], catches: [Stage1AstCatchClause], finally_block: Option<[Stage1AstStmt]>),
    s_concurrently(body: [Stage1AstStmt]),
    s_wait_any(clauses: [Stage1AstWaitClause]),
}

record Stage1AstParam {
    pname: string,
    ptype: Stage1AstTyp,
    pdefault: Option<Stage1AstExpr>,
    pmutable: boolean,
    pself: boolean,
    ppos: Stage1AstPos,
}

record Stage1AstFuncDecl {
    fname: string,
    ftype_params: [string],
    fparams: [Stage1AstParam],
    fret: Option<Stage1AstTyp>,
    fbody: [Stage1AstStmt],
    fmethod: boolean,
    fexport: boolean,
    fnaked: boolean,
    fpos: Stage1AstPos,
    fmodule: Option<string>,
}

record Stage1AstFieldDecl {
    fld_name: string,
    fld_type: Stage1AstTyp,
    fld_pos: Stage1AstPos,
}

record Stage1AstVariantDecl {
    var_name: string,
    var_fields: [Stage1AstFieldDecl],
    var_pos: Stage1AstPos,
}

record Stage1AstRecordDecl {
    rec_name: string,
    rec_type_params: [string],
    rec_fields: [Stage1AstFieldDecl],
    rec_methods: [Stage1AstFuncDecl],
    rec_pos: Stage1AstPos,
    rec_export: boolean,
}

record Stage1AstChoiceDecl {
    choice_name: string,
    choice_type_params: [string],
    choice_variants: [Stage1AstVariantDecl],
    choice_pos: Stage1AstPos,
    choice_export: boolean,
}

record Stage1AstInterfaceDecl {
    iface_name: string,
    iface_type_params: [string],
    iface_methods: [(Stage1AstFuncDecl, Stage1AstPos)],
    iface_pos: Stage1AstPos,
    iface_export: boolean,
}

choice Stage1AstDecl {
    d_module(name: string, pos: Stage1AstPos),
    d_import(path: string, alias_name: Option<string>, pos: Stage1AstPos),
    d_function(value: Stage1AstFuncDecl),
    d_record(value: Stage1AstRecordDecl),
    d_choice(value: Stage1AstChoiceDecl),
    d_interface(value: Stage1AstInterfaceDecl),
    d_newtype(name: string, type_params: [string], ty: Stage1AstTyp, pos: Stage1AstPos),
    d_alias(name: string, type_params: [string], ty: Stage1AstTyp, pos: Stage1AstPos),
    d_constant(name: string, ty: Option<Stage1AstTyp>, value: Stage1AstExpr, pos: Stage1AstPos),
    d_global_asm(template: string, pos: Stage1AstPos),
}

record Stage1AstProgram {
    module_name: Option<string>,
    declarations: [Stage1AstDecl],
    module_imports: [(string, [(string, string)])],
    constant_modules: [(string, string)],
    decl_exports: [string],
    module_exports: [(string, [string])],
    module_symbols: [(string, [string])],
}

// ---------------------------------------------------------------- helpers

function stage1_ast_pos(line: integer, column: integer) -> Stage1AstPos {
    return Stage1AstPos(line: line, column: column)
}

function stage1_ast_join_strings(items: [string], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

function stage1_ast_hex_digit(value: integer) -> character {
    if value < 10 then {
        return (48 + value) as character
    }
    return (65 + value - 10) as character
}

// Escapes text for the quoted fragments of a dump (not a source round-trip):
// backslash, double quote and control characters become visible escapes.
function stage1_ast_escape(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if code == 92 then {
            out.append("\\\\")
        } else if code == 34 then {
            out.append("\\\"")
        } else if code == 10 then {
            out.append("\\n")
        } else if code == 13 then {
            out.append("\\r")
        } else if code == 9 then {
            out.append("\\t")
        } else if code < 32 then {
            out.append("\\x")
            out.append_char(stage1_ast_hex_digit((code >> 4) & 15))
            out.append_char(stage1_ast_hex_digit(code & 15))
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- type text

function stage1_ast_type_text(ty: Stage1AstTyp) -> string {
    when ty is {
        Stage1AstTyp.basic(name: n) => { return n }
        Stage1AstTyp.named(name: n, args: args) => {
            if args.length() == 0 then {
                return n
            }
            return n + "<" + stage1_ast_type_list_text(args) + ">"
        }
        Stage1AstTyp.list_of(elem: e) => {
            return "[" + stage1_ast_type_text(e) + "]"
        }
        Stage1AstTyp.array_of(elem: e, length: n) => {
            return "[" + stage1_ast_type_text(e) + "; " + string(n) + "]"
        }
        Stage1AstTyp.map_of(key: k, value: v) => {
            return "{{" + stage1_ast_type_text(k) + ": " + stage1_ast_type_text(v) + "}}"
        }
        Stage1AstTyp.tuple_of(items: items) => {
            return "(" + stage1_ast_type_list_text(items) + ")"
        }
        Stage1AstTyp.union_of(items: items) => {
            return stage1_ast_join_types(items, " | ")
        }
        Stage1AstTyp.func_of(args: args, ret: r) => {
            let mutable head = "function(" + stage1_ast_type_list_text(args) + ")"
            when r is {
                Stage1AstTyp.basic(name: n) => {
                    if n != "unit" then {
                        head = head + " -> " + stage1_ast_type_text(r)
                    }
                }
                _ => {
                    head = head + " -> " + stage1_ast_type_text(r)
                }
            }
            return head
        }
        Stage1AstTyp.channel_of(elem: e, direction: dir) => {
            when dir is {
                Option.some(value: d) => {
                    return "Channel<" + d + ": " + stage1_ast_type_text(e) + ">"
                }
                Option.none => {
                    return "Channel<" + stage1_ast_type_text(e) + ">"
                }
            }
            return "Channel<" + stage1_ast_type_text(e) + ">"
        }
        Stage1AstTyp.infer => { return "_" }
    }
    return "?"
}

function stage1_ast_join_types(items: [Stage1AstTyp], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(stage1_ast_type_text(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_ast_type_list_text(items: [Stage1AstTyp]) -> string {
    return stage1_ast_join_types(items, ", ")
}

function stage1_ast_type_params_text(names: [string]) -> string {
    if names.length() == 0 then {
        return ""
    }
    return "<" + stage1_ast_join_strings(names, ", ") + ">"
}

// ---------------------------------------------------------------- literal / expression text

function stage1_ast_string_lit_text(fragments: [Stage1AstStrFrag]) -> string {
    let mutable out = new_string_builder()
    out.append("str(")
    let mutable i = 0
    while i < fragments.length() {
        if i > 0 then {
            out.append(", ")
        }
        when fragments[i] is {
            Stage1AstStrFrag.str_lit(text: text) => {
                out.append("\"")
                out.append(stage1_ast_escape(text))
                out.append("\"")
            }
            Stage1AstStrFrag.str_interp(expr: inner) => {
                out.append("interp(")
                out.append(stage1_ast_expr_text(inner))
                out.append(")")
            }
        }
        i += 1
    }
    out.append(")")
    return out.to_string()
}

function stage1_ast_literal_text(lit: Stage1AstLiteral) -> string {
    when lit is {
        Stage1AstLiteral.int_lit(value: v) => { return "int(" + string(v) + ")" }
        Stage1AstLiteral.float_lit(value: v) => { return "float(" + string(v) + ")" }
        Stage1AstLiteral.bool_lit(value: b) => {
            if b then {
                return "bool(true)"
            }
            return "bool(false)"
        }
        Stage1AstLiteral.char_lit(value: c) => { return "char(" + string(c) + ")" }
        Stage1AstLiteral.string_lit(fragments: fragments) => {
            return stage1_ast_string_lit_text(fragments)
        }
        Stage1AstLiteral.raw_string_lit(value: text) => {
            return "raw(\"" + stage1_ast_escape(text) + "\")"
        }
        Stage1AstLiteral.none_lit => { return "none" }
    }
    return "?"
}

function stage1_ast_slice_start_text(start_kind: Stage1AstSliceStart) -> string {
    when start_kind is {
        Stage1AstSliceStart.slice_start_omitted => { return "omitted" }
        Stage1AstSliceStart.slice_start_from(value: e) => {
            return "from(" + stage1_ast_expr_text(e) + ")"
        }
    }
    return "?"
}

function stage1_ast_slice_stop_text(stop_kind: Stage1AstSliceStop) -> string {
    when stop_kind is {
        Stage1AstSliceStop.slice_stop_omitted => { return "omitted" }
        Stage1AstSliceStop.slice_stop_until(value: e) => {
            return "until(" + stage1_ast_expr_text(e) + ")"
        }
        Stage1AstSliceStop.slice_stop_through(value: e) => {
            return "through(" + stage1_ast_expr_text(e) + ")"
        }
    }
    return "?"
}

function stage1_ast_args_text(args: [Stage1AstCallArg]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < args.length() {
        out.append(", ")
        let a = args[i]
        when a.arg_name is {
            Option.some(value: n) => {
                out.append(n)
                out.append(": ")
            }
            Option.none => { }
        }
        out.append(stage1_ast_expr_text(a.arg_value))
        i += 1
    }
    return out.to_string()
}

function stage1_ast_asm_operands_text(operands: [Stage1AstAsmOperand]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < operands.length() {
        if i > 0 then {
            out.append(", ")
        }
        let op = operands[i]
        out.append("[\"")
        out.append(stage1_ast_escape(op.ao_constraint))
        out.append("\", ")
        out.append(stage1_ast_expr_text(op.ao_expr))
        out.append("]")
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_ast_asm_clobbers_text(items: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append("\"")
        out.append(stage1_ast_escape(items[i]))
        out.append("\"")
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_ast_join_exprs(items: [Stage1AstExpr], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(stage1_ast_expr_text(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_ast_expr_text(e: Stage1AstExpr) -> string {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => { return stage1_ast_literal_text(lit) }
        Stage1AstExprDesc.e_unit => { return "unit" }
        Stage1AstExprDesc.e_var(name: n) => { return "var(" + n + ")" }
        Stage1AstExprDesc.e_self => { return "self" }
        Stage1AstExprDesc.e_unary(op: op, operand: a) => {
            return "unary(" + op + ", " + stage1_ast_expr_text(a) + ")"
        }
        Stage1AstExprDesc.e_binary(op: op, left: l, right: r) => {
            return "binary(" + op + ", " + stage1_ast_expr_text(l) + ", " + stage1_ast_expr_text(r) + ")"
        }
        Stage1AstExprDesc.e_range(start: s, stop: t, inclusive: inclusive) => {
            let mutable kind = "until"
            if inclusive then {
                kind = "through"
            }
            return "range(" + kind + ", " + stage1_ast_expr_text(s) + ", " + stage1_ast_expr_text(t) + ")"
        }
        Stage1AstExprDesc.e_is(value: v, ty: ty) => {
            return "is(" + stage1_ast_expr_text(v) + ", " + stage1_ast_type_text(ty) + ")"
        }
        Stage1AstExprDesc.e_as(value: v, ty: ty) => {
            return "as(" + stage1_ast_expr_text(v) + ", " + stage1_ast_type_text(ty) + ")"
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            return "call(" + stage1_ast_expr_text(callee) + stage1_ast_args_text(args) + ")"
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: n, args: args) => {
            return "method_call(" + stage1_ast_expr_text(recv) + ", " + n + stage1_ast_args_text(args) + ")"
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: n) => {
            return "member(" + stage1_ast_expr_text(recv) + ", " + n + ")"
        }
        Stage1AstExprDesc.e_index(target: t, index: idx) => {
            return "index(" + stage1_ast_expr_text(t) + ", " + stage1_ast_expr_text(idx) + ")"
        }
        Stage1AstExprDesc.e_slice(target: t, start_kind: s, stop_kind: stop) => {
            let mutable head = "slice(" + stage1_ast_expr_text(t) + ", "
            head = head + stage1_ast_slice_start_text(s) + ", " + stage1_ast_slice_stop_text(stop) + ")"
            return head
        }
        Stage1AstExprDesc.e_list(items: items) => {
            return "list(" + stage1_ast_join_exprs(items, ", ") + ")"
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable out = new_string_builder()
            out.append("map(")
            let mutable i = 0
            while i < entries.length() {
                if i > 0 then {
                    out.append(", ")
                }
                out.append(stage1_ast_expr_text(entries[i].map_key))
                out.append(": ")
                out.append(stage1_ast_expr_text(entries[i].map_value))
                i += 1
            }
            out.append(")")
            return out.to_string()
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            return "tuple(" + stage1_ast_join_exprs(items, ", ") + ")"
        }
        Stage1AstExprDesc.e_anon_func(value: fd) => {
            return stage1_ast_anon_func_text(fd)
        }
        Stage1AstExprDesc.e_channel_new(elem: ty, direction: dir) => {
            when dir is {
                Option.some(value: d) => {
                    return "channel(" + stage1_ast_type_text(ty) + ", " + d + ")"
                }
                Option.none => {
                    return "channel(" + stage1_ast_type_text(ty) + ")"
                }
            }
            return "channel(" + stage1_ast_type_text(ty) + ")"
        }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            let mutable naked_text = "false"
            if ia.ia_naked then {
                naked_text = "true"
            }
            let mutable head = "inline_asm(\"" + stage1_ast_escape(ia.ia_template) + "\", outs"
            head = head + stage1_ast_asm_operands_text(ia.ia_outputs)
            head = head + ", ins" + stage1_ast_asm_operands_text(ia.ia_inputs)
            head = head + ", clobbers" + stage1_ast_asm_clobbers_text(ia.ia_clobbers)
            head = head + ", naked=" + naked_text + ")"
            return head
        }
    }
    return "?"
}

function stage1_ast_param_text(p: Stage1AstParam) -> string {
    let mutable head = ""
    if p.pmutable then {
        head = "mutable "
    }
    if p.pself then {
        return head + "self"
    }
    head = head + p.pname + ": " + stage1_ast_type_text(p.ptype)
    when p.pdefault is {
        Option.some(value: d) => { head = head + " = " + stage1_ast_expr_text(d) }
        Option.none => { }
    }
    return head
}

function stage1_ast_params_text(params: [Stage1AstParam]) -> string {
    let mutable out = new_string_builder()
    out.append("(")
    let mutable i = 0
    while i < params.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(stage1_ast_param_text(params[i]))
        i += 1
    }
    out.append(")")
    return out.to_string()
}

function stage1_ast_func_head_text(fd: Stage1AstFuncDecl, keyword: string) -> string {
    let mutable head = ""
    if keyword == "function" then {
        if fd.fexport then {
            head = head + "export "
        }
        if fd.fnaked then {
            head = head + "naked "
        }
    }
    head = head + keyword + " " + fd.fname + stage1_ast_type_params_text(fd.ftype_params)
    head = head + stage1_ast_params_text(fd.fparams)
    when fd.fret is {
        Option.some(value: r) => { head = head + " -> " + stage1_ast_type_text(r) }
        Option.none => { }
    }
    return head
}

function stage1_ast_anon_func_text(fd: Stage1AstFuncDecl) -> string {
    let mutable head = "anon" + stage1_ast_type_params_text(fd.ftype_params)
    head = head + stage1_ast_params_text(fd.fparams)
    when fd.fret is {
        Option.some(value: r) => { head = head + " -> " + stage1_ast_type_text(r) }
        Option.none => { }
    }
    return head + " " + stage1_ast_block_text(fd.fbody)
}

// ---------------------------------------------------------------- patterns and bindings

function stage1_ast_pattern_text(pat: Stage1AstPattern) -> string {
    when pat is {
        Stage1AstPattern.p_wild => { return "_" }
        Stage1AstPattern.p_lit(lit: lit) => { return stage1_ast_literal_text(lit) }
        Stage1AstPattern.p_var(name: n) => { return n }
        Stage1AstPattern.p_qual(segments: segs, args: args) => {
            let mutable head = stage1_ast_join_strings(segs, ".")
            when args is {
                Option.some(value: items) => {
                    head = head + "("
                    let mutable i = 0
                    while i < items.length() {
                        if i > 0 then {
                            head = head + ", "
                        }
                        let a = items[i]
                        when a.pat_name is {
                            Option.some(value: name) => { head = head + name + ": " }
                            Option.none => { }
                        }
                        head = head + stage1_ast_pattern_text(a.pat_value)
                        i += 1
                    }
                    head = head + ")"
                }
                Option.none => { }
            }
            return head
        }
        Stage1AstPattern.p_type(ty: ty, name: nm) => {
            let mutable head = "type " + stage1_ast_type_text(ty)
            when nm is {
                Option.some(value: n) => { head = head + " named " + n }
                Option.none => { }
            }
            return head
        }
        Stage1AstPattern.p_tuple(items: items) => {
            let mutable out = new_string_builder()
            out.append("(")
            let mutable i = 0
            while i < items.length() {
                if i > 0 then {
                    out.append(", ")
                }
                out.append(stage1_ast_pattern_text(items[i]))
                i += 1
            }
            out.append(")")
            return out.to_string()
        }
    }
    return "?"
}

function stage1_ast_binding_text(binding: Stage1AstBinding) -> string {
    when binding is {
        Stage1AstBinding.b_name(name: n) => { return n }
        Stage1AstBinding.b_wild => { return "_" }
        Stage1AstBinding.b_tuple(items: items) => {
            let mutable out = new_string_builder()
            out.append("(")
            let mutable i = 0
            while i < items.length() {
                if i > 0 then {
                    out.append(", ")
                }
                out.append(stage1_ast_binding_text(items[i]))
                i += 1
            }
            out.append(")")
            return out.to_string()
        }
    }
    return "?"
}

function stage1_ast_join_patterns(items: [Stage1AstPattern], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(stage1_ast_pattern_text(items[i]))
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- inline statement / block text

function stage1_ast_block_text(stmts: [Stage1AstStmt]) -> string {
    if stmts.length() == 0 then {
        return "{{ }}"
    }
    let mutable out = new_string_builder()
    out.append("{{ ")
    let mutable i = 0
    while i < stmts.length() {
        if i > 0 then {
            out.append("; ")
        }
        out.append(stage1_ast_stmt_text(stmts[i]))
        i += 1
    }
    out.append(" }}")
    return out.to_string()
}

function stage1_ast_stmt_text(stmt: Stage1AstStmt) -> string {
    when stmt.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: mut, binding: binding, ty: ty, value: value) => {
            let mutable head = "let "
            if mut then {
                head = head + "mutable "
            }
            head = head + stage1_ast_binding_text(binding)
            when ty is {
                Option.some(value: t) => { head = head + ": " + stage1_ast_type_text(t) }
                Option.none => { }
            }
            return head + " = " + stage1_ast_expr_text(value)
        }
        Stage1AstStmtDesc.s_assign(target: target, op: op, value: value) => {
            return stage1_ast_expr_text(target) + " " + op + " " + stage1_ast_expr_text(value)
        }
        Stage1AstStmtDesc.s_expr(value: value) => {
            return stage1_ast_expr_text(value)
        }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            let mutable head = "if " + stage1_ast_expr_text(cond) + " then " + stage1_ast_block_text(then_block)
            when else_block is {
                Option.some(value: eb) => { head = head + " else " + stage1_ast_block_text(eb) }
                Option.none => { }
            }
            return head
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            return "while " + stage1_ast_expr_text(cond) + " " + stage1_ast_block_text(body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            return "loop " + stage1_ast_block_text(body)
        }
        Stage1AstStmtDesc.s_labeled(label: label, inner: inner) => {
            return label + ": " + stage1_ast_stmt_text(inner)
        }
        Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
            let mutable head = "for " + stage1_ast_join_strings(bindings, ", ") + " in "
            head = head + stage1_ast_expr_text(iterable) + " " + stage1_ast_block_text(body)
            return head
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            let mutable out = new_string_builder()
            out.append("when ")
            out.append(stage1_ast_expr_text(subject))
            out.append(" is {{ ")
            let mutable i = 0
            while i < arms.length() {
                if i > 0 then {
                    out.append("; ")
                }
                let arm = arms[i]
                out.append(stage1_ast_join_patterns(arm.arm_patterns, ", "))
                when arm.arm_guard is {
                    Option.some(value: guard) => {
                        out.append(" if ")
                        out.append(stage1_ast_expr_text(guard))
                    }
                    Option.none => { }
                }
                out.append(" => ")
                out.append(stage1_ast_block_text(arm.arm_body))
                i += 1
            }
            out.append(" }}")
            return out.to_string()
        }
        Stage1AstStmtDesc.s_break(label: label) => {
            when label is {
                Option.some(value: l) => { return "break " + l }
                Option.none => { return "break" }
            }
            return "break"
        }
        Stage1AstStmtDesc.s_continue(label: label) => {
            when label is {
                Option.some(value: l) => { return "continue " + l }
                Option.none => { return "continue" }
            }
            return "continue"
        }
        Stage1AstStmtDesc.s_return(value: value) => {
            when value is {
                Option.some(value: v) => { return "return " + stage1_ast_expr_text(v) }
                Option.none => { return "return" }
            }
            return "return"
        }
        Stage1AstStmtDesc.s_throw(value: value) => {
            return "throw " + stage1_ast_expr_text(value)
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            let mutable out = new_string_builder()
            out.append("try ")
            out.append(stage1_ast_block_text(body))
            let mutable i = 0
            while i < catches.length() {
                let c = catches[i]
                out.append(" catch")
                when c.catch_name is {
                    Option.some(value: n) => {
                        out.append(" ")
                        out.append(n)
                    }
                    Option.none => { }
                }
                when c.catch_type is {
                    Option.some(value: t) => {
                        out.append(": ")
                        out.append(stage1_ast_type_text(t))
                    }
                    Option.none => { }
                }
                out.append(" ")
                out.append(stage1_ast_block_text(c.catch_body))
                i += 1
            }
            when finally_block is {
                Option.some(value: fb) => {
                    out.append(" finally ")
                    out.append(stage1_ast_block_text(fb))
                }
                Option.none => { }
            }
            return out.to_string()
        }
        Stage1AstStmtDesc.s_concurrently(body: body) => {
            return "concurrently " + stage1_ast_block_text(body)
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            let mutable out = new_string_builder()
            out.append("wait for any {{ ")
            let mutable i = 0
            while i < clauses.length() {
                if i > 0 then {
                    out.append("; ")
                }
                let c = clauses[i]
                when c.wait_binding is {
                    Option.some(value: pat) => {
                        out.append("let ")
                        out.append(stage1_ast_pattern_text(pat))
                        out.append(" = ")
                    }
                    Option.none => { }
                }
                out.append(stage1_ast_expr_text(c.wait_expr))
                out.append(" => ")
                out.append(stage1_ast_block_text(c.wait_body))
                i += 1
            }
            out.append(" }}")
            return out.to_string()
        }
    }
    return "?"
}

// ---------------------------------------------------------------- declaration / block dump

function stage1_ast_indent(mutable out: StringBuilder, depth: integer) {
    let mutable i = 0
    while i < depth {
        out.append("  ")
        i += 1
    }
}

function stage1_ast_emit_line(mutable out: StringBuilder, depth: integer, text: string) {
    stage1_ast_indent(out, depth)
    out.append(text)
    out.append("\n")
}

function stage1_ast_dump_stmt(mutable out: StringBuilder, depth: integer, stmt: Stage1AstStmt) {
    when stmt.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: _m, binding: _b, ty: _t, value: _v) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_assign(target: _target, op: _op, value: _value) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_expr(value: _value) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_break(label: _label) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_continue(label: _label) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_return(value: _value) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_throw(value: _value) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            stage1_ast_emit_line(out, depth, "if " + stage1_ast_expr_text(cond) + " then")
            stage1_ast_dump_block(out, depth + 1, then_block)
            when else_block is {
                Option.some(value: eb) => {
                    stage1_ast_emit_line(out, depth, "else")
                    stage1_ast_dump_block(out, depth + 1, eb)
                }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            stage1_ast_emit_line(out, depth, "while " + stage1_ast_expr_text(cond))
            stage1_ast_dump_block(out, depth + 1, body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            stage1_ast_emit_line(out, depth, "loop")
            stage1_ast_dump_block(out, depth + 1, body)
        }
        Stage1AstStmtDesc.s_labeled(label: label, inner: inner) => {
            stage1_ast_emit_line(out, depth, "label " + label + ":")
            stage1_ast_dump_stmt(out, depth + 1, inner)
        }
        Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
            stage1_ast_emit_line(out, depth,
                "for " + stage1_ast_join_strings(bindings, ", ") + " in " + stage1_ast_expr_text(iterable))
            stage1_ast_dump_block(out, depth + 1, body)
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            stage1_ast_emit_line(out, depth, "when " + stage1_ast_expr_text(subject) + " is")
            let mutable i = 0
            while i < arms.length() {
                let arm = arms[i]
                let mutable head = stage1_ast_join_patterns(arm.arm_patterns, ", ")
                when arm.arm_guard is {
                    Option.some(value: guard) => {
                        head = head + " if " + stage1_ast_expr_text(guard)
                    }
                    Option.none => { }
                }
                stage1_ast_emit_line(out, depth + 1, head + " =>")
                stage1_ast_dump_block(out, depth + 2, arm.arm_body)
                i += 1
            }
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            stage1_ast_emit_line(out, depth, "try")
            stage1_ast_dump_block(out, depth + 1, body)
            let mutable i = 0
            while i < catches.length() {
                let c = catches[i]
                let mutable head = "catch"
                when c.catch_name is {
                    Option.some(value: n) => { head = head + " " + n }
                    Option.none => { }
                }
                when c.catch_type is {
                    Option.some(value: t) => { head = head + ": " + stage1_ast_type_text(t) }
                    Option.none => { }
                }
                stage1_ast_emit_line(out, depth, head)
                stage1_ast_dump_block(out, depth + 1, c.catch_body)
                i += 1
            }
            when finally_block is {
                Option.some(value: fb) => {
                    stage1_ast_emit_line(out, depth, "finally")
                    stage1_ast_dump_block(out, depth + 1, fb)
                }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_concurrently(body: body) => {
            stage1_ast_emit_line(out, depth, "concurrently")
            stage1_ast_dump_block(out, depth + 1, body)
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            stage1_ast_emit_line(out, depth, "wait for any")
            let mutable i = 0
            while i < clauses.length() {
                let c = clauses[i]
                let mutable head = ""
                when c.wait_binding is {
                    Option.some(value: pat) => {
                        head = "let " + stage1_ast_pattern_text(pat) + " = "
                    }
                    Option.none => { }
                }
                head = head + stage1_ast_expr_text(c.wait_expr) + " =>"
                stage1_ast_emit_line(out, depth + 1, head)
                stage1_ast_dump_block(out, depth + 2, c.wait_body)
                i += 1
            }
        }
    }
}

function stage1_ast_dump_block(mutable out: StringBuilder, depth: integer, stmts: [Stage1AstStmt]) {
    if stmts.length() == 0 then {
        stage1_ast_emit_line(out, depth, "(empty)")
        return
    }
    let mutable i = 0
    while i < stmts.length() {
        stage1_ast_dump_stmt(out, depth, stmts[i])
        i += 1
    }
}

function stage1_ast_dump_function(mutable out: StringBuilder, depth: integer, keyword: string, fd: Stage1AstFuncDecl) {
    stage1_ast_emit_line(out, depth, stage1_ast_func_head_text(fd, keyword))
    stage1_ast_dump_block(out, depth + 1, fd.fbody)
}

function stage1_ast_dump_decl(mutable out: StringBuilder, depth: integer, decl: Stage1AstDecl) {
    when decl is {
        Stage1AstDecl.d_module(name: n, pos: _p) => {
            stage1_ast_emit_line(out, depth, "module " + n)
        }
        Stage1AstDecl.d_import(path: path, alias_name: alias_val, pos: _p) => {
            let mutable head = "import " + path
            when alias_val is {
                Option.some(value: a) => { head = head + " as " + a }
                Option.none => { }
            }
            stage1_ast_emit_line(out, depth, head)
        }
        Stage1AstDecl.d_newtype(name: n, type_params: tps, ty: ty, pos: _p) => {
            stage1_ast_emit_line(out, depth,
                "newtype " + n + stage1_ast_type_params_text(tps) + " = " + stage1_ast_type_text(ty))
        }
        Stage1AstDecl.d_alias(name: n, type_params: tps, ty: ty, pos: _p) => {
            stage1_ast_emit_line(out, depth,
                "alias " + n + stage1_ast_type_params_text(tps) + " = " + stage1_ast_type_text(ty))
        }
        Stage1AstDecl.d_constant(name: n, ty: ty, value: value, pos: _p) => {
            let mutable head = "constant " + n
            when ty is {
                Option.some(value: t) => { head = head + ": " + stage1_ast_type_text(t) }
                Option.none => { }
            }
            head = head + " = " + stage1_ast_expr_text(value)
            stage1_ast_emit_line(out, depth, head)
        }
        Stage1AstDecl.d_global_asm(template: template, pos: _p) => {
            stage1_ast_emit_line(out, depth,
                "global_asm(\"" + stage1_ast_escape(template) + "\")")
        }
        Stage1AstDecl.d_function(value: fd) => {
            stage1_ast_dump_function(out, depth, "function", fd)
        }
        Stage1AstDecl.d_record(value: rd) => {
            let mutable head = "record " + rd.rec_name + stage1_ast_type_params_text(rd.rec_type_params)
            if rd.rec_export then {
                head = "export " + head
            }
            stage1_ast_emit_line(out, depth, head)
            let mutable i = 0
            while i < rd.rec_fields.length() {
                let f = rd.rec_fields[i]
                stage1_ast_emit_line(out, depth + 1,
                    "field " + f.fld_name + ": " + stage1_ast_type_text(f.fld_type))
                i += 1
            }
            let mutable j = 0
            while j < rd.rec_methods.length() {
                stage1_ast_dump_function(out, depth + 1, "method", rd.rec_methods[j])
                j += 1
            }
        }
        Stage1AstDecl.d_choice(value: cd) => {
            let mutable head = "choice " + cd.choice_name + stage1_ast_type_params_text(cd.choice_type_params)
            if cd.choice_export then {
                head = "export " + head
            }
            stage1_ast_emit_line(out, depth, head)
            let mutable i = 0
            while i < cd.choice_variants.length() {
                let v = cd.choice_variants[i]
                let mutable line = "variant " + v.var_name
                if v.var_fields.length() > 0 then {
                    line = line + "("
                    let mutable j = 0
                    while j < v.var_fields.length() {
                        if j > 0 then {
                            line = line + ", "
                        }
                        let f = v.var_fields[j]
                        line = line + f.fld_name + ": " + stage1_ast_type_text(f.fld_type)
                        j += 1
                    }
                    line = line + ")"
                }
                stage1_ast_emit_line(out, depth + 1, line)
                i += 1
            }
        }
        Stage1AstDecl.d_interface(value: idf) => {
            let mutable head = "interface " + idf.iface_name + stage1_ast_type_params_text(idf.iface_type_params)
            if idf.iface_export then {
                head = "export " + head
            }
            stage1_ast_emit_line(out, depth, head)
            let mutable i = 0
            while i < idf.iface_methods.length() {
                let entry = idf.iface_methods[i]
                let (m, _mpos) = entry
                stage1_ast_emit_line(out, depth + 1, stage1_ast_func_head_text(m, "method"))
                i += 1
            }
        }
    }
}

function stage1_ast_dump(program: Stage1AstProgram) -> string {
    let mutable out = new_string_builder()
    when program.module_name is {
        Option.some(value: m) => { out.append("program module=" + m + "\n") }
        Option.none => { out.append("program\n") }
    }
    let mutable i = 0
    while i < program.declarations.length() {
        stage1_ast_dump_decl(out, 1, program.declarations[i])
        i += 1
    }
    return out.to_string()
}

// ---- end bundled copy of src/stage1_ast.x ----

// ---- begin bundled copy of src/stage1_parser.x ----
// X stage1 self-hosting compiler: recursive-descent parser (module stage1_parser)
//
// A from-scratch X port of the core subset of compiler/lib/parser.ml.  It
// consumes the raw token stream from stage1_lexer, applies the stage1_layout
// pass (newline -> statement separator, `;`, brace/paren rules) and builds
// Stage1AstProgram values from stage1_ast.
//
// Public API:
//   stage1_parser_parse(source) -> Result<Stage1AstProgram, Stage1ParseError>
//   stage1_parser_parse_program_tokens(tokens) -> Stage1AstProgram
//
// Errors carry 1-based line and UTF-8 byte column (plus scalar offset) of the
// offending token and a stage0-style diagnostic message such as:
//   expected keyword `then` here, but found `{`
//
// Inline `asm(...)` / `naked_asm(...)` expressions and top-level `asm`
// declarations are parsed into the same shapes as OCaml parser.ml; string
// interpolation is parsed by recursively lexing/laying-out the fragment and
// offsetting its token positions.



record Stage1ParseError {
    message: string,
    line: integer,
    column: integer,
    offset: integer,
}

record Stage1ParserState {
    tokens: [Stage1Token],
    index: integer,
    stop_is: boolean,
}

record Stage1ParserTopDecl {
    decl: Stage1AstDecl,
    exported_name: Option<string>,
}

// ---------------------------------------------------------------- state and token helpers

function stage1_parser_fail_token(t: Stage1Token, message: string) {
    throw Stage1ParseError(message: message, line: t.line, column: t.column, offset: t.offset)
}

function stage1_parser_fail(p: Stage1ParserState, message: string) {
    stage1_parser_fail_token(stage1_parser_peek(p), message)
}

function stage1_parser_peek(p: Stage1ParserState) -> Stage1Token {
    let count = p.tokens.length()
    if count <= 0 then {
        return Stage1Token(kind: Stage1TokenKind.eof, line: 1, column: 1, offset: 0)
    }
    if p.index >= count then {
        return p.tokens[count - 1]
    }
    return p.tokens[p.index]
}

function stage1_parser_peek_n(p: Stage1ParserState, n: integer) -> Stage1Token {
    let count = p.tokens.length()
    if count <= 0 then {
        return Stage1Token(kind: Stage1TokenKind.eof, line: 1, column: 1, offset: 0)
    }
    let j = p.index + n
    if j < count then {
        return p.tokens[j]
    }
    return p.tokens[count - 1]
}

function stage1_parser_advance(mutable p: Stage1ParserState) -> Stage1Token {
    let t = stage1_parser_peek(p)
    let count = p.tokens.length()
    if p.index < count - 1 then {
        p.index += 1
    }
    return t
}

function stage1_parser_token_is_op(t: Stage1Token, text: string) -> boolean {
    when t.kind is {
        Stage1TokenKind.operator(op) => { return op == text }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_kw(t: Stage1Token, word: string) -> boolean {
    when t.kind is {
        Stage1TokenKind.keyword(kw) => { return kw == word }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_ident(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.identifier(name: _) => { return true }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_sep(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.statement_separator => { return true }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_eof(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.eof => { return true }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_underscore(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.underscore => { return true }
        _ => { }
    }
    return false
}

function stage1_parser_token_ident_name(t: Stage1Token) -> Option<string> {
    when t.kind is {
        Stage1TokenKind.identifier(name: n) => { return Option.some(value: n) }
        _ => { }
    }
    return Option.none
}

function stage1_parser_token_member_name(t: Stage1Token) -> Option<string> {
    when t.kind is {
        Stage1TokenKind.identifier(name: n) => { return Option.some(value: n) }
        Stage1TokenKind.keyword(name: n) => { return Option.some(value: n) }
        _ => { }
    }
    return Option.none
}

function stage1_parser_peek_operator(p: Stage1ParserState) -> Option<string> {
    when stage1_parser_peek(p).kind is {
        Stage1TokenKind.operator(text: op) => { return Option.some(value: op) }
        _ => { }
    }
    return Option.none
}

function stage1_parser_token_literal_start(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.integer_literal(value: _) => { return true }
        Stage1TokenKind.float_literal(value: _) => { return true }
        Stage1TokenKind.character_literal(value: _) => { return true }
        Stage1TokenKind.string_literal(fragments: _) => { return true }
        Stage1TokenKind.raw_string_literal(value: _) => { return true }
        Stage1TokenKind.keyword(name: n) => {
            if n == "true" or n == "false" or n == "none" then { return true }
        }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_loop_keyword(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.keyword(name: n) => {
            if n == "while" or n == "loop" or n == "for" then { return true }
        }
        _ => { }
    }
    return false
}

function stage1_parser_is_op(p: Stage1ParserState, text: string) -> boolean {
    return stage1_parser_token_is_op(stage1_parser_peek(p), text)
}

function stage1_parser_is_kw(p: Stage1ParserState, word: string) -> boolean {
    return stage1_parser_token_is_kw(stage1_parser_peek(p), word)
}

function stage1_parser_is_ident(p: Stage1ParserState) -> boolean {
    return stage1_parser_token_is_ident(stage1_parser_peek(p))
}

function stage1_parser_is_sep(p: Stage1ParserState) -> boolean {
    return stage1_parser_token_is_sep(stage1_parser_peek(p))
}

function stage1_parser_is_eof(p: Stage1ParserState) -> boolean {
    return stage1_parser_token_is_eof(stage1_parser_peek(p))
}

function stage1_parser_unexpected(p: Stage1ParserState, expected: string) {
    let t = stage1_parser_peek(p)
    stage1_parser_fail_token(t,
        "expected " + expected + " here, but found " + stage1_token_describe(t))
}

function stage1_parser_expect_op(mutable p: Stage1ParserState, text: string) {
    if stage1_parser_is_op(p, text) then {
        stage1_parser_advance(p)
    } else {
        stage1_parser_unexpected(p, "`" + text + "`")
    }
}

function stage1_parser_expect_kw(mutable p: Stage1ParserState, word: string) {
    if stage1_parser_is_kw(p, word) then {
        stage1_parser_advance(p)
    } else {
        stage1_parser_unexpected(p, "keyword `" + word + "`")
    }
}

function stage1_parser_expect_ident(mutable p: Stage1ParserState) -> string {
    when stage1_parser_peek(p).kind is {
        Stage1TokenKind.identifier(name: n) => {
            stage1_parser_advance(p)
            return n
        }
        _ => { }
    }
    stage1_parser_unexpected(p, "an identifier")
    return ""
}

function stage1_parser_expect_member_name(mutable p: Stage1ParserState) -> string {
    when stage1_parser_peek(p).kind is {
        Stage1TokenKind.identifier(name: n) => {
            stage1_parser_advance(p)
            return n
        }
        Stage1TokenKind.keyword(name: n) => {
            stage1_parser_advance(p)
            return n
        }
        _ => { }
    }
    stage1_parser_unexpected(p, "a member name")
    return ""
}

function stage1_parser_accept_op(mutable p: Stage1ParserState, text: string) -> boolean {
    if stage1_parser_is_op(p, text) then {
        stage1_parser_advance(p)
        return true
    }
    return false
}

function stage1_parser_accept_kw(mutable p: Stage1ParserState, word: string) -> boolean {
    if stage1_parser_is_kw(p, word) then {
        stage1_parser_advance(p)
        return true
    }
    return false
}

function stage1_parser_skip_seps(mutable p: Stage1ParserState) -> integer {
    let mutable n = 0
    while stage1_parser_token_is_sep(stage1_parser_peek(p)) {
        stage1_parser_advance(p)
        n += 1
    }
    return n
}

function stage1_parser_skip_seps_and_commas(mutable p: Stage1ParserState) {
    let mutable running = true
    while running {
        if stage1_parser_token_is_sep(stage1_parser_peek(p)) or stage1_parser_is_op(p, ",") then {
            stage1_parser_advance(p)
        } else {
            running = false
        }
    }
}

function stage1_parser_require_sep(mutable p: Stage1ParserState, what: string) {
    if stage1_parser_token_is_sep(stage1_parser_peek(p)) then {
        stage1_parser_skip_seps(p)
    } else if stage1_parser_token_is_eof(stage1_parser_peek(p)) then {
        // EOF acts as an implicit trailing separator.
    } else if stage1_parser_is_op(p, "}}") then {
        // `}` closes the enclosing block or declaration.
    } else {
        stage1_parser_unexpected(p, "a new line or `;` after " + what)
    }
}

function stage1_parser_pos_of_token(t: Stage1Token) -> Stage1AstPos {
    return stage1_ast_pos(t.line, t.column)
}

function stage1_parser_expect_gt(mutable p: Stage1ParserState) {
    if stage1_parser_is_op(p, ">") then {
        stage1_parser_advance(p)
    } else if stage1_parser_is_op(p, ">>") then {
        // Split `>>` by leaving one `>` in place for the enclosing type list.
        let t = stage1_parser_peek(p)
        p.tokens[p.index] = Stage1Token(
            kind: Stage1TokenKind.operator(text: ">"),
            line: t.line, column: t.column, offset: t.offset)
    } else if stage1_parser_is_op(p, ">=") then {
        stage1_parser_fail(p, "expected `>` to close the type arguments, found `>=`")
    } else {
        stage1_parser_unexpected(p, "`>` to close type arguments")
    }
}

// ---------------------------------------------------------------- string interpolation

function stage1_parser_adjusted_line(tok_line: integer, base_line: integer) -> integer {
    if tok_line == 1 then {
        return base_line
    }
    return base_line + tok_line - 1
}

function stage1_parser_adjusted_column(tok_line: integer, tok_column: integer, base_column: integer) -> integer {
    if tok_line == 1 then {
        return base_column + tok_column - 1
    }
    return tok_column
}

function stage1_parser_adjust_tokens(tokens: [Stage1Token], base_line: integer, base_column: integer, base_offset: integer) -> [Stage1Token] {
    let mutable out: [Stage1Token] = []
    let mutable i = 0
    while i < tokens.length() {
        let tok = tokens[i]
        let new_line = stage1_parser_adjusted_line(tok.line, base_line)
        let new_col = stage1_parser_adjusted_column(tok.line, tok.column, base_column)
        out.push(Stage1Token(kind: tok.kind, line: new_line, column: new_col, offset: base_offset + tok.offset))
        i += 1
    }
    return out
}

function stage1_parser_parse_interpolation(source: string, base_line: integer, base_column: integer, base_offset: integer) -> Stage1AstExpr {
    when stage1_lexer_tokenize(source) is {
        Result.ok(value: raw) => {
            let laid = stage1_layout_apply_layout(raw)
            let adjusted = stage1_parser_adjust_tokens(laid, base_line, base_column, base_offset)
            let mutable sub = Stage1ParserState(tokens: adjusted, index: 0, stop_is: false)
            stage1_parser_skip_seps(sub)
            let expr = stage1_parser_parse_expr(sub)
            stage1_parser_skip_seps(sub)
            if not stage1_parser_is_eof(sub) then {
                stage1_parser_unexpected(sub, "the end of the interpolated expression")
            }
            return expr
        }
        Result.error(problem: e) => {
            let new_line = stage1_parser_adjusted_line(e.line, base_line)
            let new_col = stage1_parser_adjusted_column(e.line, e.column, base_column)
            throw Stage1ParseError(
                message: e.message,
                line: new_line,
                column: new_col,
                offset: base_offset + e.offset)
        }
    }
    throw Stage1ParseError(message: "unreachable", line: base_line, column: base_column, offset: base_offset)
}

function stage1_parser_parse_string_frags(fragments: [Stage1StringFragment]) -> [Stage1AstStrFrag] {
    let mutable out: [Stage1AstStrFrag] = []
    let mutable i = 0
    while i < fragments.length() {
        when fragments[i] is {
            Stage1StringFragment.literal(text: text) => {
                out.push(Stage1AstStrFrag.str_lit(text: text))
            }
            Stage1StringFragment.interpolation(source: src, line: ln, column: col, offset: off) => {
                let expr = stage1_parser_parse_interpolation(src, ln, col, off)
                out.push(Stage1AstStrFrag.str_interp(expr: expr))
            }
        }
        i += 1
    }
    return out
}

function stage1_parser_parse_literal_token(t: Stage1Token) -> Stage1AstLiteral {
    when t.kind is {
        Stage1TokenKind.integer_literal(value: v) => {
            return Stage1AstLiteral.int_lit(value: v)
        }
        Stage1TokenKind.float_literal(value: v) => {
            return Stage1AstLiteral.float_lit(value: v)
        }
        Stage1TokenKind.character_literal(value: c) => {
            return Stage1AstLiteral.char_lit(value: c)
        }
        Stage1TokenKind.string_literal(fragments: fs) => {
            return Stage1AstLiteral.string_lit(fragments: stage1_parser_parse_string_frags(fs))
        }
        Stage1TokenKind.raw_string_literal(value: s) => {
            return Stage1AstLiteral.raw_string_lit(value: s)
        }
        Stage1TokenKind.keyword(name: k) => {
            if k == "true" then {
                return Stage1AstLiteral.bool_lit(value: true)
            }
            if k == "false" then {
                return Stage1AstLiteral.bool_lit(value: false)
            }
            if k == "none" then {
                return Stage1AstLiteral.none_lit
            }
        }
        _ => { }
    }
    throw Stage1ParseError(message: "expected a literal", line: t.line, column: t.column, offset: t.offset)
}

// ---------------------------------------------------------------- type expressions

function stage1_parser_is_basic_type(name: string) -> boolean {
    return name == "integer" or name == "float" or name == "boolean" or name == "character" or name == "string" or name == "unit"
}

function stage1_parser_parse_array_length(mutable p: Stage1ParserState) -> integer {
    when stage1_parser_peek(p).kind is {
        Stage1TokenKind.integer_literal(value: v) => {
            if v >= 0 then {
                stage1_parser_advance(p)
                return v
            }
        }
        _ => { }
    }
    stage1_parser_unexpected(p, "an integer array length")
    return 0
}

function stage1_parser_parse_type(mutable p: Stage1ParserState) -> Stage1AstTyp {
    let first = stage1_parser_parse_primary_type(p)
    let mutable items: [Stage1AstTyp] = [first]
    while stage1_parser_accept_op(p, "|") {
        items.push(stage1_parser_parse_primary_type(p))
    }
    if items.length() == 1 then {
        return items[0]
    }
    return Stage1AstTyp.union_of(items: items)
}

function stage1_parser_parse_type_list(mutable p: Stage1ParserState, closer: string) -> [Stage1AstTyp] {
    let mutable args: [Stage1AstTyp] = []
    if stage1_parser_is_op(p, closer) then {
        return args
    }
    let mutable running = true
    while running {
        args.push(stage1_parser_parse_type(p))
        if stage1_parser_accept_op(p, ",") then {
            if stage1_parser_is_op(p, closer) then {
                running = false
            }
        } else {
            running = false
        }
    }
    return args
}

function stage1_parser_parse_primary_type(mutable p: Stage1ParserState) -> Stage1AstTyp {
    if stage1_parser_is_kw(p, "function") then {
        stage1_parser_advance(p)
        stage1_parser_expect_op(p, "(")
        let args = stage1_parser_parse_type_list(p, ")")
        stage1_parser_expect_op(p, ")")
        let mutable ret: Stage1AstTyp = Stage1AstTyp.basic(name: "unit")
        if stage1_parser_accept_op(p, "->") then {
            ret = stage1_parser_parse_type(p)
        }
        return Stage1AstTyp.func_of(args: args, ret: ret)
    }
    if stage1_parser_is_op(p, "(") then {
        stage1_parser_advance(p)
        if stage1_parser_accept_op(p, ")") then {
            return Stage1AstTyp.basic(name: "unit")
        }
        let first = stage1_parser_parse_type(p)
        if stage1_parser_accept_op(p, ",") then {
            let mutable items: [Stage1AstTyp] = [first]
            let mutable running = true
            while running {
                if stage1_parser_is_op(p, ")") then {
                    running = false
                } else {
                    items.push(stage1_parser_parse_type(p))
                    if not stage1_parser_accept_op(p, ",") then {
                        running = false
                    }
                }
            }
            stage1_parser_expect_op(p, ")")
            return Stage1AstTyp.tuple_of(items: items)
        }
        stage1_parser_expect_op(p, ")")
        return first
    }
    if stage1_parser_is_op(p, "[") then {
        stage1_parser_advance(p)
        let elem = stage1_parser_parse_type(p)
        if stage1_parser_accept_op(p, ";") then {
            let length = stage1_parser_parse_array_length(p)
            stage1_parser_expect_op(p, "]")
            return Stage1AstTyp.array_of(elem: elem, length: length)
        }
        stage1_parser_expect_op(p, "]")
        return Stage1AstTyp.list_of(elem: elem)
    }
    if stage1_parser_is_op(p, "{{") then {
        stage1_parser_advance(p)
        let k = stage1_parser_parse_type(p)
        stage1_parser_expect_op(p, ":")
        let v = stage1_parser_parse_type(p)
        stage1_parser_expect_op(p, "}}")
        return Stage1AstTyp.map_of(key: k, value: v)
    }
    let mutable is_channel = false
    when stage1_parser_peek(p).kind is {
        Stage1TokenKind.identifier(name: n) => {
            if n == "Channel" and stage1_parser_token_is_op(stage1_parser_peek_n(p, 1), "<") then {
                is_channel = true
            }
        }
        _ => { }
    }
    if is_channel then {
        stage1_parser_advance(p)
        stage1_parser_expect_op(p, "<")
        let mutable dir: Option<string> = Option.none
        let a = stage1_parser_peek(p)
        let b = stage1_parser_peek_n(p, 1)
        let mutable has_dir = false
        when a.kind is {
            Stage1TokenKind.identifier(name: n) => {
                if (n == "send" or n == "receive") and stage1_parser_token_is_op(b, ":") then {
                    dir = Option.some(value: n)
                    has_dir = true
                }
            }
            _ => { }
        }
        if has_dir then {
            stage1_parser_advance(p)
            stage1_parser_advance(p)
        }
        let elem = stage1_parser_parse_type(p)
        stage1_parser_expect_gt(p)
        return Stage1AstTyp.channel_of(elem: elem, direction: dir)
    }
    if stage1_parser_is_kw(p, "any") then {
        stage1_parser_advance(p)
        return Stage1AstTyp.infer
    }
    let ident_opt = stage1_parser_token_ident_name(stage1_parser_peek(p))
    when ident_opt is {
        Option.some(value: base) => {
            stage1_parser_advance(p)
            let mutable out = new_string_builder()
            out.append(base)
            while stage1_parser_is_op(p, ".") {
                stage1_parser_advance(p)
                let seg = stage1_parser_expect_member_name(p)
                out.append_char('.')
                out.append(seg)
            }
            let full = out.to_string()
            let mutable args: [Stage1AstTyp] = []
            if stage1_parser_is_op(p, "<") then {
                stage1_parser_advance(p)
                args = stage1_parser_parse_type_list(p, ">")
                stage1_parser_expect_gt(p)
            }
            if stage1_parser_is_basic_type(base) and args.length() == 0 then {
                return Stage1AstTyp.basic(name: base)
            }
            return Stage1AstTyp.named(name: full, args: args)
        }
        Option.none => { }
    }
    stage1_parser_unexpected(p, "a type")
    return Stage1AstTyp.infer
}

function stage1_parser_parse_type_params(mutable p: Stage1ParserState) -> [string] {
    let mutable names: [string] = []
    if stage1_parser_accept_op(p, "<") then {
        let mutable running = true
        while running and not stage1_parser_is_op(p, ">") and not stage1_parser_is_op(p, ">>") {
            names.push(stage1_parser_expect_ident(p))
            if not stage1_parser_accept_op(p, ",") then {
                running = false
            }
        }
        stage1_parser_expect_gt(p)
    }
    return names
}

function stage1_parser_parse_where_clause(mutable p: Stage1ParserState) {
    if stage1_parser_accept_kw(p, "where") then {
        let mutable running = true
        while running {
            stage1_parser_expect_ident(p)
            stage1_parser_expect_op(p, ":")
            stage1_parser_parse_type(p)
            if stage1_parser_accept_op(p, ",") then {
                if stage1_parser_is_op(p, "{{") or stage1_parser_is_kw(p, "where") then {
                    running = false
                }
            } else {
                running = false
            }
        }
    }
}

// ---------------------------------------------------------------- expressions

function stage1_parser_make_binary(op: string, left: Stage1AstExpr, right: Stage1AstExpr) -> Stage1AstExpr {
    return Stage1AstExpr(
        desc: Stage1AstExprDesc.e_binary(op: op, left: left, right: right),
        pos: left.pos)
}

function stage1_parser_parse_expr(mutable p: Stage1ParserState) -> Stage1AstExpr {
    return stage1_parser_parse_or(p)
}

function stage1_parser_parse_or(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_and(p)
    while stage1_parser_accept_kw(p, "or") {
        let right = stage1_parser_parse_and(p)
        left = stage1_parser_make_binary("or", left, right)
    }
    return left
}

function stage1_parser_parse_and(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_not(p)
    while stage1_parser_accept_kw(p, "and") {
        let right = stage1_parser_parse_not(p)
        left = stage1_parser_make_binary("and", left, right)
    }
    return left
}

function stage1_parser_parse_not(mutable p: Stage1ParserState) -> Stage1AstExpr {
    if stage1_parser_is_kw(p, "not") then {
        let t = stage1_parser_advance(p)
        let operand = stage1_parser_parse_not(p)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_unary(op: "not", operand: operand),
            pos: stage1_parser_pos_of_token(t))
    }
    return stage1_parser_parse_comparison(p)
}

function stage1_parser_parse_comparison(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let left = stage1_parser_parse_range(p)
    if stage1_parser_is_kw(p, "is") and not p.stop_is then {
        stage1_parser_advance(p)
        let ty = stage1_parser_parse_type(p)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_is(value: left, ty: ty),
            pos: left.pos)
    }
    let t = stage1_parser_peek(p)
    let mutable cmp_op: Option<string> = Option.none
    when t.kind is {
        Stage1TokenKind.operator(text: text) => {
            if text == "==" or text == "!=" or text == "<" or text == "<=" or text == ">" or text == ">=" then {
                cmp_op = Option.some(value: text)
            }
        }
        _ => { }
    }
    when cmp_op is {
        Option.some(value: op) => {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_range(p)
            return stage1_parser_make_binary(op, left, right)
        }
        Option.none => { }
    }
    if stage1_parser_is_kw(p, "in") then {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_range(p)
        return stage1_parser_make_binary("in", left, right)
    }
    return left
}

function stage1_parser_parse_range(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let left = stage1_parser_parse_bitor(p)
    if stage1_parser_is_kw(p, "until") then {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_bitor(p)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_range(start: left, stop: right, inclusive: false),
            pos: left.pos)
    }
    if stage1_parser_is_kw(p, "through") then {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_bitor(p)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_range(start: left, stop: right, inclusive: true),
            pos: left.pos)
    }
    return left
}

function stage1_parser_parse_bitor(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_bitxor(p)
    while stage1_parser_is_op(p, "|") {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_bitxor(p)
        left = stage1_parser_make_binary("|", left, right)
    }
    return left
}

function stage1_parser_parse_bitxor(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_bitand(p)
    while stage1_parser_is_op(p, "^") {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_bitand(p)
        left = stage1_parser_make_binary("^", left, right)
    }
    return left
}

function stage1_parser_parse_bitand(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_shift(p)
    while stage1_parser_is_op(p, "&") {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_shift(p)
        left = stage1_parser_make_binary("&", left, right)
    }
    return left
}

function stage1_parser_parse_shift(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_add(p)
    let mutable running = true
    while running {
        if stage1_parser_is_op(p, "<<") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_add(p)
            left = stage1_parser_make_binary("<<", left, right)
        } else if stage1_parser_is_op(p, ">>") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_add(p)
            left = stage1_parser_make_binary(">>", left, right)
        } else {
            running = false
        }
    }
    return left
}

function stage1_parser_parse_add(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_mul(p)
    let mutable running = true
    while running {
        if stage1_parser_is_op(p, "+") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_mul(p)
            left = stage1_parser_make_binary("+", left, right)
        } else if stage1_parser_is_op(p, "-") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_mul(p)
            left = stage1_parser_make_binary("-", left, right)
        } else {
            running = false
        }
    }
    return left
}

function stage1_parser_parse_mul(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_unary(p)
    let mutable running = true
    while running {
        if stage1_parser_is_op(p, "*") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_unary(p)
            left = stage1_parser_make_binary("*", left, right)
        } else if stage1_parser_is_op(p, "/") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_unary(p)
            left = stage1_parser_make_binary("/", left, right)
        } else if stage1_parser_is_op(p, "%") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_unary(p)
            left = stage1_parser_make_binary("%", left, right)
        } else {
            running = false
        }
    }
    return left
}

function stage1_parser_parse_unary(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let op_opt = stage1_parser_peek_operator(p)
    when op_opt is {
        Option.some(value: op) => {
            if op == "-" or op == "+" or op == "~" then {
                let t = stage1_parser_advance(p)
                let operand = stage1_parser_parse_unary(p)
                return Stage1AstExpr(
                    desc: Stage1AstExprDesc.e_unary(op: op, operand: operand),
                    pos: stage1_parser_pos_of_token(t))
            }
        }
        Option.none => { }
    }
    return stage1_parser_parse_as(p)
}

function stage1_parser_parse_as(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable e = stage1_parser_parse_postfix(p)
    while stage1_parser_accept_kw(p, "as") {
        let ty = stage1_parser_parse_type(p)
        e = Stage1AstExpr(
            desc: Stage1AstExprDesc.e_as(value: e, ty: ty),
            pos: e.pos)
    }
    return e
}

function stage1_parser_parse_postfix(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable e = stage1_parser_parse_primary(p)
    let mutable running = true
    while running {
        if stage1_parser_is_op(p, ".") then {
            stage1_parser_advance(p)
            let name = stage1_parser_expect_member_name(p)
            if stage1_parser_is_op(p, "(") then {
                let args = stage1_parser_parse_arg_list(p)
                e = Stage1AstExpr(
                    desc: Stage1AstExprDesc.e_method_call(receiver: e, name: name, args: args),
                    pos: e.pos)
            } else {
                e = Stage1AstExpr(
                    desc: Stage1AstExprDesc.e_member(receiver: e, name: name),
                    pos: e.pos)
            }
        } else if stage1_parser_is_op(p, "(") then {
            let args = stage1_parser_parse_arg_list(p)
            e = Stage1AstExpr(
                desc: Stage1AstExprDesc.e_call(callee: e, args: args),
                pos: e.pos)
        } else if stage1_parser_is_op(p, "[") then {
            stage1_parser_advance(p)
            e = stage1_parser_parse_index_or_slice(p, e)
        } else {
            running = false
        }
    }
    return e
}

function stage1_parser_parse_index_or_slice(mutable p: Stage1ParserState, target: Stage1AstExpr) -> Stage1AstExpr {
    if stage1_parser_is_op(p, ":") then {
        stage1_parser_advance(p)
        stage1_parser_expect_op(p, "]")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_slice(
                target: target,
                start_kind: Stage1AstSliceStart.slice_start_omitted,
                stop_kind: Stage1AstSliceStop.slice_stop_omitted),
            pos: target.pos)
    }
    if stage1_parser_is_kw(p, "from") then {
        stage1_parser_advance(p)
        let start_expr = stage1_parser_parse_bitor(p)
        let mutable stop: Stage1AstSliceStop = Stage1AstSliceStop.slice_stop_omitted
        if stage1_parser_accept_kw(p, "until") then {
            stop = Stage1AstSliceStop.slice_stop_until(value: stage1_parser_parse_bitor(p))
        } else if stage1_parser_accept_kw(p, "through") then {
            stop = Stage1AstSliceStop.slice_stop_through(value: stage1_parser_parse_bitor(p))
        }
        stage1_parser_expect_op(p, "]")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_slice(
                target: target,
                start_kind: Stage1AstSliceStart.slice_start_from(value: start_expr),
                stop_kind: stop),
            pos: target.pos)
    }
    if stage1_parser_is_kw(p, "until") then {
        stage1_parser_advance(p)
        let stop_expr = stage1_parser_parse_bitor(p)
        stage1_parser_expect_op(p, "]")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_slice(
                target: target,
                start_kind: Stage1AstSliceStart.slice_start_omitted,
                stop_kind: Stage1AstSliceStop.slice_stop_until(value: stop_expr)),
            pos: target.pos)
    }
    if stage1_parser_is_kw(p, "through") then {
        stage1_parser_advance(p)
        let stop_expr = stage1_parser_parse_bitor(p)
        stage1_parser_expect_op(p, "]")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_slice(
                target: target,
                start_kind: Stage1AstSliceStart.slice_start_omitted,
                stop_kind: Stage1AstSliceStop.slice_stop_through(value: stop_expr)),
            pos: target.pos)
    }
    let idx = stage1_parser_parse_bitor(p)
    stage1_parser_expect_op(p, "]")
    return Stage1AstExpr(
        desc: Stage1AstExprDesc.e_index(target: target, index: idx),
        pos: target.pos)
}

function stage1_parser_parse_arg_list(mutable p: Stage1ParserState) -> [Stage1AstCallArg] {
    stage1_parser_expect_op(p, "(")
    let mutable args: [Stage1AstCallArg] = []
    if not stage1_parser_is_op(p, ")") then {
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, ")") then {
                running = false
            } else {
                let mutable arg_name: Option<string> = Option.none
                let first = stage1_parser_peek(p)
                let second = stage1_parser_peek_n(p, 1)
                let label_opt = stage1_parser_token_member_name(first)
                when label_opt is {
                    Option.some(value: label) => {
                        if stage1_parser_token_is_op(second, ":") then {
                            arg_name = Option.some(value: label)
                            stage1_parser_advance(p)
                            stage1_parser_advance(p)
                        }
                    }
                    Option.none => { }
                }
                let value = stage1_parser_parse_expr(p)
                args.push(Stage1AstCallArg(arg_name: arg_name, arg_value: value))
                if stage1_parser_accept_op(p, ",") then {
                    if stage1_parser_is_op(p, ")") then {
                        running = false
                    }
                } else {
                    running = false
                }
            }
        }
    }
    stage1_parser_expect_op(p, ")")
    return args
}

// ---------------------------------------------------------------- inline asm

function stage1_parser_parse_asm_string(mutable p: Stage1ParserState) -> string {
    let t = stage1_parser_peek(p)
    when t.kind is {
        Stage1TokenKind.raw_string_literal(value: text) => {
            stage1_parser_advance(p)
            return text
        }
        Stage1TokenKind.string_literal(fragments: fs) => {
            stage1_parser_advance(p)
            let mutable out = new_string_builder()
            let mutable i = 0
            while i < fs.length() {
                when fs[i] is {
                    Stage1StringFragment.literal(text: part) => {
                        out.append(part)
                    }
                    Stage1StringFragment.interpolation(source: _s, line: _ln, column: _col, offset: _off) => {
                        stage1_parser_fail_token(t,
                            "an asm string literal cannot contain interpolation")
                    }
                }
                i += 1
            }
            return out.to_string()
        }
        _ => { }
    }
    stage1_parser_unexpected(p,
        "an assembly template string (backtick raw string or quoted string)")
    return ""
}

function stage1_parser_parse_asm_operands(mutable p: Stage1ParserState) -> [Stage1AstAsmOperand] {
    stage1_parser_expect_op(p, "[")
    let mutable ops: [Stage1AstAsmOperand] = []
    if not stage1_parser_is_op(p, "]") then {
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, "]") then {
                running = false
            } else {
                let opos = stage1_parser_pos_of_token(stage1_parser_peek(p))
                stage1_parser_expect_op(p, "[")
                let constraint_text = stage1_parser_parse_asm_string(p)
                stage1_parser_expect_op(p, ",")
                let value = stage1_parser_parse_expr(p)
                stage1_parser_expect_op(p, "]")
                ops.push(Stage1AstAsmOperand(
                    ao_constraint: constraint_text,
                    ao_expr: value,
                    ao_pos: opos))
                if stage1_parser_accept_op(p, ",") then {
                    if stage1_parser_is_op(p, "]") then {
                        running = false
                    }
                } else {
                    running = false
                }
            }
        }
    }
    stage1_parser_expect_op(p, "]")
    return ops
}

function stage1_parser_parse_asm_clobbers(mutable p: Stage1ParserState) -> [string] {
    stage1_parser_expect_op(p, "[")
    let mutable xs: [string] = []
    if not stage1_parser_is_op(p, "]") then {
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, "]") then {
                running = false
            } else {
                xs.push(stage1_parser_parse_asm_string(p))
                if stage1_parser_accept_op(p, ",") then {
                    if stage1_parser_is_op(p, "]") then {
                        running = false
                    }
                } else {
                    running = false
                }
            }
        }
    }
    stage1_parser_expect_op(p, "]")
    return xs
}

function stage1_parser_parse_inline_asm(
    mutable p: Stage1ParserState,
    is_naked: boolean,
    start_pos: Stage1AstPos) -> Stage1AstInlineAsm {
    stage1_parser_expect_op(p, "(")
    let template = stage1_parser_parse_asm_string(p)
    let mutable outputs: [Stage1AstAsmOperand] = []
    let mutable inputs: [Stage1AstAsmOperand] = []
    let mutable clobbers: [string] = []
    let mutable seen: [string] = []
    while stage1_parser_accept_op(p, ",") {
        if not stage1_parser_is_op(p, ")") then {
            let t = stage1_parser_peek(p)
            let second = stage1_parser_peek_n(p, 1)
            let mutable handled = false
            when t.kind is {
                Stage1TokenKind.identifier(name: name) => {
                    if stage1_parser_token_is_op(second, ":") and (name == "outputs" or name == "inputs" or name == "clobbers") then {
                        handled = true
                        stage1_parser_advance(p)
                        stage1_parser_advance(p)
                        let mutable duplicate = false
                        let mutable si = 0
                        while si < seen.length() {
                            if seen[si] == name then {
                                duplicate = true
                            }
                            si += 1
                        }
                        if duplicate then {
                            stage1_parser_fail(p,
                                "inline asm `" + name + "` is specified more than once")
                        }
                        seen.push(name)
                        if name == "outputs" then {
                            outputs = stage1_parser_parse_asm_operands(p)
                        } else if name == "inputs" then {
                            inputs = stage1_parser_parse_asm_operands(p)
                        } else {
                            clobbers = stage1_parser_parse_asm_clobbers(p)
                        }
                    }
                }
                _ => { }
            }
            if not handled then {
                stage1_parser_fail_token(t,
                    "expected `outputs:`, `inputs:`, or `clobbers:` in inline asm")
            }
        }
    }
    stage1_parser_expect_op(p, ")")
    return Stage1AstInlineAsm(
        ia_template: template,
        ia_outputs: outputs,
        ia_inputs: inputs,
        ia_clobbers: clobbers,
        ia_naked: is_naked,
        ia_pos: start_pos)
}

function stage1_parser_parse_primary(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let t = stage1_parser_peek(p)
    if stage1_parser_token_literal_start(t) then {
        stage1_parser_advance(p)
        let lit = stage1_parser_parse_literal_token(t)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_lit(lit: lit),
            pos: stage1_parser_pos_of_token(t))
    }
    let mutable is_channel_new = false
    when t.kind is {
        Stage1TokenKind.identifier(name: n) => {
            if n == "Channel" and stage1_parser_token_is_op(stage1_parser_peek_n(p, 1), "<") then {
                is_channel_new = true
            }
        }
        _ => { }
    }
    if is_channel_new then {
        stage1_parser_advance(p)
        stage1_parser_expect_op(p, "<")
        let mutable dir: Option<string> = Option.none
        let a = stage1_parser_peek(p)
        let b = stage1_parser_peek_n(p, 1)
        let mutable has_dir = false
        when a.kind is {
            Stage1TokenKind.identifier(name: n) => {
                if (n == "send" or n == "receive") and stage1_parser_token_is_op(b, ":") then {
                    dir = Option.some(value: n)
                    has_dir = true
                }
            }
            _ => { }
        }
        if has_dir then {
            stage1_parser_advance(p)
            stage1_parser_advance(p)
        }
        let elem = stage1_parser_parse_type(p)
        stage1_parser_expect_gt(p)
        stage1_parser_expect_op(p, "(")
        stage1_parser_expect_op(p, ")")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_channel_new(elem: elem, direction: dir),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_ident(p) then {
        let name = stage1_parser_expect_ident(p)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_var(name: name),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "self") then {
        stage1_parser_advance(p)
        return Stage1AstExpr(desc: Stage1AstExprDesc.e_self, pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_op(p, "(") then {
        stage1_parser_advance(p)
        if stage1_parser_accept_op(p, ")") then {
            return Stage1AstExpr(desc: Stage1AstExprDesc.e_unit, pos: stage1_parser_pos_of_token(t))
        }
        let saved_stop = p.stop_is
        p.stop_is = false
        let first = stage1_parser_parse_expr(p)
        p.stop_is = saved_stop
        if stage1_parser_accept_op(p, ",") then {
            if stage1_parser_is_op(p, ")") then {
                stage1_parser_fail(p, "a one-element tuple with a trailing comma is not part of X; use plain parentheses `(x)` for grouping")
            }
            let mutable items: [Stage1AstExpr] = [first]
            let mutable running = true
            while running {
                if stage1_parser_is_op(p, ")") then {
                    running = false
                } else {
                    items.push(stage1_parser_parse_expr(p))
                    if not stage1_parser_accept_op(p, ",") then {
                        running = false
                    }
                }
            }
            stage1_parser_expect_op(p, ")")
            return Stage1AstExpr(
                desc: Stage1AstExprDesc.e_tuple(items: items),
                pos: stage1_parser_pos_of_token(t))
        }
        stage1_parser_expect_op(p, ")")
        return first
    }
    if stage1_parser_is_op(p, "[") then {
        stage1_parser_advance(p)
        let mutable items: [Stage1AstExpr] = []
        if not stage1_parser_is_op(p, "]") then {
            let mutable running = true
            while running {
                if stage1_parser_is_op(p, "]") then {
                    running = false
                } else {
                    items.push(stage1_parser_parse_expr(p))
                    if stage1_parser_accept_op(p, ",") then {
                        if stage1_parser_is_op(p, "]") then {
                            running = false
                        }
                    } else {
                        running = false
                    }
                }
            }
        }
        stage1_parser_expect_op(p, "]")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_list(items: items),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_op(p, "{{") then {
        stage1_parser_advance(p)
        let mutable entries: [Stage1AstMapEntry] = []
        stage1_parser_skip_seps(p)
        if not stage1_parser_is_op(p, "}}") then {
            let mutable running = true
            while running {
                if stage1_parser_is_op(p, "}}") then {
                    running = false
                } else {
                    let k = stage1_parser_parse_expr(p)
                    stage1_parser_expect_op(p, ":")
                    let v = stage1_parser_parse_expr(p)
                    entries.push(Stage1AstMapEntry(map_key: k, map_value: v))
                    stage1_parser_skip_seps(p)
                    if stage1_parser_accept_op(p, ",") then {
                        stage1_parser_skip_seps(p)
                    } else {
                        running = false
                    }
                }
            }
        }
        stage1_parser_expect_op(p, "}}")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_map(entries: entries),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "function") then {
        stage1_parser_advance(p)
        let no_type_params: [string] = []
        let fd = stage1_parser_parse_function_tail(
            p, "<anonymous>", no_type_params, false, false, false, stage1_parser_pos_of_token(t))
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_anon_func(value: fd),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "asm") or stage1_parser_is_kw(p, "naked_asm") then {
        let is_naked = stage1_parser_is_kw(p, "naked_asm")
        stage1_parser_advance(p)
        let ia = stage1_parser_parse_inline_asm(
            p, is_naked, stage1_parser_pos_of_token(t))
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_inline_asm(value: ia),
            pos: stage1_parser_pos_of_token(t))
    }
    stage1_parser_unexpected(p, "an expression")
    return Stage1AstExpr(
        desc: Stage1AstExprDesc.e_unit,
        pos: stage1_parser_pos_of_token(t))
}

// ---------------------------------------------------------------- bindings and patterns

function stage1_parser_parse_binding(mutable p: Stage1ParserState) -> Stage1AstBinding {
    if stage1_parser_is_ident(p) then {
        let name = stage1_parser_expect_ident(p)
        return Stage1AstBinding.b_name(name: name)
    }
    if stage1_parser_token_is_underscore(stage1_parser_peek(p)) then {
        stage1_parser_advance(p)
        return Stage1AstBinding.b_wild
    }
    if stage1_parser_is_op(p, "(") then {
        stage1_parser_advance(p)
        if stage1_parser_accept_op(p, ")") then {
            stage1_parser_fail(p, "a tuple binding needs at least one name")
        }
        let first = stage1_parser_parse_binding(p)
        if not stage1_parser_accept_op(p, ",") then {
            stage1_parser_expect_op(p, ")")
            return first
        }
        let mutable items: [Stage1AstBinding] = [first]
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, ")") then {
                running = false
            } else {
                items.push(stage1_parser_parse_binding(p))
                if not stage1_parser_accept_op(p, ",") then {
                    running = false
                }
            }
        }
        stage1_parser_expect_op(p, ")")
        return Stage1AstBinding.b_tuple(items: items)
    }
    stage1_parser_unexpected(p, "a binding name")
    return Stage1AstBinding.b_wild
}

function stage1_parser_parse_pattern_args(mutable p: Stage1ParserState) -> [Stage1AstPatArg] {
    stage1_parser_expect_op(p, "(")
    let mutable args: [Stage1AstPatArg] = []
    if not stage1_parser_is_op(p, ")") then {
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, ")") then {
                running = false
            } else {
                let mutable pat_name: Option<string> = Option.none
                let first = stage1_parser_peek(p)
                let second = stage1_parser_peek_n(p, 1)
                let label_opt = stage1_parser_token_member_name(first)
                when label_opt is {
                    Option.some(value: label) => {
                        if stage1_parser_token_is_op(second, ":") then {
                            pat_name = Option.some(value: label)
                            stage1_parser_advance(p)
                            stage1_parser_advance(p)
                        }
                    }
                    Option.none => { }
                }
                let pat = stage1_parser_parse_pattern(p)
                args.push(Stage1AstPatArg(pat_name: pat_name, pat_value: pat))
                if stage1_parser_accept_op(p, ",") then {
                    if stage1_parser_is_op(p, ")") then {
                        running = false
                    }
                } else {
                    running = false
                }
            }
        }
    }
    stage1_parser_expect_op(p, ")")
    return args
}

function stage1_parser_parse_pattern(mutable p: Stage1ParserState) -> Stage1AstPattern {
    let t = stage1_parser_peek(p)
    if stage1_parser_token_is_underscore(t) then {
        stage1_parser_advance(p)
        return Stage1AstPattern.p_wild
    }
    if stage1_parser_token_literal_start(t) then {
        stage1_parser_advance(p)
        let lit = stage1_parser_parse_literal_token(t)
        return Stage1AstPattern.p_lit(lit: lit)
    }
    if stage1_parser_is_kw(p, "type") then {
        stage1_parser_advance(p)
        let ty = stage1_parser_parse_type(p)
        let mutable name_opt: Option<string> = Option.none
        if stage1_parser_accept_kw(p, "named") then {
            name_opt = Option.some(value: stage1_parser_expect_ident(p))
        }
        return Stage1AstPattern.p_type(ty: ty, name: name_opt)
    }
    if stage1_parser_is_op(p, "(") then {
        stage1_parser_advance(p)
        if stage1_parser_accept_op(p, ")") then {
            stage1_parser_fail(p, "an empty pattern `()` is not supported")
        }
        let first = stage1_parser_parse_pattern(p)
        let mutable items: [Stage1AstPattern] = [first]
        if not stage1_parser_accept_op(p, ",") then {
            stage1_parser_expect_op(p, ")")
            return first
        }
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, ")") then {
                running = false
            } else {
                items.push(stage1_parser_parse_pattern(p))
                if not stage1_parser_accept_op(p, ",") then {
                    running = false
                }
            }
        }
        stage1_parser_expect_op(p, ")")
        return Stage1AstPattern.p_tuple(items: items)
    }
    if stage1_parser_token_is_ident(t) then {
        let first = stage1_parser_expect_ident(p)
        if stage1_parser_is_op(p, ".") then {
            let mutable segs: [string] = [first]
            while stage1_parser_accept_op(p, ".") {
                segs.push(stage1_parser_expect_member_name(p))
            }
            let mutable args_opt: Option<[Stage1AstPatArg]> = Option.none
            if stage1_parser_is_op(p, "(") then {
                args_opt = Option.some(value: stage1_parser_parse_pattern_args(p))
            }
            return Stage1AstPattern.p_qual(segments: segs, args: args_opt)
        }
        if stage1_parser_is_op(p, "(") then {
            let args = stage1_parser_parse_pattern_args(p)
            let segs: [string] = [first]
            return Stage1AstPattern.p_qual(segments: segs, args: Option.some(value: args))
        }
        return Stage1AstPattern.p_var(name: first)
    }
    stage1_parser_unexpected(p, "a pattern")
    return Stage1AstPattern.p_wild
}

// ---------------------------------------------------------------- blocks and statements

function stage1_parser_parse_block(mutable p: Stage1ParserState) -> [Stage1AstStmt] {
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps(p)
    let mutable stmts: [Stage1AstStmt] = []
    let mutable running = true
    while running {
        if stage1_parser_accept_op(p, "}}") then {
            running = false
        } else if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this block is not closed; add `}}`")
        } else {
            let s = stage1_parser_parse_stmt(p)
            stmts.push(s)
            if stage1_parser_is_op(p, "}}") or stage1_parser_is_eof(p) then {
                // The next iteration closes the block or reports the error.
            } else {
                let n = stage1_parser_skip_seps(p)
                if n == 0 then {
                    stage1_parser_unexpected(p, "a new line, `;`, or `}}` after this statement")
                }
            }
        }
    }
    return stmts
}

function stage1_parser_assign_op(t: Stage1Token) -> Option<string> {
    when t.kind is {
        Stage1TokenKind.operator(text: op) => {
            if op == "=" or op == "+=" or op == "-=" or op == "*=" or op == "/=" or op == "%=" then {
                return Option.some(value: op)
            }
            if op == "&=" or op == "|=" or op == "^=" or op == "<<=" or op == ">>=" then {
                return Option.some(value: op)
            }
        }
        _ => { }
    }
    return Option.none
}

function stage1_parser_parse_expr_stmt(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    let e = stage1_parser_parse_expr(p)
    let op_opt = stage1_parser_assign_op(stage1_parser_peek(p))
    when op_opt is {
        Option.some(value: op) => {
            stage1_parser_advance(p)
            let value = stage1_parser_parse_expr(p)
            return Stage1AstStmt(
                desc: Stage1AstStmtDesc.s_assign(target: e, op: op, value: value),
                pos: stage1_parser_pos_of_token(t))
        }
        Option.none => { }
    }
    return Stage1AstStmt(
        desc: Stage1AstStmtDesc.s_expr(value: e),
        pos: stage1_parser_pos_of_token(t))
}

function stage1_parser_parse_if(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "if")
    let cond = stage1_parser_parse_expr(p)
    stage1_parser_expect_kw(p, "then")
    let then_block = stage1_parser_parse_block(p)
    let mutable else_block: Option<[Stage1AstStmt]> = Option.none
    if stage1_parser_accept_kw(p, "else") then {
        if stage1_parser_is_kw(p, "if") then {
            let nested = stage1_parser_parse_if(p)
            let items: [Stage1AstStmt] = [nested]
            else_block = Option.some(value: items)
        } else {
            else_block = Option.some(value: stage1_parser_parse_block(p))
        }
    }
    return Stage1AstStmt(
        desc: Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block),
        pos: stage1_parser_pos_of_token(t))
}

function stage1_parser_parse_when_stmt(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "when")
    let saved_stop = p.stop_is
    p.stop_is = true
    let subject = stage1_parser_parse_expr(p)
    p.stop_is = saved_stop
    stage1_parser_expect_kw(p, "is")
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps(p)
    let mutable arms: [Stage1AstWhenArm] = []
    let mutable running = true
    while running {
        if stage1_parser_accept_op(p, "}}") then {
            running = false
        } else if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this `when` block is not closed; add `}}`")
        } else {
            let arm_tok = stage1_parser_peek(p)
            let mutable patterns: [Stage1AstPattern] = [stage1_parser_parse_pattern(p)]
            let mutable pat_running = true
            while pat_running and stage1_parser_accept_op(p, ",") {
                if stage1_parser_is_kw(p, "if") or stage1_parser_is_op(p, "=>") then {
                    pat_running = false
                } else {
                    patterns.push(stage1_parser_parse_pattern(p))
                }
            }
            let mutable guard: Option<Stage1AstExpr> = Option.none
            if stage1_parser_accept_kw(p, "if") then {
                guard = Option.some(value: stage1_parser_parse_expr(p))
            }
            stage1_parser_expect_op(p, "=>")
            let body = stage1_parser_parse_block(p)
            arms.push(Stage1AstWhenArm(
                arm_patterns: patterns,
                arm_guard: guard,
                arm_body: body,
                arm_pos: stage1_parser_pos_of_token(arm_tok)))
            if stage1_parser_is_op(p, "}}") or stage1_parser_is_eof(p) then {
                // The next iteration closes the when block or reports the error.
            } else {
                let n = stage1_parser_skip_seps(p)
                if n == 0 then {
                    stage1_parser_unexpected(p, "a new line, `;`, or `}}` after this `when` branch")
                }
            }
        }
    }
    return Stage1AstStmt(
        desc: Stage1AstStmtDesc.s_when(subject: subject, arms: arms),
        pos: stage1_parser_pos_of_token(t))
}

function stage1_parser_parse_try_stmt(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "try")
    let body = stage1_parser_parse_block(p)
    let mutable catches: [Stage1AstCatchClause] = []
    let mutable finally_opt: Option<[Stage1AstStmt]> = Option.none
    let mutable running = true
    while running {
        if stage1_parser_is_kw(p, "catch") then {
            let cpos_tok = stage1_parser_peek(p)
            stage1_parser_advance(p)
            let mutable catch_name: Option<string> = Option.none
            let mutable catch_type: Option<Stage1AstTyp> = Option.none
            if not stage1_parser_is_op(p, "{{") then {
                if stage1_parser_is_ident(p) then {
                    catch_name = Option.some(value: stage1_parser_expect_ident(p))
                } else if stage1_parser_token_is_underscore(stage1_parser_peek(p)) then {
                    stage1_parser_advance(p)
                }
                if stage1_parser_accept_op(p, ":") then {
                    catch_type = Option.some(value: stage1_parser_parse_type(p))
                }
            }
            let cb = stage1_parser_parse_block(p)
            catches.push(Stage1AstCatchClause(
                catch_name: catch_name,
                catch_type: catch_type,
                catch_body: cb,
                catch_pos: stage1_parser_pos_of_token(cpos_tok)))
        } else if stage1_parser_is_kw(p, "finally") then {
            stage1_parser_advance(p)
            finally_opt = Option.some(value: stage1_parser_parse_block(p))
            running = false
        } else {
            running = false
        }
    }
    return Stage1AstStmt(
        desc: Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_opt),
        pos: stage1_parser_pos_of_token(t))
}

function stage1_parser_parse_wait_stmt(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "wait")
    stage1_parser_expect_kw(p, "for")
    stage1_parser_expect_kw(p, "any")
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps(p)
    let mutable clauses: [Stage1AstWaitClause] = []
    let mutable running = true
    while running {
        if stage1_parser_accept_op(p, "}}") then {
            running = false
        } else if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this `wait for any` block is not closed; add `}}`")
        } else {
            let cpos_tok = stage1_parser_peek(p)
            let mutable binding: Option<Stage1AstPattern> = Option.none
            if stage1_parser_accept_kw(p, "let") then {
                let pat = stage1_parser_parse_pattern(p)
                stage1_parser_expect_op(p, "=")
                binding = Option.some(value: pat)
            }
            let expr = stage1_parser_parse_expr(p)
            stage1_parser_expect_op(p, "=>")
            let body = stage1_parser_parse_block(p)
            clauses.push(Stage1AstWaitClause(
                wait_binding: binding,
                wait_expr: expr,
                wait_body: body,
                wait_pos: stage1_parser_pos_of_token(cpos_tok)))
            if stage1_parser_is_op(p, "}}") or stage1_parser_is_eof(p) then {
                // The next iteration closes the block or reports the error.
            } else {
                let n = stage1_parser_skip_seps(p)
                if n == 0 then {
                    stage1_parser_unexpected(p, "a new line, `;`, or `}}` after this wait clause")
                }
            }
        }
    }
    return Stage1AstStmt(
        desc: Stage1AstStmtDesc.s_wait_any(clauses: clauses),
        pos: stage1_parser_pos_of_token(t))
}

function stage1_parser_parse_stmt(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    if stage1_parser_is_kw(p, "let") then {
        stage1_parser_advance(p)
        let is_mutable = stage1_parser_accept_kw(p, "mutable")
        let binding = stage1_parser_parse_binding(p)
        let mutable ty_opt: Option<Stage1AstTyp> = Option.none
        if stage1_parser_accept_op(p, ":") then {
            ty_opt = Option.some(value: stage1_parser_parse_type(p))
        }
        stage1_parser_expect_op(p, "=")
        let value = stage1_parser_parse_expr(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_let(is_mutable: is_mutable, binding: binding, ty: ty_opt, value: value),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "if") then {
        return stage1_parser_parse_if(p)
    }
    if stage1_parser_is_kw(p, "while") then {
        stage1_parser_advance(p)
        let cond = stage1_parser_parse_expr(p)
        let body = stage1_parser_parse_block(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_while(cond: cond, body: body),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "loop") then {
        stage1_parser_advance(p)
        let body = stage1_parser_parse_block(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_loop(body: body),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "for") then {
        stage1_parser_advance(p)
        let first = stage1_parser_parse_for_name(p)
        let mutable bindings: [string] = [first]
        if stage1_parser_accept_op(p, ",") then {
            bindings.push(stage1_parser_parse_for_name(p))
        }
        stage1_parser_expect_kw(p, "in")
        let iterable = stage1_parser_parse_expr(p)
        let body = stage1_parser_parse_block(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "when") then {
        return stage1_parser_parse_when_stmt(p)
    }
    if stage1_parser_is_kw(p, "break") then {
        stage1_parser_advance(p)
        let mutable label: Option<string> = Option.none
        if stage1_parser_is_ident(p) then {
            label = Option.some(value: stage1_parser_expect_ident(p))
        }
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_break(label: label),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "continue") then {
        stage1_parser_advance(p)
        let mutable label: Option<string> = Option.none
        if stage1_parser_is_ident(p) then {
            label = Option.some(value: stage1_parser_expect_ident(p))
        }
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_continue(label: label),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "return") then {
        stage1_parser_advance(p)
        let mutable value: Option<Stage1AstExpr> = Option.none
        if not (stage1_parser_is_sep(p) or stage1_parser_is_op(p, "}}") or stage1_parser_is_eof(p)) then {
            value = Option.some(value: stage1_parser_parse_expr(p))
        }
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_return(value: value),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "throw") then {
        stage1_parser_advance(p)
        let value = stage1_parser_parse_expr(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_throw(value: value),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "try") then {
        return stage1_parser_parse_try_stmt(p)
    }
    if stage1_parser_is_kw(p, "concurrently") then {
        stage1_parser_advance(p)
        let body = stage1_parser_parse_block(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_concurrently(body: body),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "wait") then {
        return stage1_parser_parse_wait_stmt(p)
    }
    // Labeled loop: Ident `:` while/loop/for ...
    let first_ident = stage1_parser_token_ident_name(t)
    let second = stage1_parser_peek_n(p, 1)
    let third = stage1_parser_peek_n(p, 2)
    let mutable has_label_colon = false
    when first_ident is {
        Option.some(value: _label) => {
            if stage1_parser_token_is_op(second, ":") then {
                has_label_colon = true
            }
        }
        Option.none => { }
    }
    if has_label_colon then {
        if stage1_parser_token_is_loop_keyword(third) then {
            let name = stage1_parser_expect_ident(p)
            stage1_parser_expect_op(p, ":")
            let inner = stage1_parser_parse_stmt(p)
            return Stage1AstStmt(
                desc: Stage1AstStmtDesc.s_labeled(label: name, inner: inner),
                pos: stage1_parser_pos_of_token(t))
        }
        stage1_parser_fail_token(t, "labels belong only before `while`, `loop`, or `for` loops")
    }
    return stage1_parser_parse_expr_stmt(p)
}

function stage1_parser_parse_for_name(mutable p: Stage1ParserState) -> string {
    if stage1_parser_is_ident(p) then {
        return stage1_parser_expect_ident(p)
    }
    if stage1_parser_token_is_underscore(stage1_parser_peek(p)) then {
        stage1_parser_advance(p)
        return "_"
    }
    stage1_parser_unexpected(p, "a loop binding name")
    return ""
}

// ---------------------------------------------------------------- declaration tails

function stage1_parser_parse_param_list(mutable p: Stage1ParserState) -> [Stage1AstParam] {
    stage1_parser_expect_op(p, "(")
    let mutable params: [Stage1AstParam] = []
    if not stage1_parser_is_op(p, ")") then {
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, ")") then {
                running = false
            } else {
                let ppos_tok = stage1_parser_peek(p)
                let ppos = stage1_parser_pos_of_token(ppos_tok)
                let is_mutable = stage1_parser_accept_kw(p, "mutable")
                if stage1_parser_accept_kw(p, "self") then {
                    params.push(Stage1AstParam(
                        pname: "self",
                        ptype: Stage1AstTyp.infer,
                        pdefault: Option.none,
                        pmutable: is_mutable,
                        pself: true,
                        ppos: ppos))
                } else {
                    let name = stage1_parser_expect_ident(p)
                    stage1_parser_expect_op(p, ":")
                    let ty = stage1_parser_parse_type(p)
                    let mutable default_opt: Option<Stage1AstExpr> = Option.none
                    if stage1_parser_accept_op(p, "=") then {
                        default_opt = Option.some(value: stage1_parser_parse_expr(p))
                    }
                    params.push(Stage1AstParam(
                        pname: name,
                        ptype: ty,
                        pdefault: default_opt,
                        pmutable: is_mutable,
                        pself: false,
                        ppos: ppos))
                }
                if stage1_parser_accept_op(p, ",") then {
                    if stage1_parser_is_op(p, ")") then {
                        running = false
                    }
                } else {
                    running = false
                }
            }
        }
    }
    stage1_parser_expect_op(p, ")")
    return params
}

function stage1_parser_parse_function_tail(mutable p: Stage1ParserState, name: string, type_params: [string], is_exported: boolean, is_method: boolean, is_naked: boolean, start_pos: Stage1AstPos) -> Stage1AstFuncDecl {
    let params = stage1_parser_parse_param_list(p)
    let mutable ret: Option<Stage1AstTyp> = Option.none
    if stage1_parser_accept_op(p, "->") then {
        ret = Option.some(value: stage1_parser_parse_type(p))
    }
    stage1_parser_parse_where_clause(p)
    let body = stage1_parser_parse_block(p)
    return Stage1AstFuncDecl(
        fname: name,
        ftype_params: type_params,
        fparams: params,
        fret: ret,
        fbody: body,
        fmethod: is_method,
        fexport: is_exported,
        fnaked: is_naked,
        fpos: start_pos,
        fmodule: Option.none)
}

function stage1_parser_parse_function_decl(mutable p: Stage1ParserState, is_exported: boolean, is_naked: boolean) -> Stage1AstFuncDecl {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "function")
    let name = stage1_parser_expect_member_name(p)
    let type_params = stage1_parser_parse_type_params(p)
    return stage1_parser_parse_function_tail(
        p, name, type_params, is_exported, false, is_naked, stage1_parser_pos_of_token(t))
}

function stage1_parser_make_method(fd: Stage1AstFuncDecl) -> Stage1AstFuncDecl {
    return Stage1AstFuncDecl(
        fname: fd.fname,
        ftype_params: fd.ftype_params,
        fparams: fd.fparams,
        fret: fd.fret,
        fbody: fd.fbody,
        fmethod: true,
        fexport: fd.fexport,
        fnaked: fd.fnaked,
        fpos: fd.fpos,
        fmodule: fd.fmodule)
}

function stage1_parser_parse_record_decl(mutable p: Stage1ParserState, is_exported: boolean) -> Stage1AstRecordDecl {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "record")
    let name = stage1_parser_expect_ident(p)
    let type_params = stage1_parser_parse_type_params(p)
    stage1_parser_parse_where_clause(p)
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps_and_commas(p)
    let mutable fields: [Stage1AstFieldDecl] = []
    let mutable methods: [Stage1AstFuncDecl] = []
    let mutable running = true
    while running {
        if stage1_parser_accept_op(p, "}}") then {
            running = false
        } else if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this record declaration is not closed; add `}}`")
        } else if stage1_parser_is_kw(p, "function") then {
            let m = stage1_parser_parse_function_decl(p, false, false)
            methods.push(stage1_parser_make_method(m))
            stage1_parser_skip_seps_and_commas(p)
        } else {
            let fpos_tok = stage1_parser_peek(p)
            let fname = stage1_parser_expect_member_name(p)
            stage1_parser_expect_op(p, ":")
            let fty = stage1_parser_parse_type(p)
            fields.push(Stage1AstFieldDecl(
                fld_name: fname,
                fld_type: fty,
                fld_pos: stage1_parser_pos_of_token(fpos_tok)))
            stage1_parser_skip_seps_and_commas(p)
        }
    }
    return Stage1AstRecordDecl(
        rec_name: name,
        rec_type_params: type_params,
        rec_fields: fields,
        rec_methods: methods,
        rec_pos: stage1_parser_pos_of_token(t),
        rec_export: is_exported)
}

function stage1_parser_parse_variant_fields(mutable p: Stage1ParserState) -> [Stage1AstFieldDecl] {
    stage1_parser_expect_op(p, "(")
    let mutable fields: [Stage1AstFieldDecl] = []
    stage1_parser_skip_seps_and_commas(p)
    while not stage1_parser_is_op(p, ")") {
        if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this variant field list is not closed; add `)`")
        }
        let fpos_tok = stage1_parser_peek(p)
        let fname = stage1_parser_expect_member_name(p)
        stage1_parser_expect_op(p, ":")
        let fty = stage1_parser_parse_type(p)
        fields.push(Stage1AstFieldDecl(
            fld_name: fname,
            fld_type: fty,
            fld_pos: stage1_parser_pos_of_token(fpos_tok)))
        stage1_parser_skip_seps_and_commas(p)
    }
    stage1_parser_expect_op(p, ")")
    return fields
}

function stage1_parser_parse_choice_decl(mutable p: Stage1ParserState, is_exported: boolean) -> Stage1AstChoiceDecl {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "choice")
    let name = stage1_parser_expect_ident(p)
    let type_params = stage1_parser_parse_type_params(p)
    stage1_parser_parse_where_clause(p)
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps_and_commas(p)
    let mutable variants: [Stage1AstVariantDecl] = []
    let mutable running = true
    while running {
        if stage1_parser_accept_op(p, "}}") then {
            running = false
        } else if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this choice declaration is not closed; add `}}`")
        } else {
            let vpos_tok = stage1_parser_peek(p)
            let vname = stage1_parser_expect_member_name(p)
            let mutable vfields: [Stage1AstFieldDecl] = []
            if stage1_parser_is_op(p, "(") then {
                vfields = stage1_parser_parse_variant_fields(p)
            }
            variants.push(Stage1AstVariantDecl(
                var_name: vname,
                var_fields: vfields,
                var_pos: stage1_parser_pos_of_token(vpos_tok)))
            stage1_parser_skip_seps_and_commas(p)
        }
    }
    return Stage1AstChoiceDecl(
        choice_name: name,
        choice_type_params: type_params,
        choice_variants: variants,
        choice_pos: stage1_parser_pos_of_token(t),
        choice_export: is_exported)
}

function stage1_parser_parse_interface_decl(mutable p: Stage1ParserState, is_exported: boolean) -> Stage1AstInterfaceDecl {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "interface")
    let name = stage1_parser_expect_ident(p)
    let type_params = stage1_parser_parse_type_params(p)
    stage1_parser_parse_where_clause(p)
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps_and_commas(p)
    let mutable methods: [(Stage1AstFuncDecl, Stage1AstPos)] = []
    while not stage1_parser_is_op(p, "}}") {
        if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this interface declaration is not closed; add `}}`")
        }
        let mpos_tok = stage1_parser_peek(p)
        let mpos = stage1_parser_pos_of_token(mpos_tok)
        stage1_parser_expect_kw(p, "function")
        let mname = stage1_parser_expect_member_name(p)
        let mtps = stage1_parser_parse_type_params(p)
        let params = stage1_parser_parse_param_list(p)
        let mutable ret: Option<Stage1AstTyp> = Option.none
        if stage1_parser_accept_op(p, "->") then {
            ret = Option.some(value: stage1_parser_parse_type(p))
        }
        stage1_parser_parse_where_clause(p)
        let empty_body: [Stage1AstStmt] = []
        let m = Stage1AstFuncDecl(
            fname: mname,
            ftype_params: mtps,
            fparams: params,
            fret: ret,
            fbody: empty_body,
            fmethod: true,
            fexport: false,
            fnaked: false,
            fpos: mpos,
            fmodule: Option.none)
        methods.push((m, mpos))
        stage1_parser_skip_seps_and_commas(p)
    }
    stage1_parser_expect_op(p, "}}")
    return Stage1AstInterfaceDecl(
        iface_name: name,
        iface_type_params: type_params,
        iface_methods: methods,
        iface_pos: stage1_parser_pos_of_token(t),
        iface_export: is_exported)
}

// ---------------------------------------------------------------- top-level declarations

function stage1_parser_option_name(flag: boolean, name: string) -> Option<string> {
    if flag then {
        return Option.some(value: name)
    }
    return Option.none
}

function stage1_parser_old_keyword_hint(word: string) -> string {
    if word == "package" then { return "use `module`" }
    if word == "struct" then { return "use `record`" }
    if word == "func" then { return "use `function`" }
    if word == "const" then { return "use `constant`" }
    if word == "public" or word == "private" then {
        return "use `export` when a declaration should be visible outside the module"
    }
    if word == "switch" then { return "use `when value is {{ ... }}`" }
    if word == "class" then { return "use the X declaration forms" }
    return ""
}

function stage1_parser_parse_top_level_decl(mutable p: Stage1ParserState) -> Stage1ParserTopDecl {
    let t = stage1_parser_peek(p)
    let is_exported = stage1_parser_accept_kw(p, "export")
    let is_naked = stage1_parser_accept_kw(p, "naked")
    if is_naked then {
        if not stage1_parser_is_kw(p, "function") then {
            stage1_parser_fail_token(t, "`naked` applies only to function declarations")
        }
        let fd = stage1_parser_parse_function_decl(p, is_exported, true)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_function(value: fd),
            exported_name: stage1_parser_option_name(is_exported, fd.fname))
    }
    if stage1_parser_is_kw(p, "module") then {
        if is_exported then {
            stage1_parser_fail_token(t, "`module` cannot be exported")
        }
        stage1_parser_advance(p)
        let name = stage1_parser_expect_ident(p)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_module(name: name, pos: stage1_parser_pos_of_token(t)),
            exported_name: Option.none)
    }
    if stage1_parser_is_kw(p, "import") then {
        if is_exported then {
            stage1_parser_fail_token(t, "`import` cannot be exported")
        }
        stage1_parser_advance(p)
        let first = stage1_parser_peek(p)
        let mutable path = ""
        let mutable got_path = false
        when first.kind is {
            Stage1TokenKind.identifier(name: n) => {
                stage1_parser_advance(p)
                let mutable out = new_string_builder()
                out.append(n)
                while stage1_parser_is_op(p, ".") or stage1_parser_is_op(p, "/") {
                    let mutable sep = '/'
                    if stage1_parser_is_op(p, ".") then {
                        sep = '.'
                    }
                    stage1_parser_advance(p)
                    let seg = stage1_parser_expect_member_name(p)
                    out.append_char(sep)
                    out.append(seg)
                }
                path = out.to_string()
                got_path = true
            }
            Stage1TokenKind.string_literal(fragments: fs) => {
                stage1_parser_advance(p)
                let mutable has_expr = false
                let mutable out = new_string_builder()
                let mutable i = 0
                while i < fs.length() {
                    when fs[i] is {
                        Stage1StringFragment.literal(text: txt) => {
                            out.append(txt)
                        }
                        Stage1StringFragment.interpolation(source: _, line: _, column: _, offset: _) => {
                            has_expr = true
                        }
                    }
                    i += 1
                }
                if has_expr then {
                    stage1_parser_fail_token(t, "an import path string cannot contain interpolation")
                }
                path = out.to_string()
                got_path = true
            }
            _ => { }
        }
        if not got_path then {
            stage1_parser_unexpected(p, "an import path (a module name or a quoted path)")
        }
        let mutable alias_opt: Option<string> = Option.none
        if stage1_parser_accept_kw(p, "as") then {
            alias_opt = Option.some(value: stage1_parser_expect_member_name(p))
        }
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_import(path: path, alias_name: alias_opt, pos: stage1_parser_pos_of_token(t)),
            exported_name: Option.none)
    }
    if stage1_parser_is_kw(p, "function") then {
        let fd = stage1_parser_parse_function_decl(p, is_exported, false)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_function(value: fd),
            exported_name: stage1_parser_option_name(is_exported, fd.fname))
    }
    if stage1_parser_is_kw(p, "record") then {
        let rd = stage1_parser_parse_record_decl(p, is_exported)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_record(value: rd),
            exported_name: stage1_parser_option_name(is_exported, rd.rec_name))
    }
    if stage1_parser_is_kw(p, "choice") then {
        let cd = stage1_parser_parse_choice_decl(p, is_exported)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_choice(value: cd),
            exported_name: stage1_parser_option_name(is_exported, cd.choice_name))
    }
    if stage1_parser_is_kw(p, "interface") then {
        let idf = stage1_parser_parse_interface_decl(p, is_exported)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_interface(value: idf),
            exported_name: stage1_parser_option_name(is_exported, idf.iface_name))
    }
    if stage1_parser_is_kw(p, "newtype") then {
        stage1_parser_advance(p)
        let name = stage1_parser_expect_ident(p)
        let tps = stage1_parser_parse_type_params(p)
        stage1_parser_expect_op(p, "=")
        let ty = stage1_parser_parse_type(p)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_newtype(name: name, type_params: tps, ty: ty, pos: stage1_parser_pos_of_token(t)),
            exported_name: stage1_parser_option_name(is_exported, name))
    }
    if stage1_parser_is_kw(p, "alias") then {
        stage1_parser_advance(p)
        let name = stage1_parser_expect_ident(p)
        let tps = stage1_parser_parse_type_params(p)
        stage1_parser_expect_op(p, "=")
        let ty = stage1_parser_parse_type(p)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_alias(name: name, type_params: tps, ty: ty, pos: stage1_parser_pos_of_token(t)),
            exported_name: stage1_parser_option_name(is_exported, name))
    }
    if stage1_parser_is_kw(p, "constant") then {
        stage1_parser_advance(p)
        let name = stage1_parser_expect_ident(p)
        let mutable ty_opt: Option<Stage1AstTyp> = Option.none
        if stage1_parser_accept_op(p, ":") then {
            ty_opt = Option.some(value: stage1_parser_parse_type(p))
        }
        stage1_parser_expect_op(p, "=")
        let value = stage1_parser_parse_expr(p)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_constant(name: name, ty: ty_opt, value: value, pos: stage1_parser_pos_of_token(t)),
            exported_name: stage1_parser_option_name(is_exported, name))
    }
    if stage1_parser_is_kw(p, "asm") then {
        if is_exported then {
            stage1_parser_fail_token(t, "`asm` cannot be exported")
        }
        stage1_parser_advance(p)
        stage1_parser_expect_op(p, "(")
        let template = stage1_parser_parse_asm_string(p)
        if stage1_parser_accept_op(p, ",") then {
            stage1_parser_fail(p, "global asm accepts only a template string")
        }
        stage1_parser_expect_op(p, ")")
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_global_asm(
                template: template,
                pos: stage1_parser_pos_of_token(t)),
            exported_name: Option.none)
    }
    if stage1_parser_is_kw(p, "if") and stage1_parser_token_is_kw(stage1_parser_peek_n(p, 1), "let") then {
        stage1_parser_fail_token(t, "X does not provide `if let`; use `when` with explicit patterns instead")
    }
    let ident_opt = stage1_parser_token_ident_name(stage1_parser_peek(p))
    when ident_opt is {
        Option.some(value: word) => {
            let hint = stage1_parser_old_keyword_hint(word)
            if hint != "" then {
                stage1_parser_fail_token(t, "`" + word + "` is old X syntax; " + hint)
            }
        }
        Option.none => { }
    }
    stage1_parser_unexpected(p, "a top-level declaration")
    return Stage1ParserTopDecl(
        decl: Stage1AstDecl.d_module(name: "", pos: stage1_parser_pos_of_token(t)),
        exported_name: Option.none)
}

// ---------------------------------------------------------------- entry points

function stage1_parser_parse_program_tokens(tokens: [Stage1Token]) -> Stage1AstProgram {
    let mutable p = Stage1ParserState(tokens: tokens, index: 0, stop_is: false)
    stage1_parser_skip_seps(p)
    let mutable module_name: Option<string> = Option.none
    if stage1_parser_is_kw(p, "module") then {
        stage1_parser_advance(p)
        let n = stage1_parser_expect_ident(p)
        stage1_parser_require_sep(p, "the module declaration")
        module_name = Option.some(value: n)
    }
    let mutable decls: [Stage1AstDecl] = []
    let mutable exports: [string] = []
    stage1_parser_skip_seps(p)
    while not stage1_parser_is_eof(p) {
        if stage1_parser_is_kw(p, "module") then {
            stage1_parser_fail(p, "a `module` line belongs at the top of the file, before imports and declarations")
        }
        let res = stage1_parser_parse_top_level_decl(p)
        decls.push(res.decl)
        when res.exported_name is {
            Option.some(value: n) => { exports.push(n) }
            Option.none => { }
        }
        if not stage1_parser_is_eof(p) then {
            stage1_parser_require_sep(p, "this declaration")
        }
        stage1_parser_skip_seps(p)
    }
    return Stage1AstProgram(
        module_name: module_name,
        declarations: decls,
        module_imports: [],
        constant_modules: [],
        decl_exports: exports,
        module_exports: [],
        module_symbols: [])
}

// Public API: tokenize, layout, and parse `source`.  Lexical and layout
// failures and parser diagnostics are all returned as Result.error with the
// 1-based line / UTF-8 byte column position.
function stage1_parser_parse(source: string) -> Result<Stage1AstProgram, Stage1ParseError> {
    try {
        when stage1_lexer_tokenize(source) is {
            Result.ok(value: raw) => {
                let laid = stage1_layout_apply_layout(raw)
                let program = stage1_parser_parse_program_tokens(laid)
                return Result.ok(value: program)
            }
            Result.error(problem: lex_err) => {
                return Result.error(problem: Stage1ParseError(
                    message: lex_err.message,
                    line: lex_err.line,
                    column: lex_err.column,
                    offset: lex_err.offset))
            }
        }
        return Result.error(problem: Stage1ParseError(message: "unreachable", line: 0, column: 0, offset: 0))
    } catch err: Stage1ParseError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1ParseError(message: "unreachable", line: 0, column: 0, offset: 0))
}

// ---- end bundled copy of src/stage1_parser.x ----

// ---- begin bundled copy of src/stage1_xir.x ----
// X stage1 self-hosting compiler: XIR types and textual dump (module stage1_xir)
//
// A from-scratch X port of compiler/lib/xir.ml: the slot-based middle-end
// instruction set, function/program metadata records, and the deterministic
// `dump_program` / `dump_function` / `string_of_instr` text emitted by
// `x xir` (used for stage0/stage1 diffing).
//
// String escaping matches OCaml's Printf.sprintf "%S" byte-for-byte:
//   \" \\ \n \t \r \b, printable ASCII 32..126 verbatim (single quote is not
//   escaped), and every other byte as a three-digit decimal escape \ddd.
// ConstString truncates the raw UTF-8 byte sequence to 40 bytes plus "..."
// before escaping, exactly like `String.sub s 0 40 ^ "..."` in xir.ml.
// Raw bytes are read through stdlib `bytes` so invalid UTF-8 bytes produced
// by `\xHH` escapes (for example `\xFF`) are preserved and escaped as \255
// instead of being re-encoded as UTF-8.
//
// Public API:
//   stage1_xir_typetest_text(ty) -> string
//   stage1_xir_string_literal_text(text) -> string
//   stage1_xir_instr_text(instr) -> string
//   stage1_xir_dump_function(func) -> string
//   stage1_xir_dump_program(program) -> string



// ---------------------------------------------------------------- IR types

choice Stage1XirTypetest {
    tt_integer,
    tt_float,
    tt_boolean,
    tt_character,
    tt_string,
    tt_unit,
    tt_none,
    tt_list,
    tt_map,
    tt_record(id: integer),
    tt_choice(id: integer),
    tt_tuple,
    tt_any,
}

choice Stage1XirSliceStart {
    start_none,
    start_slot(slot: integer),
}

choice Stage1XirSliceStop {
    stop_none,
    stop_until(slot: integer),
    stop_through(slot: integer),
}

choice Stage1XirScalarKind {
    sk_unknown,
    sk_int,
    sk_float,
    sk_bool,
    sk_char,
}

// Payload records for instructions whose OCaml constructor carries more than
// one field.  Single-field constructors keep their field directly on the
// choice branch (see Stage1XirInstr below).

record Stage1XirConstInt {
    dst: integer,
    value: integer,
}

record Stage1XirConstFloatBits {
    dst: integer,
    bits: integer,
}

record Stage1XirConstBool {
    dst: integer,
    value: boolean,
}

record Stage1XirConstChar {
    dst: integer,
    value: integer,
}

record Stage1XirConstString {
    dst: integer,
    text: string,
}

record Stage1XirMove {
    dst: integer,
    src: integer,
}

record Stage1XirUnary {
    dst: integer,
    op: string,
    src: integer,
}

record Stage1XirBinary {
    dst: integer,
    op: string,
    left: integer,
    right: integer,
}

record Stage1XirMakeRange {
    dst: integer,
    start: integer,
    stop: integer,
    inclusive: boolean,
}

record Stage1XirIsType {
    dst: integer,
    src: integer,
    ty: Stage1XirTypetest,
}

record Stage1XirAsType {
    dst: integer,
    src: integer,
    ty: Stage1XirTypetest,
}

record Stage1XirToStringValue {
    dst: integer,
    src: integer,
}

record Stage1XirConcatString {
    dst: integer,
    left: integer,
    right: integer,
}

record Stage1XirMakeList {
    dst: integer,
    items: [integer],
}

record Stage1XirMapEntry {
    key: integer,
    value: integer,
}

record Stage1XirMakeMap {
    dst: integer,
    entries: [Stage1XirMapEntry],
}

record Stage1XirMakeTuple {
    dst: integer,
    items: [integer],
}

record Stage1XirIndexGet {
    dst: integer,
    obj: integer,
    index: integer,
}

record Stage1XirIndexSet {
    obj: integer,
    index: integer,
    value: integer,
}

record Stage1XirTypedIndexGet {
    dst: integer,
    obj: integer,
    index: integer,
}

record Stage1XirTypedIndexSet {
    obj: integer,
    index: integer,
    value: integer,
}

record Stage1XirTypedStringGet {
    dst: integer,
    obj: integer,
    index: integer,
}

record Stage1XirTypedListLength {
    dst: integer,
    obj: integer,
}

record Stage1XirTypedBuilderClear {
    dst: integer,
    obj: integer,
}

record Stage1XirTypedBuilderAppendChar {
    dst: integer,
    obj: integer,
    value: integer,
}

record Stage1XirTypedBuilderToString {
    dst: integer,
    obj: integer,
}

record Stage1XirSliceGet {
    dst: integer,
    obj: integer,
    start: Stage1XirSliceStart,
    stop: Stage1XirSliceStop,
}

record Stage1XirFieldGet {
    dst: integer,
    obj: integer,
    index: integer,
}

record Stage1XirFieldSet {
    obj: integer,
    index: integer,
    value: integer,
}

record Stage1XirTypedFieldGet {
    dst: integer,
    obj: integer,
    name: string,
    record_id: integer,
    index: integer,
}

record Stage1XirTypedFieldSet {
    obj: integer,
    name: string,
    record_id: integer,
    index: integer,
    value: integer,
}

record Stage1XirMemberGet {
    dst: integer,
    obj: integer,
    name: string,
}

record Stage1XirMemberSet {
    obj: integer,
    name: string,
    value: integer,
}

record Stage1XirRecordNew {
    dst: integer,
    record_id: integer,
    fields: [integer],
}

record Stage1XirChoiceNew {
    dst: integer,
    choice_id: integer,
    variant_id: integer,
    fields: [integer],
}

record Stage1XirChoiceTest {
    dst: integer,
    src: integer,
    choice_id: integer,
    variant_id: integer,
}

record Stage1XirTupleGet {
    dst: integer,
    obj: integer,
    index: integer,
}

record Stage1XirCall {
    dst: integer,
    name: string,
    args: [integer],
}

record Stage1XirClosureArg {
    arg_name: Option<string>,
    slot: integer,
}

record Stage1XirCallClosure {
    dst: integer,
    fn: integer,
    args: [Stage1XirClosureArg],
}

record Stage1XirMakeClosure {
    dst: integer,
    name: string,
    captures: [integer],
}

record Stage1XirBoxNew {
    dst: integer,
    init: integer,
}

record Stage1XirBoxGet {
    dst: integer,
    box: integer,
}

record Stage1XirBoxSet {
    box: integer,
    value: integer,
}

record Stage1XirChannelSend {
    channel: integer,
    value: integer,
}

record Stage1XirChannelReceive {
    dst: integer,
    channel: integer,
}

record Stage1XirBuiltin {
    dst: integer,
    name: string,
    args: [integer],
}

record Stage1XirAsmOperand {
    operand: string,
    slot: integer,
}

record Stage1XirInlineAsm {
    dst: integer,
    template: string,
    outputs: [Stage1XirAsmOperand],
    inputs: [Stage1XirAsmOperand],
    clobbers: [string],
}

record Stage1XirMethodCall {
    dst: integer,
    receiver: integer,
    name: string,
    args: [integer],
}

record Stage1XirIterNew {
    dst: integer,
    src: integer,
}

record Stage1XirIterStep {
    dst: integer,
    iter: integer,
    key: integer,
    value: integer,
}

record Stage1XirGetGlobal {
    dst: integer,
    name: string,
}

record Stage1XirSetGlobal {
    name: string,
    src: integer,
}

record Stage1XirJumpIfFalse {
    src: integer,
    label: integer,
}

record Stage1XirJumpIfTrue {
    src: integer,
    label: integer,
}

choice Stage1XirInstr {
    i_label(label: integer),
    i_const_int(payload: Stage1XirConstInt),
    i_const_float_bits(payload: Stage1XirConstFloatBits),
    i_const_bool(payload: Stage1XirConstBool),
    i_const_char(payload: Stage1XirConstChar),
    i_const_string(payload: Stage1XirConstString),
    i_const_unit(dst: integer),
    i_const_none(dst: integer),
    i_move(payload: Stage1XirMove),
    i_unary(payload: Stage1XirUnary),
    i_binary(payload: Stage1XirBinary),
    i_make_range(payload: Stage1XirMakeRange),
    i_is_type(payload: Stage1XirIsType),
    i_as_type(payload: Stage1XirAsType),
    i_to_string_value(payload: Stage1XirToStringValue),
    i_concat_string(payload: Stage1XirConcatString),
    i_make_list(payload: Stage1XirMakeList),
    i_make_map(payload: Stage1XirMakeMap),
    i_make_tuple(payload: Stage1XirMakeTuple),
    i_index_get(payload: Stage1XirIndexGet),
    i_index_set(payload: Stage1XirIndexSet),
    i_typed_index_get(payload: Stage1XirTypedIndexGet),
    i_typed_index_set(payload: Stage1XirTypedIndexSet),
    i_typed_string_get(payload: Stage1XirTypedStringGet),
    i_typed_list_length(payload: Stage1XirTypedListLength),
    i_typed_builder_clear(payload: Stage1XirTypedBuilderClear),
    i_typed_builder_append_char(payload: Stage1XirTypedBuilderAppendChar),
    i_typed_builder_to_string(payload: Stage1XirTypedBuilderToString),
    i_slice_get(payload: Stage1XirSliceGet),
    i_field_get(payload: Stage1XirFieldGet),
    i_field_set(payload: Stage1XirFieldSet),
    i_typed_field_get(payload: Stage1XirTypedFieldGet),
    i_typed_field_set(payload: Stage1XirTypedFieldSet),
    i_member_get(payload: Stage1XirMemberGet),
    i_member_set(payload: Stage1XirMemberSet),
    i_record_new(payload: Stage1XirRecordNew),
    i_choice_new(payload: Stage1XirChoiceNew),
    i_choice_test(payload: Stage1XirChoiceTest),
    i_tuple_get(payload: Stage1XirTupleGet),
    i_call(payload: Stage1XirCall),
    i_call_closure(payload: Stage1XirCallClosure),
    i_make_closure(payload: Stage1XirMakeClosure),
    i_box_new(payload: Stage1XirBoxNew),
    i_box_get(payload: Stage1XirBoxGet),
    i_box_set(payload: Stage1XirBoxSet),
    i_channel_new(dst: integer),
    i_channel_send(payload: Stage1XirChannelSend),
    i_channel_receive(payload: Stage1XirChannelReceive),
    i_builtin(payload: Stage1XirBuiltin),
    i_inline_asm(payload: Stage1XirInlineAsm),
    i_method_call(payload: Stage1XirMethodCall),
    i_iter_new(payload: Stage1XirIterNew),
    i_iter_step(payload: Stage1XirIterStep),
    i_get_global(payload: Stage1XirGetGlobal),
    i_set_global(payload: Stage1XirSetGlobal),
    i_jump(label: integer),
    i_jump_if_false(payload: Stage1XirJumpIfFalse),
    i_jump_if_true(payload: Stage1XirJumpIfTrue),
    i_return(value: Option<integer>),
    i_throw(src: integer),
    i_set_throw(src: integer),
    i_clear_throw,
    i_get_thrown(dst: integer),
    i_jump_if_throw(label: integer),
    i_rethrow,
    i_fail(message: string),
    i_nop,
}

record Stage1XirFunc {
    xname: string,
    xparams: [integer],
    xnslots: integer,
    xbody: [Stage1XirInstr],
    xpos: Stage1AstPos,
    xslot_kinds: [Stage1XirScalarKind],
    xret_kind: Stage1XirScalarKind,
    xcapture_count: integer,
    xparam_names: [string],
    xnaked: boolean,
}

record Stage1XirRecordMeta {
    rm_name: string,
    rm_id: integer,
    rm_fields: [string],
}

record Stage1XirVariantMeta {
    vm_name: string,
    vm_id: integer,
    vm_fields: [string],
}

record Stage1XirChoiceMeta {
    cm_name: string,
    cm_id: integer,
    cm_variants: [Stage1XirVariantMeta],
}

record Stage1XirProgram {
    functions: [Stage1XirFunc],
    globals: [string],
    global_kinds: [Stage1XirScalarKind],
    init_slots: integer,
    init_body: [Stage1XirInstr],
    records: [Stage1XirRecordMeta],
    choices: [Stage1XirChoiceMeta],
    global_asm: [string],
    main_name: string,
}

// Error helper for callers that need to report malformed XIR/type metadata.
// xir.ml itself is total and never raises; this mirrors the stage1 convention
// of a small prefixed error record and throw helper.
record Stage1XirError {
    message: string,
}

function stage1_xir_raise_type(message: string) {
    throw Stage1XirError(message: message)
}

// ---------------------------------------------------------------- small helpers

function stage1_xir_slot_ref(slot: integer) -> string {
    return "t" + string(slot)
}

function stage1_xir_join_strings(items: [string], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

function stage1_xir_slot_list_text(items: [integer]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append("t")
        out.append(string(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_xir_bool_text(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

function stage1_xir_hex_digit(value: integer) -> character {
    if value < 10 then {
        return (48 + value) as character
    }
    return (87 + value) as character
}

// Formats an integer as the unsigned 64-bit lowercase hexadecimal digits used
// by OCaml's Printf "%Lx" (for example -1 -> "ffffffffffffffff", 0 -> "0").
function stage1_xir_int64_hex_text(value: integer) -> string {
    let mutable out = new_string_builder()
    let mutable started = false
    let mutable shift = 60
    while shift >= 0 {
        let digit = (value >> shift) & 15
        if started or digit != 0 then {
            started = true
            out.append_char(stage1_xir_hex_digit(digit))
        }
        shift -= 4
    }
    if not started then {
        out.append_char('0')
    }
    return out.to_string()
}

// ---------------------------------------------------------------- string escaping

// Appends one raw byte using OCaml String.escaped / Printf "%S" rules.
function stage1_xir_append_escaped_byte(mutable out: StringBuilder, value: integer) {
    if value == 34 then {
        out.append("\\\"")
    } else if value == 92 then {
        out.append("\\\\")
    } else if value == 10 then {
        out.append("\\n")
    } else if value == 9 then {
        out.append("\\t")
    } else if value == 13 then {
        out.append("\\r")
    } else if value == 8 then {
        out.append("\\b")
    } else if value >= 32 and value <= 126 then {
        out.append_byte(value)
    } else {
        out.append("\\")
        out.append_char((48 + value / 100) as character)
        out.append_char((48 + (value / 10) % 10) as character)
        out.append_char((48 + value % 10) as character)
    }
}

// Quotes and escapes text like Printf.sprintf "%S".  When limit >= 0 and the
// raw byte length exceeds limit, only the first limit bytes are escaped and
// "..." is appended inside the quotes (matching xir.ml's ConstString
// truncation).  Bytes are read through stdlib `bytes` so raw bytes from
// `\xHH` escapes survive unchanged.
function stage1_xir_string_literal_limited(text: string, limit: integer) -> string {
    let data = bytes.from_string(text)
    let total = bytes.length(data)
    let mutable count = total
    if limit >= 0 and total > limit then {
        count = limit
    }
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable i = 0
    while i < count {
        when bytes.get(data, i) is {
            Option.some(value: byte_value) => {
                stage1_xir_append_escaped_byte(out, byte_value)
            }
            Option.none => { }
        }
        i += 1
    }
    if count < total then {
        out.append("...")
    }
    out.append_char('"')
    return out.to_string()
}

// Printf.sprintf "%S" equivalent for a complete string.
function stage1_xir_string_literal_text(text: string) -> string {
    return stage1_xir_string_literal_limited(text, -1)
}

// ConstString rendering: truncate to 40 raw bytes plus "..." before escaping.
function stage1_xir_const_string_text(text: string) -> string {
    return stage1_xir_string_literal_limited(text, 40)
}

// ---------------------------------------------------------------- typetest / slice text

function stage1_xir_typetest_text(ty: Stage1XirTypetest) -> string {
    when ty is {
        Stage1XirTypetest.tt_integer => { return "integer" }
        Stage1XirTypetest.tt_float => { return "float" }
        Stage1XirTypetest.tt_boolean => { return "boolean" }
        Stage1XirTypetest.tt_character => { return "character" }
        Stage1XirTypetest.tt_string => { return "string" }
        Stage1XirTypetest.tt_unit => { return "unit" }
        Stage1XirTypetest.tt_none => { return "none" }
        Stage1XirTypetest.tt_list => { return "list" }
        Stage1XirTypetest.tt_map => { return "map" }
        Stage1XirTypetest.tt_record(id: record_id) => {
            return "record#" + string(record_id)
        }
        Stage1XirTypetest.tt_choice(id: choice_id) => {
            return "choice#" + string(choice_id)
        }
        Stage1XirTypetest.tt_tuple => { return "tuple" }
        Stage1XirTypetest.tt_any => { return "any" }
    }
    return "?"
}

function stage1_xir_slice_start_text(start_kind: Stage1XirSliceStart) -> string {
    when start_kind is {
        Stage1XirSliceStart.start_none => { return "" }
        Stage1XirSliceStart.start_slot(slot: slot) => {
            return "from t" + string(slot) + " "
        }
    }
    return ""
}

function stage1_xir_slice_stop_text(stop_kind: Stage1XirSliceStop) -> string {
    when stop_kind is {
        Stage1XirSliceStop.stop_none => { return "" }
        Stage1XirSliceStop.stop_until(slot: slot) => {
            return "until t" + string(slot)
        }
        Stage1XirSliceStop.stop_through(slot: slot) => {
            return "through t" + string(slot)
        }
    }
    return ""
}

// ---------------------------------------------------------------- payload list text

function stage1_xir_map_entries_text(entries: [Stage1XirMapEntry]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < entries.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append("t")
        out.append(string(entries[i].key))
        out.append(": t")
        out.append(string(entries[i].value))
        i += 1
    }
    return out.to_string()
}

function stage1_xir_closure_args_text(args: [Stage1XirClosureArg]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < args.length() {
        if i > 0 then {
            out.append(", ")
        }
        when args[i].arg_name is {
            Option.some(value: name) => {
                out.append(name)
                out.append(": ")
            }
            Option.none => { }
        }
        out.append("t")
        out.append(string(args[i].slot))
        i += 1
    }
    return out.to_string()
}

function stage1_xir_asm_operands_text(operands: [Stage1XirAsmOperand]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < operands.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(operands[i].operand)
        out.append(" t")
        out.append(string(operands[i].slot))
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- instruction text

function stage1_xir_instr_text(instr: Stage1XirInstr) -> string {
    when instr is {
        Stage1XirInstr.i_label(label: label) => {
            return "L" + string(label) + ":"
        }
        Stage1XirInstr.i_const_int(payload: p) => {
            return "  t" + string(p.dst) + " = int " + string(p.value)
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            return "  t" + string(p.dst) + " = float 0x" + stage1_xir_int64_hex_text(p.bits)
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            return "  t" + string(p.dst) + " = " + stage1_xir_bool_text(p.value)
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            return "  t" + string(p.dst) + " = char " + string(p.value)
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            return "  t" + string(p.dst) + " = string " + stage1_xir_const_string_text(p.text)
        }
        Stage1XirInstr.i_const_unit(dst: dst) => {
            return "  t" + string(dst) + " = ()"
        }
        Stage1XirInstr.i_const_none(dst: dst) => {
            return "  t" + string(dst) + " = none"
        }
        Stage1XirInstr.i_move(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.src)
        }
        Stage1XirInstr.i_unary(payload: p) => {
            return "  t" + string(p.dst) + " = " + p.op + " t" + string(p.src)
        }
        Stage1XirInstr.i_binary(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.left) + " " + p.op + " t" + string(p.right)
        }
        Stage1XirInstr.i_make_range(payload: p) => {
            let mutable kind = "until"
            if p.inclusive then {
                kind = "through"
            }
            return "  t" + string(p.dst) + " = range t" + string(p.start) + " " + kind + " t" + string(p.stop)
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.src) + " is " + stage1_xir_typetest_text(p.ty)
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.src) + " as " + stage1_xir_typetest_text(p.ty)
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            return "  t" + string(p.dst) + " = string(t" + string(p.src) + ")"
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            return "  t" + string(p.dst) + " = concat t" + string(p.left) + " t" + string(p.right)
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            return "  t" + string(p.dst) + " = [" + stage1_xir_slot_list_text(p.items) + "]"
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            return "  t" + string(p.dst) + " = {{" + stage1_xir_map_entries_text(p.entries) + "}}"
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            return "  t" + string(p.dst) + " = (" + stage1_xir_slot_list_text(p.items) + ")"
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.obj) + "[t" + string(p.index) + "]"
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            return "  t" + string(p.obj) + "[t" + string(p.index) + "] = t" + string(p.value)
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            return "  t" + string(p.dst) + " = list[t" + string(p.obj) + "] t" + string(p.index)
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            return "  list[t" + string(p.obj) + "][t" + string(p.index) + "] = t" + string(p.value)
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            return "  t" + string(p.dst) + " = string[t" + string(p.obj) + "] t" + string(p.index)
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            return "  t" + string(p.dst) + " = list_length t" + string(p.obj)
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            return "  t" + string(p.dst) + " = builder_clear t" + string(p.obj)
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            return "  t" + string(p.dst) + " = builder_append_char t" + string(p.obj) + " t" + string(p.value)
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            return "  t" + string(p.dst) + " = builder_to_string t" + string(p.obj)
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            let start_text = stage1_xir_slice_start_text(p.start)
            let stop_text = stage1_xir_slice_stop_text(p.stop)
            return "  t" + string(p.dst) + " = t" + string(p.obj) + "[" + start_text + stop_text + "]"
        }
        Stage1XirInstr.i_field_get(payload: p) => {
            return "  t" + string(p.dst) + " = field(t" + string(p.obj) + ", " + string(p.index) + ")"
        }
        Stage1XirInstr.i_field_set(payload: p) => {
            return "  field(t" + string(p.obj) + ", " + string(p.index) + ") = t" + string(p.value)
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            return "  t" + string(p.dst) + " = typed_field(t" + string(p.obj) + ", " + p.name + ", record#" + string(p.record_id) + ", " + string(p.index) + ")"
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            return "  typed_field(t" + string(p.obj) + ", " + p.name + ", record#" + string(p.record_id) + ", " + string(p.index) + ") = t" + string(p.value)
        }
        Stage1XirInstr.i_member_get(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.obj) + "." + p.name
        }
        Stage1XirInstr.i_member_set(payload: p) => {
            return "  t" + string(p.obj) + "." + p.name + " = t" + string(p.value)
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            return "  t" + string(p.dst) + " = record#" + string(p.record_id) + "(" + stage1_xir_slot_list_text(p.fields) + ")"
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            return "  t" + string(p.dst) + " = choice#" + string(p.choice_id) + "." + string(p.variant_id) + "(" + stage1_xir_slot_list_text(p.fields) + ")"
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            return "  t" + string(p.dst) + " = choice?#" + string(p.choice_id) + "." + string(p.variant_id) + "(t" + string(p.src) + ")"
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.obj) + "." + string(p.index)
        }
        Stage1XirInstr.i_call(payload: p) => {
            return "  t" + string(p.dst) + " = call " + p.name + "(" + stage1_xir_slot_list_text(p.args) + ")"
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            return "  t" + string(p.dst) + " = call_closure t" + string(p.fn) + "(" + stage1_xir_closure_args_text(p.args) + ")"
        }
        Stage1XirInstr.i_make_closure(payload: p) => {
            return "  t" + string(p.dst) + " = closure " + p.name + "[" + stage1_xir_slot_list_text(p.captures) + "]"
        }
        Stage1XirInstr.i_box_new(payload: p) => {
            return "  t" + string(p.dst) + " = box(t" + string(p.init) + ")"
        }
        Stage1XirInstr.i_box_get(payload: p) => {
            return "  t" + string(p.dst) + " = box_get(t" + string(p.box) + ")"
        }
        Stage1XirInstr.i_box_set(payload: p) => {
            return "  box_set(t" + string(p.box) + ", t" + string(p.value) + ")"
        }
        Stage1XirInstr.i_channel_new(dst: dst) => {
            return "  t" + string(dst) + " = channel_new()"
        }
        Stage1XirInstr.i_channel_send(payload: p) => {
            return "  channel_send(t" + string(p.channel) + ", t" + string(p.value) + ")"
        }
        Stage1XirInstr.i_channel_receive(payload: p) => {
            return "  t" + string(p.dst) + " = channel_receive(t" + string(p.channel) + ")"
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            return "  t" + string(p.dst) + " = builtin " + p.name + "(" + stage1_xir_slot_list_text(p.args) + ")"
        }
        Stage1XirInstr.i_inline_asm(payload: p) => {
            return "  t" + string(p.dst) + " = asm " + stage1_xir_string_literal_text(p.template) + " outs[" + stage1_xir_asm_operands_text(p.outputs) + "] ins[" + stage1_xir_asm_operands_text(p.inputs) + "] clobbers[" + stage1_xir_join_strings(p.clobbers, ", ") + "]"
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.receiver) + "." + p.name + "(" + stage1_xir_slot_list_text(p.args) + ")"
        }
        Stage1XirInstr.i_iter_new(payload: p) => {
            return "  t" + string(p.dst) + " = iterator(t" + string(p.src) + ")"
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            return "  t" + string(p.dst) + " = iterate t" + string(p.iter) + " -> t" + string(p.key) + ", t" + string(p.value)
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            return "  t" + string(p.dst) + " = global " + p.name
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            return "  global " + p.name + " = t" + string(p.src)
        }
        Stage1XirInstr.i_jump(label: label) => {
            return "  jump L" + string(label)
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            return "  if not t" + string(p.src) + " jump L" + string(p.label)
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            return "  if t" + string(p.src) + " jump L" + string(p.label)
        }
        Stage1XirInstr.i_return(value: value) => {
            when value is {
                Option.some(value: slot) => {
                    return "  return t" + string(slot)
                }
                Option.none => {
                    return "  return"
                }
            }
        }
        Stage1XirInstr.i_throw(src: src) => {
            return "  throw t" + string(src)
        }
        Stage1XirInstr.i_set_throw(src: src) => {
            return "  set_throw t" + string(src)
        }
        Stage1XirInstr.i_clear_throw => {
            return "  clear_throw"
        }
        Stage1XirInstr.i_get_thrown(dst: dst) => {
            return "  t" + string(dst) + " = get_thrown"
        }
        Stage1XirInstr.i_jump_if_throw(label: label) => {
            return "  if throw jump L" + string(label)
        }
        Stage1XirInstr.i_rethrow => {
            return "  rethrow"
        }
        Stage1XirInstr.i_fail(message: message) => {
            return "  fail " + stage1_xir_string_literal_text(message)
        }
        Stage1XirInstr.i_nop => {
            return "  nop"
        }
    }
    return "?"
}

// ---------------------------------------------------------------- dumps

function stage1_xir_dump_function(func: Stage1XirFunc) -> string {
    let mutable out = new_string_builder()
    out.append("function ")
    out.append(func.xname)
    out.append("(slots=")
    out.append(string(func.xnslots))
    out.append(", params=[")
    out.append(stage1_xir_slot_list_text(func.xparams))
    out.append("]):\n")
    let mutable i = 0
    while i < func.xbody.length() {
        out.append(stage1_xir_instr_text(func.xbody[i]))
        out.append("\n")
        i += 1
    }
    return out.to_string()
}

function stage1_xir_dump_program(program: Stage1XirProgram) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < program.records.length() {
        let record_meta = program.records[i]
        out.append("record ")
        out.append(record_meta.rm_name)
        out.append(" #")
        out.append(string(record_meta.rm_id))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.choices.length() {
        let choice_meta = program.choices[i]
        out.append("choice ")
        out.append(choice_meta.cm_name)
        out.append(" #")
        out.append(string(choice_meta.cm_id))
        out.append("\n")
        let mutable j = 0
        while j < choice_meta.cm_variants.length() {
            let variant_meta = choice_meta.cm_variants[j]
            out.append("  variant ")
            out.append(variant_meta.vm_name)
            out.append(" #")
            out.append(string(variant_meta.vm_id))
            out.append("\n")
            j += 1
        }
        i += 1
    }
    out.append("constant initialization:\n")
    i = 0
    while i < program.init_body.length() {
        out.append(stage1_xir_instr_text(program.init_body[i]))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.functions.length() {
        out.append(stage1_xir_dump_function(program.functions[i]))
        i += 1
    }
    return out.to_string()
}

// ---- end bundled copy of src/stage1_xir.x ----

// ---- begin bundled copy of src/stage1_stdlib_loader.x ----
// X stage1 self-hosting compiler: standard library module loader
// (module stage1_stdlib_loader)
//
// A from-scratch X port of compiler/lib/stdlib_loader.ml.  It resolves
// `import` declarations against the standard library search path, parses
// each imported module with stage1_parser, tags its declarations with the
// declaring module name and splices dependency declarations in front of the
// importing program.
//
// Search roots (in order):
//   1. the `X_STDLIB` environment variable when non-blank;
//   2. `<ancestor>/stdlib` for up to 8 ancestors of the directory containing
//      the executable path;
//   3. `<ancestor>/stdlib` for up to 8 ancestors of the current directory.
//
// Within one root, module import paths are split on `.` and `/` into simple
// identifier segments (the last segment is the module name).  A simple name
// resolves to `<root>/<name>.x`, `<root>/{core,platform,ext}/<name>.x` and
// recursively below `core/`, `platform/` and `ext/` (depth bound 16); the
// merged candidate list must contain exactly one file.  Explicit
// hierarchical imports (`core.math`, `ext.net.http`, `net.http`) follow the
// rules in stdlib_loader.ml: a leading layer name pins the path from the
// root, otherwise the path is tried under each layer and then matched as a
// recursive relative suffix.
//
// Public API:
//   stage1_stdlib_loader_load_imports(program) -> Stage1AstProgram
//   stage1_stdlib_loader_load_imports_result(program)
//       -> Result<Stage1AstProgram, Stage1StdlibLoaderError>
//
// `load_imports` throws Stage1StdlibLoaderError on failure (matching the
// throwing style of stage1_parser internals); the `_result` wrapper catches
// it and returns Result.error.  Error positions are 1-based line / UTF-8
// byte column pairs; `offset` is the parser scalar offset for parse errors
// and 0 for loader-level diagnostics.



constant STAGE1_STDLIB_LOADER_MODULE_LAYERS: [string] = ["core", "platform", "ext"]

record Stage1StdlibLoaderError {
    message: string,
    line: integer,
    column: integer,
    offset: integer,
}

record Stage1StdlibLoaderModuleSpec {
    raw: string,
    parts: [string],
    name: string,
}

record Stage1StdlibLoaderNamedFile {
    rel_path: string,
    full_path: string,
}

record Stage1StdlibLoaderLoadedName {
    prev_path: string,
    prev_raw: string,
}

record Stage1StdlibLoaderImportRef {
    ref_alias: string,
    ref_spec: Stage1StdlibLoaderModuleSpec,
    ref_pos: Stage1AstPos,
}

record Stage1StdlibLoaderFinished {
    finished_name: string,
    finished_decls: [Stage1AstDecl],
    finished_imports: [(string, string)],
}

record Stage1StdlibLoaderState {
    states: {string: integer},
    loaded_names: {string: Stage1StdlibLoaderLoadedName},
    finished: [Stage1StdlibLoaderFinished],
    constant_modules: [(string, string)],
    module_exports: [(string, [string])],
    module_symbols: [(string, [string])],
    extra_dirs: [string],
}

choice Stage1StdlibLoaderLookup {
    lookup_missing,
    lookup_found(path: string),
    lookup_ambiguous(paths: [string]),
}

// ---------------------------------------------------------------- errors

function stage1_stdlib_loader_fail_at(line: integer, column: integer, offset: integer, message: string) {
    throw Stage1StdlibLoaderError(message: message, line: line, column: column, offset: offset)
}

function stage1_stdlib_loader_fail_pos(pos: Stage1AstPos, message: string) {
    stage1_stdlib_loader_fail_at(pos.line, pos.column, 0, message)
}

// ---------------------------------------------------------------- string helpers

function stage1_stdlib_loader_join_strings(items: [string], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

// Port of stdlib_loader.ml `split_module_path`: splits on `.` and `/` while
// preserving empty segments so malformed paths such as `a..b` or `.a` fail
// simple identifier validation.
function stage1_stdlib_loader_split_module_path(raw: string) -> [string] {
    let mutable out: [string] = []
    let length = raw.length()
    let mutable start = 0
    let mutable i = 0
    while i < length {
        let ch = raw[i]
        if ch == '.' or ch == '/' then {
            out.push(raw[from start until i])
            start = i + 1
        }
        i += 1
    }
    out.push(raw[from start until length])
    return out
}

function stage1_stdlib_loader_simple_identifier(value: string) -> boolean {
    let n = value.length()
    if n == 0 then {
        return false
    }
    let first = value[0] as integer
    let first_ok = ((first >= 97 and first <= 122)
        or (first >= 65 and first <= 90)
        or first == 95)
    if not first_ok then {
        return false
    }
    let mutable i = 0
    while i < n {
        let code = value[i] as integer
        let ok = ((code >= 97 and code <= 122)
            or (code >= 65 and code <= 90)
            or (code >= 48 and code <= 57)
            or code == 95)
        if not ok then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_stdlib_loader_copy_strings(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_stdlib_loader_sort_unique_strings(items: [string]) -> [string] {
    let mutable sorted = stage1_stdlib_loader_copy_strings(items)
    filesystem.sort_strings(sorted)
    let mutable out: [string] = []
    let mutable i = 0
    while i < sorted.length() {
        if i == 0 or sorted[i] != sorted[i - 1] then {
            out.push(sorted[i])
        }
        i += 1
    }
    return out
}

function stage1_stdlib_loader_is_layer(name: string) -> boolean {
    let mutable i = 0
    while i < STAGE1_STDLIB_LOADER_MODULE_LAYERS.length() {
        if STAGE1_STDLIB_LOADER_MODULE_LAYERS[i] == name then {
            return true
        }
        i += 1
    }
    return false
}

// ---------------------------------------------------------------- module specs

function stage1_stdlib_loader_module_spec(raw: string) -> Option<Stage1StdlibLoaderModuleSpec> {
    let parts = stage1_stdlib_loader_split_module_path(raw)
    if parts.length() == 0 then {
        return Option.none
    }
    let mutable i = 0
    while i < parts.length() {
        if not stage1_stdlib_loader_simple_identifier(parts[i]) then {
            return Option.none
        }
        i += 1
    }
    return Option.some(Stage1StdlibLoaderModuleSpec(
        raw: raw,
        parts: parts,
        name: parts[parts.length() - 1]))
}

function stage1_stdlib_loader_resolve_import(raw: string, alias_opt: Option<string>, pos: Stage1AstPos) -> Stage1StdlibLoaderImportRef {
    when stage1_stdlib_loader_module_spec(raw) is {
        Option.some(value: spec) => {
            let mutable alias_name = spec.name
            when alias_opt is {
                Option.some(value: explicit_alias) => { alias_name = explicit_alias }
                Option.none => { }
            }
            return Stage1StdlibLoaderImportRef(ref_alias: alias_name, ref_spec: spec, ref_pos: pos)
        }
        Option.none => {
            stage1_stdlib_loader_fail_pos(pos, "unknown module `" + raw + "`")
        }
    }
    return Stage1StdlibLoaderImportRef(
        ref_alias: "",
        ref_spec: Stage1StdlibLoaderModuleSpec(raw: raw, parts: [], name: ""),
        ref_pos: pos)
}

// ---------------------------------------------------------------- filesystem helpers

function stage1_stdlib_loader_is_dir(value: string) -> boolean {
    return filesystem.is_directory(value)
}

function stage1_stdlib_loader_is_regular_file(value: string) -> boolean {
    return filesystem.is_file(value)
}

function stage1_stdlib_loader_current_directory() -> string {
    when os.current_directory() is {
        Result.ok(value: dir) => { return dir }
        Result.error(problem: _e) => { return "." }
    }
    return "."
}

function stage1_stdlib_loader_absolute_path(value: string) -> string {
    if path.is_relative(value) then {
        let cwd = stage1_stdlib_loader_current_directory()
        return path.join([cwd, value])
    }
    return value
}

// Port of stdlib_loader.ml `ancestors dir n`: yields `dir`, its parent, ...
// stopping early when dirname reaches a fixed point, for n >= 0.
function stage1_stdlib_loader_ancestors(dir: string, n: integer) -> [string] {
    let mutable out: [string] = []
    let mutable current = dir
    let mutable remaining = n
    let mutable running = true
    while running and remaining >= 0 {
        out.push(current)
        let parent = path.directory_name(current)
        if parent == current then {
            running = false
        } else {
            current = parent
            remaining -= 1
        }
    }
    return out
}

function stage1_stdlib_loader_stdlib_dir_candidates_with_extra(extra_dirs: [string]) -> [string] {
    let mutable candidates: [string] = []
    let mutable extra_index = 0
    while extra_index < extra_dirs.length() {
        candidates.push(extra_dirs[extra_index])
        extra_index += 1
    }
    when os.environment("X_STDLIB") is {
        Option.some(value: raw) => {
            if strings.trim(raw) != "" then {
                candidates.push(raw)
            }
        }
        Option.none => { }
    }
    let mutable bases: [string] = []
    when os.executable_path() is {
        Result.ok(value: exe) => {
            let exe_abs = stage1_stdlib_loader_absolute_path(exe)
            bases.push(path.directory_name(exe_abs))
        }
        Result.error(problem: _e) => { }
    }
    bases.push(stage1_stdlib_loader_current_directory())
    let mutable b = 0
    while b < bases.length() {
        let base_abs = stage1_stdlib_loader_absolute_path(bases[b])
        let ancestors = stage1_stdlib_loader_ancestors(base_abs, 8)
        let mutable i = 0
        while i < ancestors.length() {
            candidates.push(path.join([ancestors[i], "stdlib"]))
            i += 1
        }
        b += 1
    }
    return candidates
}

function stage1_stdlib_loader_stdlib_dir_candidates() -> [string] {
    let mutable extra: [string] = []
    return stage1_stdlib_loader_stdlib_dir_candidates_with_extra(extra)
}

// ---------------------------------------------------------------- recursive search

function stage1_stdlib_loader_sort_named_files(items: [Stage1StdlibLoaderNamedFile]) -> [Stage1StdlibLoaderNamedFile] {
    let mutable out: [Stage1StdlibLoaderNamedFile] = []
    let mutable i = 0
    while i < items.length() {
        let item = items[i]
        let mutable j = out.length()
        out.push(item)
        while j > 0 and item.rel_path < out[j - 1].rel_path {
            out[j] = out[j - 1]
            j -= 1
        }
        out[j] = item
        i += 1
    }
    return out
}

function stage1_stdlib_loader_collect_walk(depth: integer, max_depth: integer, current: string, rel: string, filename: string, mutable acc: [Stage1StdlibLoaderNamedFile]) {
    if depth > max_depth then {
        return
    }
    let mutable entries: [DirEntry] = []
    when filesystem.list_directory(current) is {
        Result.ok(value: listed) => { entries = listed }
        Result.error(problem: _e) => { entries = [] }
    }
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        let entry_name = entry.name
        if entry_name != "." and entry_name != ".." then {
            let child_path = path.join([current, entry_name])
            let mutable rel_path = entry_name
            if rel.length() > 0 then {
                rel_path = rel + "/" + entry_name
            }
            if entry.is_directory then {
                stage1_stdlib_loader_collect_walk(depth + 1, max_depth, child_path, rel_path, filename, acc)
            } else if entry_name == filename and entry.is_file then {
                acc.push(Stage1StdlibLoaderNamedFile(rel_path: rel_path, full_path: child_path))
            }
        }
        i += 1
    }
}

// Port of stdlib_loader.ml `collect_named_files`: recursively collects
// regular files named `filename` below `dir`, bounded in depth, sorted by
// relative path for deterministic diagnostics.
function stage1_stdlib_loader_collect_named_files(dir: string, filename: string, max_depth: integer) -> [Stage1StdlibLoaderNamedFile] {
    let mutable acc: [Stage1StdlibLoaderNamedFile] = []
    stage1_stdlib_loader_collect_walk(0, max_depth, dir, "", filename, acc)
    return stage1_stdlib_loader_sort_named_files(acc)
}

function stage1_stdlib_loader_nested_candidates(layer_dirs: [string], filename: string) -> [Stage1StdlibLoaderNamedFile] {
    let mutable out: [Stage1StdlibLoaderNamedFile] = []
    let mutable i = 0
    while i < layer_dirs.length() {
        let layer_dir = layer_dirs[i]
        if stage1_stdlib_loader_is_dir(layer_dir) then {
            let found = stage1_stdlib_loader_collect_named_files(layer_dir, filename, 16)
            let mutable j = 0
            while j < found.length() {
                out.push(found[j])
                j += 1
            }
        }
        i += 1
    }
    return out
}

function stage1_stdlib_loader_join_path_parts(parts: [string], filename: string) -> string {
    let mutable all: [string] = []
    let mutable i = 0
    while i < parts.length() {
        all.push(parts[i])
        i += 1
    }
    all.push(filename)
    return path.join(all)
}

function stage1_stdlib_loader_mark_seen(mutable seen: {string: integer}, key: string) {
    maps.set(seen, key, 1)
}

function stage1_stdlib_loader_find_in_stdlib_dir(dir: string, spec: Stage1StdlibLoaderModuleSpec) -> Stage1StdlibLoaderLookup {
    let filename = spec.name + ".x"
    let mutable layer_dirs: [string] = []
    let mutable li = 0
    while li < STAGE1_STDLIB_LOADER_MODULE_LAYERS.length() {
        layer_dirs.push(path.join([dir, STAGE1_STDLIB_LOADER_MODULE_LAYERS[li]]))
        li += 1
    }
    if spec.parts.length() == 1 then {
        let mutable legacy: [string] = []
        let root_file = path.join([dir, filename])
        if stage1_stdlib_loader_is_regular_file(root_file) then {
            legacy.push(root_file)
        }
        let mutable lj = 0
        while lj < layer_dirs.length() {
            let layer_file = path.join([layer_dirs[lj], filename])
            if stage1_stdlib_loader_is_regular_file(layer_file) then {
                legacy.push(layer_file)
            }
            lj += 1
        }
        let nested = stage1_stdlib_loader_nested_candidates(layer_dirs, filename)
        let mutable seen: {string: integer} = {}
        let mutable merged: [string] = []
        let mutable i = 0
        while i < legacy.length() {
            let candidate = legacy[i]
            let key = stage1_stdlib_loader_absolute_path(candidate)
            if not maps.contains_key(seen, key) then {
                stage1_stdlib_loader_mark_seen(seen, key)
                merged.push(candidate)
            }
            i += 1
        }
        i = 0
        while i < nested.length() {
            let candidate = nested[i].full_path
            let key = stage1_stdlib_loader_absolute_path(candidate)
            if not maps.contains_key(seen, key) then {
                stage1_stdlib_loader_mark_seen(seen, key)
                merged.push(candidate)
            }
            i += 1
        }
        if merged.length() == 0 then {
            return Stage1StdlibLoaderLookup.lookup_missing
        }
        if merged.length() == 1 then {
            return Stage1StdlibLoaderLookup.lookup_found(path: merged[0])
        }
        let mutable sorted = stage1_stdlib_loader_copy_strings(merged)
        filesystem.sort_strings(sorted)
        return Stage1StdlibLoaderLookup.lookup_ambiguous(paths: sorted)
    }
    let first = spec.parts[0]
    let mutable parents: [string] = []
    let mutable pi = 0
    while pi < spec.parts.length() - 1 {
        parents.push(spec.parts[pi])
        pi += 1
    }
    let rel = stage1_stdlib_loader_join_path_parts(parents, filename)
    if stage1_stdlib_loader_is_layer(first) then {
        let candidate = path.join([dir, rel])
        if stage1_stdlib_loader_is_regular_file(candidate) then {
            return Stage1StdlibLoaderLookup.lookup_found(path: candidate)
        }
        return Stage1StdlibLoaderLookup.lookup_missing
    }
    let mutable exact: [string] = []
    let mutable ei = 0
    while ei < layer_dirs.length() {
        let candidate = path.join([layer_dirs[ei], rel])
        if stage1_stdlib_loader_is_regular_file(candidate) then {
            exact.push(candidate)
        }
        ei += 1
    }
    if exact.length() > 0 then {
        if exact.length() == 1 then {
            return Stage1StdlibLoaderLookup.lookup_found(path: exact[0])
        }
        let mutable sorted_exact = stage1_stdlib_loader_copy_strings(exact)
        filesystem.sort_strings(sorted_exact)
        return Stage1StdlibLoaderLookup.lookup_ambiguous(paths: sorted_exact)
    }
    let suffix = stage1_stdlib_loader_join_strings(spec.parts, "/") + ".x"
    let mutable matches: [string] = []
    let mutable mi = 0
    while mi < layer_dirs.length() {
        let layer_dir = layer_dirs[mi]
        if stage1_stdlib_loader_is_dir(layer_dir) then {
            let found = stage1_stdlib_loader_collect_named_files(layer_dir, filename, 16)
            let mutable fi = 0
            while fi < found.length() {
                let entry = found[fi]
                let mutable matched = false
                if entry.rel_path == suffix then {
                    matched = true
                } else if entry.rel_path.length() > suffix.length() and strings.ends_with("/" + entry.rel_path, suffix) then {
                    matched = true
                }
                if matched then {
                    matches.push(entry.full_path)
                }
                fi += 1
            }
        }
        mi += 1
    }
    let unique = stage1_stdlib_loader_sort_unique_strings(matches)
    if unique.length() == 0 then {
        return Stage1StdlibLoaderLookup.lookup_missing
    }
    if unique.length() == 1 then {
        return Stage1StdlibLoaderLookup.lookup_found(path: unique[0])
    }
    return Stage1StdlibLoaderLookup.lookup_ambiguous(paths: unique)
}

function stage1_stdlib_loader_find_module_file_with_extra(spec: Stage1StdlibLoaderModuleSpec, extra_dirs: [string]) -> Stage1StdlibLoaderLookup {
    let candidates = stage1_stdlib_loader_stdlib_dir_candidates_with_extra(extra_dirs)
    let mutable i = 0
    while i < candidates.length() {
        let dir = candidates[i]
        if stage1_stdlib_loader_is_dir(dir) then {
            when stage1_stdlib_loader_find_in_stdlib_dir(dir, spec) is {
                Stage1StdlibLoaderLookup.lookup_missing => { }
                Stage1StdlibLoaderLookup.lookup_found(path: found_path) => {
                    return Stage1StdlibLoaderLookup.lookup_found(path: found_path)
                }
                Stage1StdlibLoaderLookup.lookup_ambiguous(paths: paths) => {
                    return Stage1StdlibLoaderLookup.lookup_ambiguous(paths: paths)
                }
            }
        }
        i += 1
    }
    return Stage1StdlibLoaderLookup.lookup_missing
}

// ---------------------------------------------------------------- declaration helpers

function stage1_stdlib_loader_tag_func(fd: Stage1AstFuncDecl, module_name: string) -> Stage1AstFuncDecl {
    return Stage1AstFuncDecl(
        fname: fd.fname,
        ftype_params: fd.ftype_params,
        fparams: fd.fparams,
        fret: fd.fret,
        fbody: fd.fbody,
        fmethod: fd.fmethod,
        fexport: fd.fexport,
        fnaked: fd.fnaked,
        fpos: fd.fpos,
        fmodule: Option.some(value: module_name))
}

function stage1_stdlib_loader_tag_decl(module_name: string, decl: Stage1AstDecl) -> Stage1AstDecl {
    when decl is {
        Stage1AstDecl.d_function(value: fd) => {
            return Stage1AstDecl.d_function(value: stage1_stdlib_loader_tag_func(fd, module_name))
        }
        Stage1AstDecl.d_record(value: rd) => {
            let mutable methods: [Stage1AstFuncDecl] = []
            let mutable i = 0
            while i < rd.rec_methods.length() {
                methods.push(stage1_stdlib_loader_tag_func(rd.rec_methods[i], module_name))
                i += 1
            }
            let tagged = Stage1AstRecordDecl(
                rec_name: rd.rec_name,
                rec_type_params: rd.rec_type_params,
                rec_fields: rd.rec_fields,
                rec_methods: methods,
                rec_pos: rd.rec_pos,
                rec_export: rd.rec_export)
            return Stage1AstDecl.d_record(value: tagged)
        }
        _ => { return decl }
    }
    return decl
}

function stage1_stdlib_loader_loaded_decls(module_name: string, decls: [Stage1AstDecl]) -> [Stage1AstDecl] {
    let mutable out: [Stage1AstDecl] = []
    let mutable i = 0
    while i < decls.length() {
        let decl = decls[i]
        let mutable skip = false
        when decl is {
            Stage1AstDecl.d_module(name: _n, pos: _p) => { skip = true }
            Stage1AstDecl.d_import(path: _path, alias_name: _alias, pos: _p) => { skip = true }
            _ => { }
        }
        if not skip then {
            out.push(stage1_stdlib_loader_tag_decl(module_name, decl))
        }
        i += 1
    }
    return out
}

function stage1_stdlib_loader_decl_symbols(decls: [Stage1AstDecl]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < decls.length() {
        when decls[i] is {
            Stage1AstDecl.d_function(value: fd) => { out.push(fd.fname) }
            Stage1AstDecl.d_record(value: rd) => { out.push(rd.rec_name) }
            Stage1AstDecl.d_choice(value: cd) => { out.push(cd.choice_name) }
            Stage1AstDecl.d_interface(value: idf) => { out.push(idf.iface_name) }
            Stage1AstDecl.d_newtype(name: n, type_params: _tp, ty: _ty, pos: _p) => { out.push(n) }
            Stage1AstDecl.d_alias(name: n, type_params: _tp, ty: _ty, pos: _p) => { out.push(n) }
            Stage1AstDecl.d_constant(name: n, ty: _ty, value: _v, pos: _p) => { out.push(n) }
            _ => { }
        }
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- state and DFS visit

function stage1_stdlib_loader_make_state_with_extra(extra_dirs: [string]) -> Stage1StdlibLoaderState {
    let mutable states: {string: integer} = {}
    let mutable loaded_names: {string: Stage1StdlibLoaderLoadedName} = {}
    let mutable finished: [Stage1StdlibLoaderFinished] = []
    let mutable constant_modules: [(string, string)] = []
    let mutable module_exports: [(string, [string])] = []
    let mutable module_symbols: [(string, [string])] = []
    let mutable extra: [string] = []
    let mutable ei = 0
    while ei < extra_dirs.length() {
        extra.push(extra_dirs[ei])
        ei += 1
    }
    return Stage1StdlibLoaderState(
        states: states,
        loaded_names: loaded_names,
        finished: finished,
        constant_modules: constant_modules,
        module_exports: module_exports,
        module_symbols: module_symbols,
        extra_dirs: extra)
}

function stage1_stdlib_loader_state_set(mutable st: Stage1StdlibLoaderState, key: string, value: integer) {
    let mutable states = st.states
    maps.set(states, key, value)
}

function stage1_stdlib_loader_state_get(st: Stage1StdlibLoaderState, key: string) -> Option<integer> {
    return maps.get(st.states, key)
}

function stage1_stdlib_loader_loaded_name_set(mutable st: Stage1StdlibLoaderState, name: string, entry: Stage1StdlibLoaderLoadedName) {
    let mutable loaded_names = st.loaded_names
    maps.set(loaded_names, name, entry)
}

function stage1_stdlib_loader_loaded_name_get(st: Stage1StdlibLoaderState, name: string) -> Option<Stage1StdlibLoaderLoadedName> {
    return maps.get(st.loaded_names, name)
}

function stage1_stdlib_loader_read_module_text(spec_raw: string, module_path: string, import_pos: Stage1AstPos) -> string {
    when filesystem.read_text(module_path) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => {
            stage1_stdlib_loader_fail_pos(import_pos,
                "cannot read module `" + spec_raw + "`: " + e.message)
        }
    }
    return ""
}

function stage1_stdlib_loader_parse_module(source: string, spec_raw: string, module_path: string) -> Stage1AstProgram {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => { return program }
        Result.error(problem: e) => {
            stage1_stdlib_loader_fail_at(e.line, e.column, e.offset,
                "in module `" + spec_raw + "` (" + module_path + "): " + e.message)
        }
    }
    return Stage1AstProgram(
        module_name: Option.none,
        declarations: [],
        module_imports: [],
        constant_modules: [],
        decl_exports: [],
        module_exports: [],
        module_symbols: [])
}

function stage1_stdlib_loader_visit_found(mutable st: Stage1StdlibLoaderState, spec: Stage1StdlibLoaderModuleSpec, import_pos: Stage1AstPos, found_path: string) {
    let key = stage1_stdlib_loader_absolute_path(found_path)
    when stage1_stdlib_loader_state_get(st, key) is {
        Option.some(value: status) => {
            if status == 2 then {
                return
            }
            if status == 1 then {
                stage1_stdlib_loader_fail_pos(import_pos,
                    "circular import involving module `" + spec.raw + "`")
            }
        }
        Option.none => { }
    }
    when stage1_stdlib_loader_loaded_name_get(st, spec.name) is {
        Option.some(value: previous) => {
            if previous.prev_path != key then {
                stage1_stdlib_loader_fail_pos(import_pos,
                    "module name `" + spec.name + "` collides between `" + previous.prev_raw
                    + "` (" + previous.prev_path + ") and `" + spec.raw + "` (" + found_path + ")")
            }
        }
        Option.none => { }
    }
    stage1_stdlib_loader_state_set(st, key, 1)
    let source = stage1_stdlib_loader_read_module_text(spec.raw, found_path, import_pos)
    let mprog = stage1_stdlib_loader_parse_module(source, spec.raw, found_path)
    when mprog.module_name is {
        Option.some(value: declared) => {
            if declared != spec.name then {
                stage1_stdlib_loader_fail_pos(import_pos,
                    "module `" + spec.raw + "` declares itself as `" + declared + "`")
            }
        }
        Option.none => { }
    }
    stage1_stdlib_loader_loaded_name_set(st, spec.name,
        Stage1StdlibLoaderLoadedName(prev_path: key, prev_raw: spec.raw))
    let mutable m_imports: [Stage1StdlibLoaderImportRef] = []
    let mutable di = 0
    while di < mprog.declarations.length() {
        when mprog.declarations[di] is {
            Stage1AstDecl.d_import(path: dep_raw, alias_name: dep_alias, pos: dep_pos) => {
                m_imports.push(stage1_stdlib_loader_resolve_import(dep_raw, dep_alias, dep_pos))
            }
            _ => { }
        }
        di += 1
    }
    let mutable seen_aliases: {string: integer} = {}
    let mutable ii = 0
    while ii < m_imports.length() {
        let ref = m_imports[ii]
        if maps.contains_key(seen_aliases, ref.ref_alias) then {
            stage1_stdlib_loader_fail_pos(ref.ref_pos,
                "the import name `" + ref.ref_alias + "` is already used by another import")
        }
        stage1_stdlib_loader_mark_seen(seen_aliases, ref.ref_alias)
        stage1_stdlib_loader_visit(st, ref.ref_spec, ref.ref_pos)
        ii += 1
    }
    let mutable ci = 0
    while ci < mprog.declarations.length() {
        when mprog.declarations[ci] is {
            Stage1AstDecl.d_constant(name: cname, ty: _ty, value: _value, pos: _p) => {
                st.constant_modules.push((cname, spec.name))
            }
            _ => { }
        }
        ci += 1
    }
    let symbols = stage1_stdlib_loader_decl_symbols(mprog.declarations)
    st.module_symbols.push((spec.name, symbols))
    if mprog.decl_exports.length() > 0 then {
        st.module_exports.push((spec.name, mprog.decl_exports))
    }
    let decls = stage1_stdlib_loader_loaded_decls(spec.name, mprog.declarations)
    let mutable imports: [(string, string)] = []
    let mutable mi = 0
    while mi < m_imports.length() {
        imports.push((m_imports[mi].ref_alias, m_imports[mi].ref_spec.name))
        mi += 1
    }
    st.finished.push(Stage1StdlibLoaderFinished(
        finished_name: spec.name,
        finished_decls: decls,
        finished_imports: imports))
    stage1_stdlib_loader_state_set(st, key, 2)
}

function stage1_stdlib_loader_visit(mutable st: Stage1StdlibLoaderState, spec: Stage1StdlibLoaderModuleSpec, import_pos: Stage1AstPos) {
    when stage1_stdlib_loader_find_module_file_with_extra(spec, st.extra_dirs) is {
        Stage1StdlibLoaderLookup.lookup_missing => {
            stage1_stdlib_loader_fail_pos(import_pos, "unknown module `" + spec.raw + "`")
        }
        Stage1StdlibLoaderLookup.lookup_ambiguous(paths: paths) => {
            stage1_stdlib_loader_fail_pos(import_pos,
                "ambiguous module `" + spec.raw + "`: duplicate module basename found in "
                + stage1_stdlib_loader_join_strings(paths, ", "))
        }
        Stage1StdlibLoaderLookup.lookup_found(path: found_path) => {
            stage1_stdlib_loader_visit_found(st, spec, import_pos, found_path)
        }
    }
}

// ---------------------------------------------------------------- public API

function stage1_stdlib_loader_load_imports_with_dirs(program: Stage1AstProgram, extra_dirs: [string]) -> Stage1AstProgram {
    let mutable st = stage1_stdlib_loader_make_state_with_extra(extra_dirs)
    let mutable root_imports: [Stage1StdlibLoaderImportRef] = []
    let mutable di = 0
    while di < program.declarations.length() {
        when program.declarations[di] is {
            Stage1AstDecl.d_import(path: raw, alias_name: alias_opt, pos: import_pos) => {
                root_imports.push(stage1_stdlib_loader_resolve_import(raw, alias_opt, import_pos))
            }
            _ => { }
        }
        di += 1
    }
    let mutable ri = 0
    while ri < root_imports.length() {
        let ref = root_imports[ri]
        stage1_stdlib_loader_visit(st, ref.ref_spec, ref.ref_pos)
        ri += 1
    }
    let mutable rewritten: [Stage1AstDecl] = []
    let mutable rj = 0
    while rj < program.declarations.length() {
        when program.declarations[rj] is {
            Stage1AstDecl.d_import(path: raw, alias_name: alias_opt, pos: import_pos) => {
                let resolved = stage1_stdlib_loader_resolve_import(raw, alias_opt, import_pos)
                rewritten.push(Stage1AstDecl.d_import(
                    path: resolved.ref_spec.name,
                    alias_name: Option.some(value: resolved.ref_alias),
                    pos: import_pos))
            }
            _ => { rewritten.push(program.declarations[rj]) }
        }
        rj += 1
    }
    if st.finished.length() == 0 then {
        let mutable exports_all: [(string, [string])] = []
        let mutable ei = 0
        while ei < program.module_exports.length() {
            exports_all.push(program.module_exports[ei])
            ei += 1
        }
        ei = 0
        while ei < st.module_exports.length() {
            exports_all.push(st.module_exports[ei])
            ei += 1
        }
        let mutable symbols_all: [(string, [string])] = []
        let mutable si = 0
        while si < program.module_symbols.length() {
            symbols_all.push(program.module_symbols[si])
            si += 1
        }
        si = 0
        while si < st.module_symbols.length() {
            symbols_all.push(st.module_symbols[si])
            si += 1
        }
        return Stage1AstProgram(
            module_name: program.module_name,
            declarations: rewritten,
            module_imports: program.module_imports,
            constant_modules: program.constant_modules,
            decl_exports: program.decl_exports,
            module_exports: exports_all,
            module_symbols: symbols_all)
    }
    let mutable extra: [Stage1AstDecl] = []
    let mutable module_imports: [(string, [(string, string)])] = []
    let mutable fi = 0
    while fi < st.finished.length() {
        let mod_entry = st.finished[fi]
        let mutable dj = 0
        while dj < mod_entry.finished_decls.length() {
            extra.push(mod_entry.finished_decls[dj])
            dj += 1
        }
        if mod_entry.finished_imports.length() > 0 then {
            module_imports.push((mod_entry.finished_name, mod_entry.finished_imports))
        }
        fi += 1
    }
    let mutable declarations: [Stage1AstDecl] = []
    let mutable di2 = 0
    while di2 < extra.length() {
        declarations.push(extra[di2])
        di2 += 1
    }
    di2 = 0
    while di2 < rewritten.length() {
        declarations.push(rewritten[di2])
        di2 += 1
    }
    let mutable imports_all: [(string, [(string, string)])] = []
    let mutable mi = 0
    while mi < module_imports.length() {
        imports_all.push(module_imports[mi])
        mi += 1
    }
    mi = 0
    while mi < program.module_imports.length() {
        imports_all.push(program.module_imports[mi])
        mi += 1
    }
    let mutable constants_all: [(string, string)] = []
    let mutable ci = 0
    while ci < st.constant_modules.length() {
        constants_all.push(st.constant_modules[ci])
        ci += 1
    }
    ci = 0
    while ci < program.constant_modules.length() {
        constants_all.push(program.constant_modules[ci])
        ci += 1
    }
    let mutable exports_all: [(string, [string])] = []
    let mutable ei = 0
    while ei < st.module_exports.length() {
        exports_all.push(st.module_exports[ei])
        ei += 1
    }
    ei = 0
    while ei < program.module_exports.length() {
        exports_all.push(program.module_exports[ei])
        ei += 1
    }
    let mutable symbols_all: [(string, [string])] = []
    let mutable si = 0
    while si < st.module_symbols.length() {
        symbols_all.push(st.module_symbols[si])
        si += 1
    }
    si = 0
    while si < program.module_symbols.length() {
        symbols_all.push(program.module_symbols[si])
        si += 1
    }
    return Stage1AstProgram(
        module_name: program.module_name,
        declarations: declarations,
        module_imports: imports_all,
        constant_modules: constants_all,
        decl_exports: program.decl_exports,
        module_exports: exports_all,
        module_symbols: symbols_all)
}

function stage1_stdlib_loader_load_imports(program: Stage1AstProgram) -> Stage1AstProgram {
    let mutable extra: [string] = []
    return stage1_stdlib_loader_load_imports_with_dirs(program, extra)
}

function stage1_stdlib_loader_load_imports_result(program: Stage1AstProgram) -> Result<Stage1AstProgram, Stage1StdlibLoaderError> {
    let mutable extra: [string] = []
    return stage1_stdlib_loader_load_imports_result_with_dirs(program, extra)
}

function stage1_stdlib_loader_load_imports_result_with_dirs(program: Stage1AstProgram, extra_dirs: [string]) -> Result<Stage1AstProgram, Stage1StdlibLoaderError> {
    try {
        let loaded = stage1_stdlib_loader_load_imports_with_dirs(program, extra_dirs)
        return Result.ok(value: loaded)
    } catch e: Stage1StdlibLoaderError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1StdlibLoaderError(message: "unreachable", line: 0, column: 0, offset: 0))
}

// ---- end bundled copy of src/stage1_stdlib_loader.x ----

// ---- begin bundled copy of src/stage1_interface_check.x ----
// X stage1 self-hosting compiler: interface consistency checks
// (module stage1_interface_check)
//
// A from-scratch X port of compiler/lib/interface_check.ml operating on the
// stage1 AST from stage1_ast.x.  It performs the syntax-independent frontend
// checks that run after module loading and before lowering:
//
//   - duplicate interface declaration names;
//   - duplicate method names or type parameters inside an interface;
//   - malformed method signatures (repeated/out-of-place `self`, duplicate
//     parameter names);
//   - opt-in record implementation checks for the `<I>Impl` naming
//     convention: a record named `<I>Impl` claims to implement an interface
//     `<I>` declared in the same program.  Records ending in `Impl` with no
//     matching interface are ignored so legacy modules such as `TraitImpl`
//     remain unaffected.
//
// Type comparisons use the AST type structure.  Signatures that mention
// generic type parameters (`<T>` / method `<U>`), aliases, `Self`, `any` or
// `_` are treated conservatively as compatible so generic or aliased legacy
// code is not rejected.  Concrete mismatches such as `integer` versus
// `string`, different named types, wrong tuple/list/function shape, or
// parameter/return arity differences are reported.
//
// Public API:
//   stage1_interface_check_program(program: Stage1AstProgram)
//       -> Result<unit, Stage1InterfaceError>
// Diagnostics carry the 1-based line / UTF-8 byte column position of the
// AST node reported by the OCaml checker, with the same message wording.



record Stage1InterfaceError {
    message: string,
    line: integer,
    column: integer,
}

// ---------------------------------------------------------------- error helper

function stage1_interface_check_fail(pos: Stage1AstPos, message: string) {
    throw Stage1InterfaceError(message: message, line: pos.line, column: pos.column)
}

// ---------------------------------------------------------------- small helpers

function stage1_interface_check_list_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_interface_check_extend_strings(mutable target: [string], items: [string]) {
    let mutable i = 0
    while i < items.length() {
        target.push(items[i])
        i += 1
    }
}

function stage1_interface_check_option_string_equal(a: Option<string>, b: Option<string>) -> boolean {
    when a is {
        Option.some(value: x) => {
            when b is {
                Option.some(value: y) => { return x == y }
                Option.none => { return false }
            }
        }
        Option.none => {
            when b is {
                Option.some(value: _y) => { return false }
                Option.none => { return true }
            }
        }
    }
    return false
}

// Byte-order / scalar-order string comparison (identical for UTF-8).
function stage1_interface_check_string_compare(a: string, b: string) -> integer {
    let a_length = a.length()
    let b_length = b.length()
    let mutable limit = a_length
    if b_length < limit then {
        limit = b_length
    }
    let mutable i = 0
    while i < limit {
        let a_code = a[i] as integer
        let b_code = b[i] as integer
        if a_code < b_code then {
            return -1
        }
        if a_code > b_code then {
            return 1
        }
        i += 1
    }
    if a_length < b_length then {
        return -1
    }
    if a_length > b_length then {
        return 1
    }
    return 0
}

function stage1_interface_check_sort_strings(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    let mutable j = 1
    while j < out.length() {
        let key = out[j]
        let mutable k = j - 1
        while k >= 0 and stage1_interface_check_string_compare(out[k], key) > 0 {
            out[k + 1] = out[k]
            k -= 1
        }
        out[k + 1] = key
        j += 1
    }
    return out
}

function stage1_interface_check_string_lists_equal(xs: [string], ys: [string]) -> boolean {
    if xs.length() != ys.length() then {
        return false
    }
    let mutable i = 0
    while i < xs.length() {
        if xs[i] != ys[i] then {
            return false
        }
        i += 1
    }
    return true
}

// Renders a type exactly like Ast.string_of_type in interface_check.ml.
// Note that function types follow the OCaml layout
// `function(args -> ret)` (omitting ` -> unit`), which differs from the
// stage1_ast dump helper for non-unit returns.
function stage1_interface_check_join_type_texts(items: [Stage1AstTyp], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(stage1_interface_check_type_text(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_interface_check_type_text(ty: Stage1AstTyp) -> string {
    when ty is {
        Stage1AstTyp.basic(name: n) => { return n }
        Stage1AstTyp.named(name: n, args: args) => {
            if args.length() == 0 then {
                return n
            }
            return n + "<" + stage1_interface_check_join_type_texts(args, ", ") + ">"
        }
        Stage1AstTyp.list_of(elem: e) => {
            return "[" + stage1_interface_check_type_text(e) + "]"
        }
        Stage1AstTyp.array_of(elem: e, length: n) => {
            return "[" + stage1_interface_check_type_text(e) + "; " + string(n) + "]"
        }
        Stage1AstTyp.map_of(key: k, value: v) => {
            return "{{" + stage1_interface_check_type_text(k) + ": " + stage1_interface_check_type_text(v) + "}}"
        }
        Stage1AstTyp.tuple_of(items: items) => {
            return "(" + stage1_interface_check_join_type_texts(items, ", ") + ")"
        }
        Stage1AstTyp.union_of(items: items) => {
            return stage1_interface_check_join_type_texts(items, " | ")
        }
        Stage1AstTyp.func_of(args: args, ret: r) => {
            let mutable head = "function(" + stage1_interface_check_join_type_texts(args, ", ")
            let mutable suffix = ""
            when r is {
                Stage1AstTyp.basic(name: n) => {
                    if n != "unit" then {
                        suffix = " -> " + stage1_interface_check_type_text(r)
                    }
                }
                _ => {
                    suffix = " -> " + stage1_interface_check_type_text(r)
                }
            }
            return head + suffix + ")"
        }
        Stage1AstTyp.channel_of(elem: e, direction: dir) => {
            when dir is {
                Option.some(value: d) => {
                    return "Channel<" + d + ": " + stage1_interface_check_type_text(e) + ">"
                }
                Option.none => {
                    return "Channel<" + stage1_interface_check_type_text(e) + ">"
                }
            }
        }
        Stage1AstTyp.infer => { return "_" }
    }
    return "?"
}

function stage1_interface_check_normalize_union(items: [Stage1AstTyp]) -> [string] {
    let mutable texts: [string] = []
    let mutable i = 0
    while i < items.length() {
        texts.push(stage1_interface_check_type_text(items[i]))
        i += 1
    }
    return stage1_interface_check_sort_strings(texts)
}

// ---------------------------------------------------------------- type compatibility

// A type is conservatively compatible when it mentions a declared type
// parameter, an alias, `Self`, or the dynamic/wildcard top type.
function stage1_interface_check_mentions_compatible_symbol(aliases: {string: boolean}, vars: [string], ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.infer => { return true }
        Stage1AstTyp.basic(name: _n) => { return false }
        Stage1AstTyp.named(name: n, args: args) => {
            if stage1_interface_check_list_contains(vars, n) then {
                return true
            }
            if n == "Self" or n == "any" then {
                return true
            }
            if n in aliases then {
                return true
            }
            let mutable i = 0
            while i < args.length() {
                if stage1_interface_check_mentions_compatible_symbol(aliases, vars, args[i]) then {
                    return true
                }
                i += 1
            }
            return false
        }
        Stage1AstTyp.list_of(elem: elem) => {
            return stage1_interface_check_mentions_compatible_symbol(aliases, vars, elem)
        }
        Stage1AstTyp.array_of(elem: elem, length: _n) => {
            return stage1_interface_check_mentions_compatible_symbol(aliases, vars, elem)
        }
        Stage1AstTyp.map_of(key: key, value: value) => {
            if stage1_interface_check_mentions_compatible_symbol(aliases, vars, key) then {
                return true
            }
            return stage1_interface_check_mentions_compatible_symbol(aliases, vars, value)
        }
        Stage1AstTyp.tuple_of(items: items) => {
            return stage1_interface_check_mentions_any(aliases, vars, items)
        }
        Stage1AstTyp.union_of(items: items) => {
            return stage1_interface_check_mentions_any(aliases, vars, items)
        }
        Stage1AstTyp.func_of(args: args, ret: ret) => {
            if stage1_interface_check_mentions_any(aliases, vars, args) then {
                return true
            }
            return stage1_interface_check_mentions_compatible_symbol(aliases, vars, ret)
        }
        Stage1AstTyp.channel_of(elem: elem, direction: _dir) => {
            return stage1_interface_check_mentions_compatible_symbol(aliases, vars, elem)
        }
    }
    return false
}

function stage1_interface_check_mentions_any(aliases: {string: boolean}, vars: [string], items: [Stage1AstTyp]) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if stage1_interface_check_mentions_compatible_symbol(aliases, vars, items[i]) then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_interface_check_types_list_compatible(aliases: {string: boolean}, vars: [string], xs: [Stage1AstTyp], ys: [Stage1AstTyp]) -> boolean {
    if xs.length() != ys.length() then {
        return false
    }
    let mutable i = 0
    while i < xs.length() {
        if not stage1_interface_check_types_compatible(aliases, vars, xs[i], ys[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_interface_check_types_compatible(aliases: {string: boolean}, vars: [string], a: Stage1AstTyp, b: Stage1AstTyp) -> boolean {
    if (stage1_interface_check_mentions_compatible_symbol(aliases, vars, a)
        or stage1_interface_check_mentions_compatible_symbol(aliases, vars, b)) then {
        return true
    }
    when a is {
        Stage1AstTyp.infer => { return true }
        Stage1AstTyp.basic(name: x) => {
            when b is {
                Stage1AstTyp.basic(name: y) => { return x == y }
                _ => { return false }
            }
        }
        Stage1AstTyp.named(name: n1, args: a1) => {
            when b is {
                Stage1AstTyp.named(name: n2, args: a2) => {
                    if n1 != n2 then {
                        return false
                    }
                    if a1.length() != a2.length() then {
                        return false
                    }
                    return stage1_interface_check_types_list_compatible(aliases, vars, a1, a2)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.list_of(elem: x) => {
            when b is {
                Stage1AstTyp.list_of(elem: y) => {
                    return stage1_interface_check_types_compatible(aliases, vars, x, y)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.array_of(elem: x, length: nx) => {
            when b is {
                Stage1AstTyp.array_of(elem: y, length: ny) => {
                    if nx != ny then {
                        return false
                    }
                    return stage1_interface_check_types_compatible(aliases, vars, x, y)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.map_of(key: k1, value: v1) => {
            when b is {
                Stage1AstTyp.map_of(key: k2, value: v2) => {
                    if not stage1_interface_check_types_compatible(aliases, vars, k1, k2) then {
                        return false
                    }
                    return stage1_interface_check_types_compatible(aliases, vars, v1, v2)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.tuple_of(items: xs) => {
            when b is {
                Stage1AstTyp.tuple_of(items: ys) => {
                    return stage1_interface_check_types_list_compatible(aliases, vars, xs, ys)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.union_of(items: xs) => {
            when b is {
                Stage1AstTyp.union_of(items: ys) => {
                    let nx = stage1_interface_check_normalize_union(xs)
                    let ny = stage1_interface_check_normalize_union(ys)
                    return stage1_interface_check_string_lists_equal(nx, ny)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.func_of(args: xs, ret: r1) => {
            when b is {
                Stage1AstTyp.func_of(args: ys, ret: r2) => {
                    if not stage1_interface_check_types_list_compatible(aliases, vars, xs, ys) then {
                        return false
                    }
                    return stage1_interface_check_types_compatible(aliases, vars, r1, r2)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.channel_of(elem: x, direction: d1) => {
            when b is {
                Stage1AstTyp.channel_of(elem: y, direction: d2) => {
                    if not stage1_interface_check_option_string_equal(d1, d2) then {
                        return false
                    }
                    return stage1_interface_check_types_compatible(aliases, vars, x, y)
                }
                _ => { return false }
            }
        }
    }
    return false
}

function stage1_interface_check_normalize_return(ret: Option<Stage1AstTyp>) -> Stage1AstTyp {
    when ret is {
        Option.some(value: t) => { return t }
        Option.none => { return Stage1AstTyp.basic(name: "unit") }
    }
    return Stage1AstTyp.basic(name: "unit")
}

// ---------------------------------------------------------------- interface declaration checks

function stage1_interface_check_unique_type_params(context: string, names: [string], pos: Stage1AstPos) {
    let mutable seen: {string: boolean} = {}
    let mutable i = 0
    while i < names.length() {
        let name = names[i]
        if name in seen then {
            stage1_interface_check_fail(pos,
                context + " declares type parameter `" + name + "` more than once")
            return
        }
        seen[name] = true
        i += 1
    }
}

function stage1_interface_check_self_params(iface: Stage1AstInterfaceDecl, m: Stage1AstFuncDecl) {
    let mutable selfs: [Stage1AstParam] = []
    let mutable i = 0
    while i < m.fparams.length() {
        if m.fparams[i].pself then {
            selfs.push(m.fparams[i])
        }
        i += 1
    }
    if selfs.length() == 0 then {
        return
    }
    if selfs.length() >= 2 then {
        let second = selfs[1]
        stage1_interface_check_fail(second.ppos,
            "interface `" + iface.iface_name + "` method `" + m.fname + "` declares `self` more than once")
        return
    }
    if m.fparams.length() > 0 and m.fparams[0].pself then {
        return
    }
    let only = selfs[0]
    stage1_interface_check_fail(only.ppos,
        "interface `" + iface.iface_name + "` method `" + m.fname + "` must declare `self` as its first parameter")
}

function stage1_interface_check_unique_params(iface: Stage1AstInterfaceDecl, m: Stage1AstFuncDecl) {
    let mutable seen: {string: boolean} = {}
    let mutable i = 0
    while i < m.fparams.length() {
        let p = m.fparams[i]
        if not p.pself then {
            if p.pname in seen then {
                stage1_interface_check_fail(p.ppos,
                    "interface `" + iface.iface_name + "` method `" + m.fname
                    + "` has duplicate parameter `" + p.pname + "`")
                return
            }
            seen[p.pname] = true
        }
        i += 1
    }
}

function stage1_interface_check_interface_decl(iface: Stage1AstInterfaceDecl) {
    stage1_interface_check_unique_type_params(
        "interface `" + iface.iface_name + "`",
        iface.iface_type_params,
        iface.iface_pos)
    let mutable methods: {string: Stage1AstPos} = {}
    let mutable i = 0
    while i < iface.iface_methods.length() {
        let (m, mpos) = iface.iface_methods[i]
        if m.fname in methods then {
            stage1_interface_check_fail(mpos,
                "interface `" + iface.iface_name + "` declares method `" + m.fname + "` more than once")
            return
        }
        methods[m.fname] = mpos
        stage1_interface_check_unique_type_params(
            "interface `" + iface.iface_name + "` method `" + m.fname + "`",
            m.ftype_params,
            mpos)
        stage1_interface_check_self_params(iface, m)
        stage1_interface_check_unique_params(iface, m)
        i += 1
    }
}

// ---------------------------------------------------------------- record implementation checks

function stage1_interface_check_impl_interface_name(rec_name: string) -> Option<string> {
    let suffix = "Impl"
    let n = rec_name.length()
    let s = suffix.length()
    if n > s then {
        let start = n - s
        let mutable i = 0
        let mutable matches = true
        while i < s {
            let a = rec_name[start + i] as integer
            let b = suffix[i] as integer
            if a != b then {
                matches = false
            }
            i += 1
        }
        if matches then {
            return Option.some(value: rec_name[from 0 until start])
        }
    }
    return Option.none
}

function stage1_interface_check_record_method_against_interface(
    aliases: {string: boolean},
    iface: Stage1AstInterfaceDecl,
    rd: Stage1AstRecordDecl,
    im: Stage1AstFuncDecl,
    rm: Stage1AstFuncDecl) {
    let mutable vars: [string] = []
    stage1_interface_check_extend_strings(vars, iface.iface_type_params)
    stage1_interface_check_extend_strings(vars, im.ftype_params)
    stage1_interface_check_extend_strings(vars, rd.rec_type_params)
    stage1_interface_check_extend_strings(vars, rm.ftype_params)
    let prefix = "record `" + rd.rec_name + "` method `" + im.fname + "` does not match interface `" + iface.iface_name + "`: "
    let iparams = im.fparams
    let rparams = rm.fparams
    let ni = iparams.length()
    let nr = rparams.length()
    if ni != nr then {
        let mutable plural = "s"
        if ni == 1 then {
            plural = ""
        }
        stage1_interface_check_fail(rm.fpos,
            prefix + "parameter count mismatch (interface has " + string(ni)
            + " parameter" + plural + ", record has " + string(nr) + ")")
        return
    }
    let mutable idx = 0
    while idx < ni {
        let ip = iparams[idx]
        let rp = rparams[idx]
        let param_no = idx + 1
        if ip.pself != rp.pself then {
            let mutable iface_desc = "does not use `self`"
            if ip.pself then {
                iface_desc = "expects `self`"
            }
            let mutable record_desc = "does not use `self`"
            if rp.pself then {
                record_desc = "uses `self`"
            }
            stage1_interface_check_fail(rm.fpos,
                prefix + "receiver mismatch at parameter " + string(param_no)
                + " (interface " + iface_desc + ", record " + record_desc + ")")
            return
        }
        if ip.pself then {
            if ip.pmutable != rp.pmutable then {
                let mutable iface_self = "self"
                if ip.pmutable then {
                    iface_self = "mutable self"
                }
                let mutable record_self = "self"
                if rp.pmutable then {
                    record_self = "mutable self"
                }
                stage1_interface_check_fail(rm.fpos,
                    prefix + "receiver mutability mismatch (interface expects `"
                    + iface_self + "`, record has `" + record_self + "`)")
                return
            }
        } else {
            if not stage1_interface_check_types_compatible(aliases, vars, ip.ptype, rp.ptype) then {
                stage1_interface_check_fail(rm.fpos,
                    prefix + "parameter " + string(param_no) + " (`" + rp.pname
                    + "`) type mismatch (interface expects `" + stage1_interface_check_type_text(ip.ptype)
                    + "`, record has `" + stage1_interface_check_type_text(rp.ptype) + "`)")
                return
            }
        }
        idx += 1
    }
    let iret = stage1_interface_check_normalize_return(im.fret)
    let rret = stage1_interface_check_normalize_return(rm.fret)
    if not stage1_interface_check_types_compatible(aliases, vars, iret, rret) then {
        stage1_interface_check_fail(rm.fpos,
            prefix + "return type mismatch (interface expects `" + stage1_interface_check_type_text(iret)
            + "`, record has `" + stage1_interface_check_type_text(rret) + "`)")
    }
}

function stage1_interface_check_collect_aliases(decls: [Stage1AstDecl]) -> {string: boolean} {
    let mutable aliases: {string: boolean} = {}
    let mutable i = 0
    while i < decls.length() {
        when decls[i] is {
            Stage1AstDecl.d_alias(name: n, type_params: _tps, ty: _ty, pos: _pos) => {
                aliases[n] = true
            }
            _ => { }
        }
        i += 1
    }
    return aliases
}

function stage1_interface_check_record_impl(
    aliases: {string: boolean},
    interfaces: {string: Stage1AstInterfaceDecl},
    rd: Stage1AstRecordDecl) {
    when stage1_interface_check_impl_interface_name(rd.rec_name) is {
        Option.some(value: iname) => {
            if iname in interfaces then {
                let iface = interfaces[iname]
                let mutable methods: {string: Stage1AstFuncDecl} = {}
                let mutable i = 0
                while i < rd.rec_methods.length() {
                    let m = rd.rec_methods[i]
                    if not (m.fname in methods) then {
                        methods[m.fname] = m
                    }
                    i += 1
                }
                let mutable j = 0
                while j < iface.iface_methods.length() {
                    let (im, _impos) = iface.iface_methods[j]
                    if im.fname in methods then {
                        let rm = methods[im.fname]
                        stage1_interface_check_record_method_against_interface(aliases, iface, rd, im, rm)
                    } else {
                        stage1_interface_check_fail(rd.rec_pos,
                            "record `" + rd.rec_name + "` does not implement interface `"
                            + iface.iface_name + "`: missing method `" + im.fname + "`")
                        return
                    }
                    j += 1
                }
            }
        }
        Option.none => { }
    }
}

// ---------------------------------------------------------------- program entry

// Throwing checker: raises Stage1InterfaceError on the first problem found.
function stage1_interface_check_program_or_throw(program: Stage1AstProgram) {
    let decls = program.declarations
    let aliases = stage1_interface_check_collect_aliases(decls)
    let mutable interfaces: {string: Stage1AstInterfaceDecl} = {}
    let mutable seen_interfaces: {string: Stage1AstPos} = {}
    let mutable i = 0
    while i < decls.length() {
        when decls[i] is {
            Stage1AstDecl.d_interface(value: iface) => {
                if iface.iface_name in seen_interfaces then {
                    let first = seen_interfaces[iface.iface_name]
                    stage1_interface_check_fail(iface.iface_pos,
                        "interface `" + iface.iface_name
                        + "` is declared more than once (first declaration at line "
                        + string(first.line) + ", column " + string(first.column) + ")")
                    return
                }
                seen_interfaces[iface.iface_name] = iface.iface_pos
                stage1_interface_check_interface_decl(iface)
                interfaces[iface.iface_name] = iface
            }
            _ => { }
        }
        i += 1
    }
    let mutable j = 0
    while j < decls.length() {
        when decls[j] is {
            Stage1AstDecl.d_record(value: rd) => {
                stage1_interface_check_record_impl(aliases, interfaces, rd)
            }
            _ => { }
        }
        j += 1
    }
}

// Public API: run all interface checks on `program`.  Diagnostics are
// returned as Result.error with the 1-based line / UTF-8 byte column.
function stage1_interface_check_program(program: Stage1AstProgram) -> Result<unit, Stage1InterfaceError> {
    try {
        stage1_interface_check_program_or_throw(program)
        return Result.ok(value: ())
    } catch err: Stage1InterfaceError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1InterfaceError(message: "unreachable", line: 0, column: 0))
}

// ---- end bundled copy of src/stage1_interface_check.x ----

// ---- begin bundled copy of src/stage1_lower.x ----
// X stage1 self-hosting compiler: lowering from AST to XIR (module stage1_lower)
//
// A from-scratch X port of compiler/lib/lower.ml operating on the stage1 AST
// (stage1_ast) and producing XIR values from stage1_xir.  The port mirrors
// OCaml's slot allocation, label numbering, function/record/choice ordering
// and error diagnostics as closely as possible so that `x xir` dumps can be
// compared byte-for-byte between the OCaml compiler and this module.
//
// Public API:
//   stage1_lower_lower_program(program) -> Stage1XirProgram
//       throws Stage1LowerError (message, 1-based line, 1-based column) on
//       the first semantic error, like the OCaml lowerer's Ast.Error.
//   stage1_lower_lower_program_result(program)
//       -> Result<Stage1XirProgram, Stage1LowerError>
//
// Inline assembly (`asm`/`naked_asm`) and top-level `asm` declarations are
// lowered like OCaml lower.ml's EInlineAsm / DGlobalAsm.



record Stage1LowerError {
    message: string,
    line: integer,
    column: integer,
}

record Stage1LowerRecordEntry {
    re_name: string,
    re_id: integer,
    re_fields: [Stage1AstFieldDecl],
    re_methods: {string: Stage1AstFuncDecl},
}

record Stage1LowerChoiceVariant {
    cv_name: string,
    cv_id: integer,
    cv_fields: [Stage1AstFieldDecl],
}

record Stage1LowerChoiceEntry {
    ce_name: string,
    ce_id: integer,
    ce_variants: {string: Stage1LowerChoiceVariant},
    ce_list: [Stage1LowerChoiceVariant],
}

record Stage1LowerConstEntry {
    co_name: string,
    co_type: Option<Stage1AstTyp>,
    co_expr: Stage1AstExpr,
    co_pos: Stage1AstPos,
}

record Stage1LowerExtraFunc {
    ex_fd: Stage1AstFuncDecl,
    ex_capture_count: integer,
    ex_capture_boxed: [boolean],
}

record Stage1LowerInfo {
    funcs: {string: Stage1AstFuncDecl},
    records: {string: Stage1LowerRecordEntry},
    choices: {string: Stage1LowerChoiceEntry},
    aliases: {string: Stage1AstTyp},
    newtypes: {string: Stage1AstTyp},
    constants: {string: Stage1LowerConstEntry},
    constant_order: [Stage1LowerConstEntry],
    imports: {string: string},
    module_imports: {string: {string: string}},
    constant_modules: {string: string},
    module_exports: {string: [string]},
    module_symbols: {string: [string]},
    type_ids: integer,
    decl_names: {string: Stage1AstPos},
    records_meta: [Stage1XirRecordMeta],
    choices_meta: [Stage1XirChoiceMeta],
    extra_functions: [Stage1LowerExtraFunc],
    lambda_counter: integer,
}

record Stage1LowerBinding {
    b_slot: integer,
    b_mutable: boolean,
    b_boxed: boolean,
}

record Stage1LowerLoopCtx {
    l_label: Option<string>,
    l_break: integer,
    l_continue: integer,
    l_id: integer,
}

record Stage1LowerTryCleanup {
    tc_id: integer,
    tc_finally: [Stage1AstStmt],
    tc_outer_handlers: [integer],
    tc_outer_loops: [integer],
}

record Stage1LowerScope {
    sc_items: [(string, Stage1LowerBinding)],
}

record Stage1LowerCtx {
    info: Stage1LowerInfo,
    nslots: integer,
    code: [Stage1XirInstr],
    next_label: integer,
    loops: [Stage1LowerLoopCtx],
    scopes: [Stage1LowerScope],
    slot_types: {integer: Stage1AstTyp},
    slot_declared: {integer: Stage1AstTyp},
    imports: {string: string},
    ret_type: Option<Stage1AstTyp>,
    fname: string,
    type_params: [string],
    module_name: Option<string>,
    handlers: [integer],
    try_cleanups: [Stage1LowerTryCleanup],
    rethrow_label: Option<integer>,
    box_mutable_locals: boolean,
    in_naked: boolean,
    task_group: Option<integer>,
}

choice Stage1LowerRoot {
    root_var(name: string),
    root_self,
}

choice Stage1LowerInferred {
    ibottom,
    iknown(ty: Stage1AstTyp),
    itop,
}

record Stage1LowerParamSpec {
    ps_name: string,
    ps_type: Stage1AstTyp,
    ps_default: Option<Stage1AstExpr>,
}

record Stage1LowerFieldInfo {
    fi_record_id: integer,
    fi_index: integer,
    fi_type: Stage1AstTyp,
}

// ---------------------------------------------------------------- builtin tables

constant STAGE1_LOWER_FIXED_BUILTIN_NAMES: [string] = [
    "print",
    "write_string",
    "clock_seconds",
    "format_fixed",
    "sqrt",
    "string",
    "new_string_builder",
    "StringBuilder",
    "argument_integer",
    "argument_string",
    "read_stdin_all",
    "abs",
    "parse_integer",
    "length",
    "exit_program",
    "_runtime_fail",
    "_runtime_parse_float",
    "_runtime_format_scientific",
    "_runtime_format_fixed",
    "_runtime_math_floor",
    "_runtime_math_ceil",
    "_runtime_math_round",
    "_runtime_math_trunc",
    "_runtime_math_pow",
    "_runtime_math_exp",
    "_runtime_math_log",
    "_runtime_math_log10",
    "_runtime_math_sin",
    "_runtime_math_cos",
    "_runtime_math_tan",
    "_runtime_math_asin",
    "_runtime_math_acos",
    "_runtime_math_atan",
    "_runtime_math_atan2",
    "_runtime_math_hypot",
    "_runtime_math_is_nan",
    "_runtime_math_is_finite",
    "_runtime_math_is_infinite",
    "_runtime_math_wrapping_add",
    "_runtime_math_wrapping_sub",
    "_runtime_math_wrapping_mul",
    "_runtime_math_wrapping_negate",
    "_runtime_bytes_new",
    "_runtime_bytes_from_string",
    "_runtime_bytes_to_string",
    "_runtime_bytes_length",
    "_runtime_bytes_copy",
    "_runtime_bytes_clear",
    "_runtime_bytes_get",
    "_runtime_bytes_set",
    "_runtime_bytes_append_byte",
    "_runtime_bytes_append_bytes",
    "_runtime_bytes_append_string",
    "_runtime_bytes_slice",
]

constant STAGE1_LOWER_MUTATING_METHODS: [string] = [
    "push",
    "pop",
    "clear",
    "append",
    "append_string",
    "append_integer",
    "append_char",
    "append_byte",
    "send",
    "receive",
    "set",
]

constant STAGE1_LOWER_RUNTIME_BUILTIN_ARITIES: [(string, integer)] = [
    ("_runtime_unicode_category", 1),
    ("_runtime_unicode_is_whitespace", 1),
    ("_runtime_unicode_to_upper", 1),
    ("_runtime_unicode_to_lower", 1),
    ("_runtime_unicode_upper_text", 1),
    ("_runtime_unicode_lower_text", 1),
    ("_runtime_unicode_case_fold_text", 1),
    ("_runtime_binary_f32_bits_from_double", 1),
    ("_runtime_binary_f32_from_bits", 1),
    ("_runtime_binary_f64_bits_from_double", 1),
    ("_runtime_binary_f64_from_bits", 1),
    ("_runtime_io_stdin", 0),
    ("_runtime_io_stdout", 0),
    ("_runtime_io_stderr", 0),
    ("_runtime_io_read", 2),
    ("_runtime_io_write", 2),
    ("_runtime_io_flush", 1),
    ("_runtime_io_close", 1),
    ("_runtime_io_is_closed", 1),
    ("_runtime_io_read_line", 1),
    ("_runtime_io_seek", 3),
    ("_runtime_io_tell", 1),
    ("_runtime_io_eof", 1),
    ("_runtime_io_error", 1),
    ("_runtime_io_clear_error", 1),
    ("_runtime_io_ungetc", 2),
    ("_runtime_fs_open", 2),
    ("_runtime_fs_read_all", 1),
    ("_runtime_fs_write_all", 3),
    ("_runtime_fs_exists", 1),
    ("_runtime_fs_metadata", 1),
    ("_runtime_fs_list_directory", 1),
    ("_runtime_fs_create_directory", 1),
    ("_runtime_fs_create_directories", 1),
    ("_runtime_fs_remove_file", 1),
    ("_runtime_fs_remove_directory", 1),
    ("_runtime_fs_rename", 2),
    ("_runtime_fs_temp_directory", 0),
    ("_runtime_os_program_name", 0),
    ("_runtime_os_arguments", 0),
    ("_runtime_os_environment", 1),
    ("_runtime_os_set_environment", 2),
    ("_runtime_os_remove_environment", 1),
    ("_runtime_os_current_directory", 0),
    ("_runtime_os_change_directory", 1),
    ("_runtime_os_home_directory", 0),
    ("_runtime_os_executable_path", 0),
    ("_runtime_os_process_id", 0),
    ("_runtime_os_platform_info", 0),
    ("_runtime_os_exit", 1),
    ("_runtime_time_monotonic_ns", 0),
    ("_runtime_time_wall_ns", 0),
    ("_runtime_time_sleep_ns", 1),
    ("_runtime_time_utc_parts", 1),
    ("_runtime_time_local_parts", 1),
    ("_runtime_process_run", 4),
    ("_runtime_process_shell", 1),
    ("_runtime_thread_current_id", 0),
    ("_runtime_thread_yield", 0),
    ("_runtime_thread_available_parallelism", 0),
    ("_runtime_sync_new_mutex", 0),
    ("_runtime_sync_new_rwlock", 0),
    ("_runtime_sync_new_atomic_integer", 1),
    ("_runtime_sync_new_atomic_boolean", 1),
    ("_runtime_sync_new_wait_group", 0),
    ("_runtime_sync_new_once", 0),
    ("_runtime_sync_destroy", 1),
    ("_runtime_sync_mutex_lock", 1),
    ("_runtime_sync_mutex_try_lock", 1),
    ("_runtime_sync_mutex_unlock", 1),
    ("_runtime_sync_rwlock_read_lock", 1),
    ("_runtime_sync_rwlock_write_lock", 1),
    ("_runtime_sync_rwlock_try_read_lock", 1),
    ("_runtime_sync_rwlock_try_write_lock", 1),
    ("_runtime_sync_rwlock_read_unlock", 1),
    ("_runtime_sync_rwlock_write_unlock", 1),
    ("_runtime_sync_atomic_int_load", 2),
    ("_runtime_sync_atomic_int_store", 3),
    ("_runtime_sync_atomic_int_add", 3),
    ("_runtime_sync_atomic_int_swap", 3),
    ("_runtime_sync_atomic_int_compare_exchange", 4),
    ("_runtime_sync_atomic_bool_load", 2),
    ("_runtime_sync_atomic_bool_store", 3),
    ("_runtime_sync_atomic_bool_swap", 3),
    ("_runtime_sync_atomic_bool_compare_exchange", 4),
    ("_runtime_sync_wg_add", 2),
    ("_runtime_sync_wg_done", 1),
    ("_runtime_sync_wg_wait", 1),
    ("_runtime_sync_once_begin", 1),
    ("_runtime_sync_once_finish", 1),
    ("_runtime_signal_watch", 1),
    ("_runtime_signal_raise", 1),
    ("_runtime_signal_pending", 1),
    ("_runtime_signal_take", 1),
    ("_runtime_signal_ignore", 1),
    ("_runtime_signal_default", 1),
    ("_runtime_crypto_random_bytes", 1),
    ("_runtime_x509_system_roots", 0),
    ("_runtime_net_parse_ip", 1),
    ("_runtime_net_resolve", 2),
    ("_runtime_net_tcp_connect", 3),
    ("_runtime_net_tcp_listen", 4),
    ("_runtime_net_tcp_accept", 1),
    ("_runtime_net_tcp_read", 2),
    ("_runtime_net_tcp_write", 2),
    ("_runtime_net_close", 1),
    ("_runtime_net_shutdown_write", 1),
    ("_runtime_net_shutdown", 2),
    ("_runtime_net_set_timeout", 2),
    ("_runtime_net_udp_bind", 3),
    ("_runtime_net_udp_send_to", 5),
    ("_runtime_net_udp_receive_from", 2),
    ("_runtime_channel_can_receive", 1),
    ("_runtime_channel_can_send", 1),
    ("_runtime_channel_add_receive_offer", 1),
    ("_runtime_channel_remove_receive_offer", 1),
    ("_runtime_wait_channel_change", 0),
    ("_runtime_task_group_new", 0),
    ("_runtime_task_spawn", 2),
    ("_runtime_task_join_all", 1),
    ("_runtime_math_nan", 0),
    ("_runtime_math_acosh", 1),
    ("_runtime_math_asinh", 1),
    ("_runtime_math_atanh", 1),
    ("_runtime_math_cbrt", 1),
    ("_runtime_math_cosh", 1),
    ("_runtime_math_erf", 1),
    ("_runtime_math_erfc", 1),
    ("_runtime_math_exp2", 1),
    ("_runtime_math_expm1", 1),
    ("_runtime_math_lgamma", 1),
    ("_runtime_math_log1p", 1),
    ("_runtime_math_log2", 1),
    ("_runtime_math_logb", 1),
    ("_runtime_math_nearbyint", 1),
    ("_runtime_math_rint", 1),
    ("_runtime_math_sinh", 1),
    ("_runtime_math_tanh", 1),
    ("_runtime_math_tgamma", 1),
    ("_runtime_math_sinpi", 1),
    ("_runtime_math_cospi", 1),
    ("_runtime_math_tanpi", 1),
    ("_runtime_math_asinpi", 1),
    ("_runtime_math_acospi", 1),
    ("_runtime_math_atanpi", 1),
    ("_runtime_math_exp10", 1),
    ("_runtime_math_exp10m1", 1),
    ("_runtime_math_exp2m1", 1),
    ("_runtime_math_log10p1", 1),
    ("_runtime_math_log2p1", 1),
    ("_runtime_math_logp1", 1),
    ("_runtime_math_roundeven", 1),
    ("_runtime_math_rsqrt", 1),
    ("_runtime_math_canonicalize", 1),
    ("_runtime_math_nextup", 1),
    ("_runtime_math_nextdown", 1),
    ("_runtime_math_is_normal", 1),
    ("_runtime_fenv_test", 1),
    ("_runtime_fenv_clear", 1),
    ("_runtime_fenv_raise", 1),
    ("_runtime_fenv_getround", 0),
    ("_runtime_fenv_setround", 1),
    ("_runtime_fenv_hold", 0),
    ("_runtime_fenv_update", 1),
    ("_runtime_fenv_getenv", 0),
    ("_runtime_fenv_setenv", 1),
    ("_runtime_fenv_updateenv", 1),
    ("_runtime_fenv_fesetexcept", 1),
    ("_runtime_fenv_getexceptflag", 2),
    ("_runtime_fenv_setexceptflag", 2),
    ("_runtime_fenv_testexceptflag", 2),
    ("_runtime_fenv_getmode", 0),
    ("_runtime_fenv_setmode", 1),
    ("_runtime_fenv_dec_getround", 0),
    ("_runtime_fenv_dec_setround", 1),
    ("_runtime_bits_leading_zeros", 1),
    ("_runtime_bits_add_width", 3),
    ("_runtime_bits_sub_width", 3),
    ("_runtime_bits_mul_width", 3),
    ("_runtime_bits_div_width", 3),
    ("_runtime_bits_trailing_zeros", 1),
    ("_runtime_bits_count_ones", 1),
    ("_runtime_bits_bit_width", 1),
    ("_runtime_bits_has_single_bit", 1),
    ("_runtime_bits_bit_floor", 1),
    ("_runtime_bits_bit_ceil", 1),
    ("_runtime_bits_rotate_left", 2),
    ("_runtime_bits_rotate_right", 2),
    ("_runtime_bits_reverse_bits", 1),
    ("_runtime_bits_reverse_bytes", 1),
    ("_runtime_bits_first_leading_zero", 1),
    ("_runtime_bits_first_leading_one", 1),
    ("_runtime_bits_first_trailing_zero", 1),
    ("_runtime_bits_first_trailing_one", 1),
    ("_runtime_bits_leading_ones", 1),
    ("_runtime_bits_trailing_ones", 1),
    ("_runtime_bits_leading_zeros_width", 2),
    ("_runtime_bits_trailing_zeros_width", 2),
    ("_runtime_bits_count_ones_width", 2),
    ("_runtime_bits_bit_width_width", 2),
    ("_runtime_math_is_signaling", 1),
    ("_runtime_math_maximum", 2),
    ("_runtime_math_minimum", 2),
    ("_runtime_math_maximum_mag", 2),
    ("_runtime_math_minimum_mag", 2),
    ("_runtime_math_totalorder", 2),
    ("_runtime_math_totalordermag", 2),
    ("_runtime_math_round_mode", 2),
    ("_runtime_math_quantize", 2),
    ("_runtime_math_quantum", 1),
    ("_runtime_math_samequantum", 2),
    ("_runtime_math_llquantexp", 1),
    ("_runtime_math_add", 2),
    ("_runtime_math_sub", 2),
    ("_runtime_math_mul", 2),
    ("_runtime_math_div", 2),
    ("_runtime_math_ilogb", 1),
    ("_runtime_math_llogb", 1),
    ("_runtime_math_lrint", 1),
    ("_runtime_math_llrint", 1),
    ("_runtime_math_lround", 1),
    ("_runtime_math_llround", 1),
    ("_runtime_math_fpclassify", 1),
    ("_runtime_math_signbit", 1),
    ("_runtime_math_inf", 1),
    ("_runtime_math_frexp_frac", 1),
    ("_runtime_math_frexp_exp", 1),
    ("_runtime_math_modf_frac", 1),
    ("_runtime_math_modf_int", 1),
    ("_runtime_math_copysign", 2),
    ("_runtime_math_fmod", 2),
    ("_runtime_math_remainder", 2),
    ("_runtime_math_nextafter", 2),
    ("_runtime_math_nexttoward", 2),
    ("_runtime_math_fdim", 2),
    ("_runtime_math_powr", 2),
    ("_runtime_math_atan2pi", 2),
    ("_runtime_math_ldexp", 2),
    ("_runtime_math_rootn", 2),
    ("_runtime_math_pown", 2),
    ("_runtime_math_compoundn", 2),
    ("_runtime_math_remquo_rem", 2),
    ("_runtime_math_remquo_quo", 2),
    ("_runtime_math_fma", 3),
    ("_runtime_process_spawn", 3),
    ("_runtime_process_spawn_ex", 4),
    ("_runtime_process_id", 1),
    ("_runtime_process_read_stdout", 2),
    ("_runtime_process_read_stderr", 2),
    ("_runtime_process_write_stdin", 2),
    ("_runtime_process_close_stdin", 1),
    ("_runtime_process_wait", 1),
    ("_runtime_process_try_wait", 1),
    ("_runtime_process_kill", 1),
    ("_runtime_process_kill_tree", 1),
    ("_runtime_process_group_leader", 1),
    ("_runtime_process_signal_group", 2),
    ("_runtime_process_setpgid", 2),
    ("_runtime_process_destroy", 1),
    ("_runtime_thread_spawn", 1),
    ("_runtime_thread_spawn_with_stack", 2),
    ("_runtime_thread_join", 1),
    ("_runtime_thread_is_finished", 1),
    ("_runtime_thread_detach", 1),
    ("_runtime_sync_new_condvar", 0),
    ("_runtime_sync_condvar_wait", 2),
    ("_runtime_sync_condvar_wait_timeout", 3),
    ("_runtime_sync_condvar_notify_one", 1),
    ("_runtime_sync_condvar_notify_all", 1),
    ("_runtime_sync_fence", 1),
    ("_runtime_sync_atomic_int_sub", 3),
    ("_runtime_sync_atomic_int_and", 3),
    ("_runtime_sync_atomic_int_or", 3),
    ("_runtime_sync_atomic_int_xor", 3),
    ("_runtime_fs_symlink", 2),
    ("_runtime_fs_readlink", 1),
    ("_runtime_fs_hard_link", 2),
    ("_runtime_fs_lstat", 1),
    ("_runtime_fs_chmod", 2),
    ("_runtime_fs_utime", 3),
    ("_runtime_fs_truncate", 2),
    ("_runtime_fs_canonicalize", 1),
    ("_runtime_fs_absolute", 1),
    ("_runtime_os_hostname", 0),
    ("_runtime_os_parent_process_id", 0),
    ("_runtime_os_page_size", 0),
    ("_runtime_os_user_cache_directory", 0),
    ("_runtime_os_user_config_directory", 0),
    ("_runtime_os_environ", 0),
    ("_runtime_os_user_id", 0),
    ("_runtime_os_effective_user_id", 0),
    ("_runtime_os_group_id", 0),
    ("_runtime_os_effective_group_id", 0),
    ("_runtime_os_groups", 0),
    ("_runtime_gc_stats", 0),
    ("_runtime_gc_pause_durations", 0),
    ("_runtime_gc_pause_ends", 0),
    ("_runtime_gc_collect", 0),
    ("_runtime_gc_set_percent", 1),
    ("_runtime_gc_set_memory_limit", 1),
    ("_runtime_os_dlopen", 1),
    ("_runtime_os_dlsym", 2),
    ("_runtime_os_dlclose", 1),
    ("_runtime_raw_syscall", 7),
    ("_runtime_posix_errno", 0),
    ("_runtime_c_version_check", 2),
    ("_runtime_posix_mmap", 3),
    ("_runtime_posix_munmap", 1),
    ("_runtime_posix_mem_read", 3),
    ("_runtime_posix_mem_write", 3),
    ("_runtime_posix_msync", 4),
    ("_runtime_posix_madvise", 4),
    ("_runtime_posix_mprotect", 4),
    ("_runtime_posix_mremap", 2),
    ("_runtime_posix_mincore", 3),
    ("_runtime_posix_openat", 4),
    ("_runtime_posix_close", 1),
    ("_runtime_posix_read", 2),
    ("_runtime_posix_write", 2),
    ("_runtime_posix_pread", 3),
    ("_runtime_posix_pwrite", 3),
    ("_runtime_posix_fsync", 1),
    ("_runtime_posix_fdatasync", 1),
    ("_runtime_posix_sync", 0),
    ("_runtime_posix_syncfs", 1),
    ("_runtime_posix_kill", 2),
    ("_runtime_posix_memfd_create", 2),
    ("_runtime_posix_getrlimit", 1),
    ("_runtime_posix_setrlimit", 2),
    ("_runtime_posix_getrusage", 1),
    ("_runtime_posix_uname", 0),
    ("_runtime_posix_tcgetattr", 1),
    ("_runtime_posix_tcsetattr", 3),
    ("_runtime_posix_tcgetpgrp", 1),
    ("_runtime_posix_tcsetpgrp", 2),
    ("_runtime_posix_getpeername", 1),
    ("_runtime_posix_getsockopt", 4),
    ("_runtime_posix_setsockopt", 4),
    ("_runtime_posix_poll", 3),
    ("_runtime_posix_sigprocmask", 3),
    ("_runtime_posix_sigaction", 3),
    ("_runtime_posix_signalfd", 4),
    ("_runtime_posix_sigaltstack", 2),
    ("_runtime_posix_dl_iterate_phdr", 0),
    ("_runtime_posix_prctl", 5),
    ("_runtime_posix_ptrace", 4),
    ("_runtime_posix_perf_event_open", 5),
    ("_runtime_posix_sched_getaffinity", 2),
    ("_runtime_linux_iouring_setup", 1),
    ("_runtime_linux_iouring_enter", 4),
    ("_runtime_linux_iouring_register", 3),
    ("_runtime_linux_iouring_close", 1),
    ("_runtime_win_get_last_error", 0),
    ("_runtime_win_set_last_error", 1),
    ("_runtime_win_process_heap", 0),
    ("_runtime_win_close_handle", 1),
    ("_runtime_win_is_processor_feature_present", 1),
    ("_runtime_win_get_console_mode", 1),
    ("_runtime_win_set_console_mode", 2),
    ("_runtime_win_console_cp", 1),
    ("_runtime_win_set_console_cp", 2),
    ("_runtime_win_set_cursor_position", 3),
    ("_runtime_win_set_text_attribute", 2),
    ("_runtime_win_fill_console", 6),
    ("_runtime_win_write_console", 2),
    ("_runtime_win_read_console", 2),
    ("_runtime_win_volume_label", 1),
    ("_runtime_win_rename", 3),
    ("_runtime_win_file_info", 3),
    ("_runtime_win_pipe_wait", 2),
    ("_runtime_win_get_regs", 0),
    ("_runtime_win_peb", 0),
    ("_runtime_win_teb", 0),
    ("_runtime_win_system_directory", 0),
    ("_runtime_win_reg_query", 2),
    ("_runtime_cpu_feature_detected", 1),
    ("_runtime_ffi_load", 1),
    ("_runtime_ffi_lookup", 2),
    ("_runtime_ffi_lookup_ordinal", 2),
    ("_runtime_ffi_close", 1),
    ("_runtime_ffi_call0", 1),
    ("_runtime_ffi_call1", 2),
    ("_runtime_ffi_call2", 3),
    ("_runtime_ffi_call3", 4),
    ("_runtime_ffi_call4", 5),
    ("_runtime_ffi_call5", 6),
    ("_runtime_ffi_call6", 7),
    ("_runtime_ffi_call7", 8),
    ("_runtime_ffi_call8", 9),
    ("_runtime_backtrace_addresses", 2),
    ("_runtime_backtrace_symbolize", 1),
    ("_runtime_backtrace_capture", 1),
    ("_runtime_socket_open", 3),
    ("_runtime_socket_close", 1),
    ("_runtime_socket_bind", 3),
    ("_runtime_socket_connect", 3),
    ("_runtime_socket_listen", 2),
    ("_runtime_socket_accept", 1),
    ("_runtime_socket_send", 2),
    ("_runtime_socket_recv", 2),
    ("_runtime_socket_sendto", 4),
    ("_runtime_socket_recvfrom", 2),
    ("_runtime_socket_get_option", 4),
    ("_runtime_socket_set_option", 4),
    ("_runtime_socket_set_option_int", 4),
    ("_runtime_socket_get_option_int", 3),
    ("_runtime_socket_pair", 1),
    ("_runtime_net_unix_socket", 1),
    ("_runtime_net_unix_bind", 2),
    ("_runtime_net_unix_connect", 2),
    ("_runtime_net_unix_listen", 2),
    ("_runtime_net_unix_accept", 1),
    ("_runtime_net_unix_socketpair", 1),
    ("_runtime_net_unix_sendto", 3),
    ("_runtime_net_unix_recvfrom", 2),
    ("_runtime_net_dns_lookup", 2),
    ("_runtime_net_interfaces", 0),
    ("_runtime_profile_cpu_ns", 0),
    ("_runtime_profile_thread_ns", 0),
    ("_runtime_profile_reset", 0),
    ("_runtime_profile_record", 1),
    ("_runtime_profile_take", 0),
    ("_runtime_profile_take_raw", 0),
    ("_runtime_ffi_alloc", 1),
    ("_runtime_ffi_free", 1),
    ("_runtime_ffi_read", 2),
    ("_runtime_ffi_write", 2),
    ("_runtime_ffi_alloc_utf8", 1),
    ("_runtime_ffi_alloc_wide", 1),
    ("_runtime_ffi_read_utf8", 2),
    ("_runtime_ffi_read_wide", 2),
    ("_runtime_mem_alloc", 1),
    ("_runtime_mem_free", 1),
    ("_runtime_mem_read", 2),
    ("_runtime_mem_write", 2),
    ("_runtime_mem_read_cstr", 1),
    ("_runtime_mem_read_wstr", 1),
    ("_runtime_mem_write_cstr", 2),
    ("_runtime_mem_write_wstr", 2),
    ("_runtime_mem_alloc_wstr", 1),
    ("_runtime_mem_alloc_cstr", 1),
    ("_runtime_ffi_callback", 2),
    ("_runtime_ffi_callback_release", 1),
    ("_runtime_socket_getsockname", 1),
    ("_runtime_socket_getpeername", 1),
    ("_runtime_socket_address", 2),
    ("_runtime_socket_dup", 1),
    ("_runtime_io_from_fd", 1),
    ("_runtime_io_fd", 1),
    ("_runtime_filelock_open", 3),
    ("_runtime_filelock_unlock", 1),
    ("_runtime_filelock_is_open", 1),
    ("_runtime_pty_open", 0),
    ("_runtime_pty_spawn", 4),
    ("_runtime_pty_resize", 3),
    ("_runtime_pty_isatty", 1),
    ("_runtime_x86_cpuid", 2),
    ("_runtime_x86_rdtsc", 0),
    ("_runtime_x86_rdtscp", 0),
    ("_runtime_x86_rdrand", 1),
    ("_runtime_x86_rdseed", 1),
    ("_runtime_x86_get_mxcsr", 0),
    ("_runtime_x86_set_mxcsr", 1),
    ("_runtime_x86_xgetbv", 1),
    ("_runtime_x86_xsetbv", 2),
    ("_runtime_x86_clflush", 2),
    ("_runtime_x86_clflushopt", 2),
    ("_runtime_x86_clwb", 2),
    ("_runtime_x86_fxsave", 2),
    ("_runtime_x86_fxrstor", 2),
    ("_runtime_x86_xsave", 3),
    ("_runtime_x86_xsaveopt", 3),
    ("_runtime_x86_xsavec", 3),
    ("_runtime_x86_xsaves", 3),
    ("_runtime_x86_xrstor", 3),
    ("_runtime_x86_xrstors", 3),
    ("_runtime_x86_xbegin", 0),
    ("_runtime_x86_xend", 0),
    ("_runtime_x86_xtest", 0),
    ("_runtime_x86_xabort", 1),
    ("_runtime_x86_cmpxchg16b", 6),
    ("_runtime_x86_tile_loadconfig", 2),
    ("_runtime_x86_tile_storeconfig", 2),
    ("_runtime_x86_tile_release", 0),
    ("_runtime_x86_tile_zero", 1),
    ("_runtime_x86_tile_loadd", 4),
    ("_runtime_x86_tile_stored", 4),
    ("_runtime_x86_tile_dpbf16ps", 3),
    ("_runtime_x86_tile_dpfp16ps", 3),
    ("_runtime_x86_tile_dpbssd", 3),
    ("_runtime_x86_tile_dpbsud", 3),
    ("_runtime_x86_tile_dpbusd", 3),
    ("_runtime_x86_tile_dpbuud", 3),
    ("_runtime_builder_capacity", 1),
    ("_runtime_builder_reserve", 2),
]

// ---------------------------------------------------------------- error helpers

function stage1_lower_fail(pos: Stage1AstPos, message: string) {
    throw Stage1LowerError(message: message, line: pos.line, column: pos.column)
}

function stage1_lower_fail_at(line: integer, column: integer, message: string) {
    throw Stage1LowerError(message: message, line: line, column: column)
}

// ---------------------------------------------------------------- small helpers

function stage1_lower_list_contains_string(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lower_is_asm_trim_char(ch: character) -> boolean {
    let code = ch as integer
    return code == 32 or code == 9 or code == 10 or code == 12 or code == 13
}

// Mirrors OCaml String.trim (space, tab, LF, form feed, CR).
function stage1_lower_trim_asm_string(text: string) -> string {
    let length = text.length()
    let mutable start = 0
    while start < length and stage1_lower_is_asm_trim_char(text[start]) {
        start += 1
    }
    let mutable stop = length
    while stop > start and stage1_lower_is_asm_trim_char(text[stop - 1]) {
        stop -= 1
    }
    if start >= stop then {
        return ""
    }
    return text[from start until stop]
}

function stage1_lower_list_contains_int(items: [integer], value: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lower_cons_string(head: string, tail: [string]) -> [string] {
    let mutable out: [string] = [head]
    let mutable i = 0
    while i < tail.length() {
        out.push(tail[i])
        i += 1
    }
    return out
}

function stage1_lower_cons_int(head: integer, tail: [integer]) -> [integer] {
    let mutable out: [integer] = [head]
    let mutable i = 0
    while i < tail.length() {
        out.push(tail[i])
        i += 1
    }
    return out
}

function stage1_lower_tail_int(items: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 1
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_lower_cons_loop(head: Stage1LowerLoopCtx, tail: [Stage1LowerLoopCtx]) -> [Stage1LowerLoopCtx] {
    let mutable out: [Stage1LowerLoopCtx] = [head]
    let mutable i = 0
    while i < tail.length() {
        out.push(tail[i])
        i += 1
    }
    return out
}

function stage1_lower_tail_loop(items: [Stage1LowerLoopCtx]) -> [Stage1LowerLoopCtx] {
    let mutable out: [Stage1LowerLoopCtx] = []
    let mutable i = 1
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_lower_cons_cleanup(head: Stage1LowerTryCleanup, tail: [Stage1LowerTryCleanup]) -> [Stage1LowerTryCleanup] {
    let mutable out: [Stage1LowerTryCleanup] = [head]
    let mutable i = 0
    while i < tail.length() {
        out.push(tail[i])
        i += 1
    }
    return out
}

function stage1_lower_tail_cleanup(items: [Stage1LowerTryCleanup]) -> [Stage1LowerTryCleanup] {
    let mutable out: [Stage1LowerTryCleanup] = []
    let mutable i = 1
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_lower_join_strings(items: [string], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

function stage1_lower_string_compare(a: string, b: string) -> integer {
    let a_length = a.length()
    let b_length = b.length()
    let mutable limit = a_length
    if b_length < limit then {
        limit = b_length
    }
    let mutable i = 0
    while i < limit {
        let a_code = a[i] as integer
        let b_code = b[i] as integer
        if a_code < b_code then {
            return -1
        }
        if a_code > b_code then {
            return 1
        }
        i += 1
    }
    if a_length < b_length then {
        return -1
    }
    if a_length > b_length then {
        return 1
    }
    return 0
}

function stage1_lower_sort_strings(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    let mutable j = 1
    while j < out.length() {
        let key = out[j]
        let mutable k = j - 1
        while k >= 0 and stage1_lower_string_compare(out[k], key) > 0 {
            out[k + 1] = out[k]
            k -= 1
        }
        out[k + 1] = key
        j += 1
    }
    return out
}

function stage1_lower_string_lists_equal(xs: [string], ys: [string]) -> boolean {
    if xs.length() != ys.length() then {
        return false
    }
    let mutable i = 0
    while i < xs.length() {
        if xs[i] != ys[i] then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_lower_ascii_uppercase(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if code >= 97 and code <= 122 then {
            out.append_char((code - 32) as character)
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function stage1_lower_string_contains_char(text: string, ch: character) -> boolean {
    let mutable i = 0
    while i < text.length() {
        if text[i] == ch then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lower_first_dot(text: string) -> integer {
    let mutable i = 0
    while i < text.length() {
        if text[i] == '.' then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_lower_option_string_equal(a: Option<string>, b: Option<string>) -> boolean {
    when a is {
        Option.some(value: x) => {
            when b is {
                Option.some(value: y) => { return x == y }
                Option.none => { return false }
            }
        }
        Option.none => {
            when b is {
                Option.some(value: _y) => { return false }
                Option.none => { return true }
            }
        }
    }
    return false
}

function stage1_lower_option_typ_equal(a: Option<Stage1AstTyp>, b: Option<Stage1AstTyp>) -> boolean {
    when a is {
        Option.some(value: x) => {
            when b is {
                Option.some(value: y) => { return stage1_lower_typ_equal(x, y) }
                Option.none => { return false }
            }
        }
        Option.none => {
            when b is {
                Option.some(value: _y) => { return false }
                Option.none => { return true }
            }
        }
    }
    return false
}

// ---------------------------------------------------------------- type helpers

function stage1_lower_typ_basic(name: string) -> Stage1AstTyp {
    return Stage1AstTyp.basic(name: name)
}

function stage1_lower_typ_named(name: string) -> Stage1AstTyp {
    let mutable items: [Stage1AstTyp] = []
    return Stage1AstTyp.named(name: name, args: items)
}

function stage1_lower_typ_list(elem: Stage1AstTyp) -> Stage1AstTyp {
    return Stage1AstTyp.list_of(elem: elem)
}

function stage1_lower_typ_channel(elem: Stage1AstTyp, direction: Option<string>) -> Stage1AstTyp {
    return Stage1AstTyp.channel_of(elem: elem, direction: direction)
}

function stage1_lower_typ_func(args: [Stage1AstTyp], ret: Stage1AstTyp) -> Stage1AstTyp {
    return Stage1AstTyp.func_of(args: args, ret: ret)
}

function stage1_lower_typ_equal(a: Stage1AstTyp, b: Stage1AstTyp) -> boolean {
    when a is {
        Stage1AstTyp.basic(name: an) => {
            when b is {
                Stage1AstTyp.basic(name: bn) => { return an == bn }
                _ => { return false }
            }
        }
        Stage1AstTyp.named(name: an, args: aa) => {
            when b is {
                Stage1AstTyp.named(name: bn, args: ba) => {
                    if an != bn then {
                        return false
                    }
                    return stage1_lower_typ_list_equal(aa, ba)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.list_of(elem: ae) => {
            when b is {
                Stage1AstTyp.list_of(elem: be) => { return stage1_lower_typ_equal(ae, be) }
                _ => { return false }
            }
        }
        Stage1AstTyp.array_of(elem: ae, length: al) => {
            when b is {
                Stage1AstTyp.array_of(elem: be, length: bl) => {
                    if al != bl then {
                        return false
                    }
                    return stage1_lower_typ_equal(ae, be)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.map_of(key: ak, value: av) => {
            when b is {
                Stage1AstTyp.map_of(key: bk, value: bv) => {
                    if not stage1_lower_typ_equal(ak, bk) then {
                        return false
                    }
                    return stage1_lower_typ_equal(av, bv)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.tuple_of(items: ai) => {
            when b is {
                Stage1AstTyp.tuple_of(items: bi) => { return stage1_lower_typ_list_equal(ai, bi) }
                _ => { return false }
            }
        }
        Stage1AstTyp.union_of(items: ai) => {
            when b is {
                Stage1AstTyp.union_of(items: bi) => { return stage1_lower_typ_list_equal(ai, bi) }
                _ => { return false }
            }
        }
        Stage1AstTyp.func_of(args: aa, ret: ar) => {
            when b is {
                Stage1AstTyp.func_of(args: ba, ret: br) => {
                    if not stage1_lower_typ_list_equal(aa, ba) then {
                        return false
                    }
                    return stage1_lower_typ_equal(ar, br)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.channel_of(elem: ae, direction: ad) => {
            when b is {
                Stage1AstTyp.channel_of(elem: be, direction: bd) => {
                    if not stage1_lower_option_string_equal(ad, bd) then {
                        return false
                    }
                    return stage1_lower_typ_equal(ae, be)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.infer => {
            when b is {
                Stage1AstTyp.infer => { return true }
                _ => { return false }
            }
        }
    }
    return false
}

function stage1_lower_typ_list_equal(xs: [Stage1AstTyp], ys: [Stage1AstTyp]) -> boolean {
    if xs.length() != ys.length() then {
        return false
    }
    let mutable i = 0
    while i < xs.length() {
        if not stage1_lower_typ_equal(xs[i], ys[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_lower_typ_is_infer(ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.infer => { return true }
        _ => { return false }
    }
    return false
}

function stage1_lower_typ_is_basic(ty: Stage1AstTyp, name: string) -> boolean {
    when ty is {
        Stage1AstTyp.basic(name: n) => { return n == name }
        _ => { return false }
    }
    return false
}

function stage1_lower_typ_is_list_or_array(ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.list_of(elem: _e) => { return true }
        Stage1AstTyp.array_of(elem: _e, length: _n) => { return true }
        _ => { return false }
    }
    return false
}

function stage1_lower_typ_is_builder(ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.named(name: n, args: args) => {
            if n != "$builder" then {
                return false
            }
            return args.length() == 0
        }
        _ => { return false }
    }
    return false
}

function stage1_lower_scalar_kind_of_typ(ty: Stage1AstTyp) -> Stage1XirScalarKind {
    when ty is {
        Stage1AstTyp.basic(name: n) => {
            if n == "integer" then {
                return Stage1XirScalarKind.sk_int
            }
            if n == "float" then {
                return Stage1XirScalarKind.sk_float
            }
            if n == "boolean" then {
                return Stage1XirScalarKind.sk_bool
            }
            if n == "character" then {
                return Stage1XirScalarKind.sk_char
            }
            return Stage1XirScalarKind.sk_unknown
        }
        _ => { return Stage1XirScalarKind.sk_unknown }
    }
    return Stage1XirScalarKind.sk_unknown
}

// ---------------------------------------------------------------- builtin name tables

function stage1_lower_runtime_builtin_arity(name: string) -> Option<integer> {
    let mutable i = 0
    while i < STAGE1_LOWER_RUNTIME_BUILTIN_ARITIES.length() {
        let (bname, arity) = STAGE1_LOWER_RUNTIME_BUILTIN_ARITIES[i]
        if bname == name then {
            return Option.some(value: arity)
        }
        i += 1
    }
    return Option.none
}

function stage1_lower_is_builtin_name(name: string) -> boolean {
    if stage1_lower_list_contains_string(STAGE1_LOWER_FIXED_BUILTIN_NAMES, name) then {
        return true
    }
    when stage1_lower_runtime_builtin_arity(name) is {
        Option.some(value: _arity) => { return true }
        Option.none => { return false }
    }
    return false
}

function stage1_lower_is_mutating_method(name: string) -> boolean {
    return stage1_lower_list_contains_string(STAGE1_LOWER_MUTATING_METHODS, name)
}

// ---------------------------------------------------------------- module visibility

function stage1_lower_option_string_is(a: Option<string>, value: string) -> boolean {
    when a is {
        Option.some(value: x) => { return x == value }
        Option.none => { return false }
    }
    return false
}

function stage1_lower_module_has_symbol(info: Stage1LowerInfo, mname: string, sym: string) -> boolean {
    when maps.get(info.module_symbols, mname) is {
        Option.some(value: syms) => { return stage1_lower_list_contains_string(syms, sym) }
        Option.none => { return true }
    }
    return true
}

function stage1_lower_module_symbol_exported(info: Stage1LowerInfo, mname: string, sym: string) -> boolean {
    when maps.get(info.module_exports, mname) is {
        Option.some(value: exports) => { return stage1_lower_list_contains_string(exports, sym) }
        Option.none => { return true }
    }
    return true
}

function stage1_lower_check_module_visible(info: Stage1LowerInfo, mname: string, sym: string, pos: Stage1AstPos) {
    if not stage1_lower_module_symbol_exported(info, mname, sym) then {
        stage1_lower_fail(pos, "module `" + mname + "` symbol `" + sym + "` is private (not exported)")
    }
}

function stage1_lower_check_module_symbol_visible(info: Stage1LowerInfo, mname: string, sym: string, pos: Stage1AstPos) {
    if stage1_lower_module_has_symbol(info, mname, sym) then {
        stage1_lower_check_module_visible(info, mname, sym, pos)
    }
}

function stage1_lower_find_module_constant(info: Stage1LowerInfo, mname: string, name: string) -> Option<string> {
    let prefixed = stage1_lower_ascii_uppercase(mname) + "_" + name
    if maps.contains_key(info.constants, prefixed) then {
        return Option.some(value: prefixed)
    }
    if maps.contains_key(info.constants, name) then {
        return Option.some(value: name)
    }
    let upper = stage1_lower_ascii_uppercase(name)
    if maps.contains_key(info.constants, upper) then {
        return Option.some(value: upper)
    }
    return Option.none
}

function stage1_lower_find_module_function(info: Stage1LowerInfo, mname: string, name: string) -> Option<string> {
    let prefixed = mname + "_" + name
    if maps.contains_key(info.funcs, prefixed) then {
        return Option.some(value: prefixed)
    }
    when maps.get(info.module_symbols, mname) is {
        Option.some(value: syms) => {
            if stage1_lower_list_contains_string(syms, name) and maps.contains_key(info.funcs, name) then {
                return Option.some(value: name)
            }
        }
        Option.none => { }
    }
    return Option.none
}

function stage1_lower_type_symbol_exists(info: Stage1LowerInfo, sym: string) -> boolean {
    if maps.contains_key(info.records, sym) then {
        return true
    }
    if maps.contains_key(info.choices, sym) then {
        return true
    }
    if maps.contains_key(info.aliases, sym) then {
        return true
    }
    if maps.contains_key(info.newtypes, sym) then {
        return true
    }
    return false
}

function stage1_lower_resolve_module_type_symbol(info: Stage1LowerInfo, mname: string, name: string) -> string {
    let prefixed = mname + "_" + name
    when maps.get(info.module_symbols, mname) is {
        Option.some(value: syms) => {
            if stage1_lower_list_contains_string(syms, name) then {
                return name
            }
            if stage1_lower_list_contains_string(syms, prefixed) then {
                return prefixed
            }
            return name
        }
        Option.none => {
            if stage1_lower_type_symbol_exists(info, name) then {
                return name
            }
            return prefixed
        }
    }
    return name
}

function stage1_lower_check_private_type(info: Stage1LowerInfo, mname: string, name: string, pos: Stage1AstPos) {
    if stage1_lower_type_symbol_exists(info, name) then {
        stage1_lower_check_module_visible(info, mname, name, pos)
    }
    let prefixed = mname + "_" + name
    if stage1_lower_type_symbol_exists(info, prefixed) then {
        stage1_lower_check_module_visible(info, mname, prefixed, pos)
    }
}

function stage1_lower_check_module_type_symbol_visible(info: Stage1LowerInfo, mname: string, sym: string, pos: Stage1AstPos) {
    if stage1_lower_module_has_symbol(info, mname, sym) then {
        stage1_lower_check_module_visible(info, mname, sym, pos)
    } else {
        stage1_lower_check_private_type(info, mname, sym, pos)
    }
}

function stage1_lower_check_ctx_symbol_visible(ctx: Stage1LowerCtx, mname: string, sym: string, pos: Stage1AstPos) {
    if not stage1_lower_option_string_is(ctx.module_name, mname) then {
        stage1_lower_check_module_symbol_visible(ctx.info, mname, sym, pos)
    }
}

function stage1_lower_check_ctx_type_symbol_visible(ctx: Stage1LowerCtx, mname: string, sym: string, pos: Stage1AstPos) {
    if not stage1_lower_option_string_is(ctx.module_name, mname) then {
        stage1_lower_check_module_type_symbol_visible(ctx.info, mname, sym, pos)
    }
}

// ---------------------------------------------------------------- qualified type normalization

function stage1_lower_normalize_typ_list(
    info: Stage1LowerInfo,
    imports: {string: string},
    self_opt: Option<string>,
    pos: Stage1AstPos,
    items: [Stage1AstTyp]) -> [Stage1AstTyp] {
    let mutable out: [Stage1AstTyp] = []
    let mutable i = 0
    while i < items.length() {
        out.push(stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, items[i]))
        i += 1
    }
    return out
}

function stage1_lower_normalize_qualified_type(
    info: Stage1LowerInfo,
    imports: {string: string},
    self_opt: Option<string>,
    pos: Stage1AstPos,
    ty: Stage1AstTyp) -> Stage1AstTyp {
    when ty is {
        Stage1AstTyp.basic(name: _n) => { return ty }
        Stage1AstTyp.infer => { return ty }
        Stage1AstTyp.named(name: name, args: args) => {
            let new_args = stage1_lower_normalize_typ_list(info, imports, self_opt, pos, args)
            let dot = stage1_lower_first_dot(name)
            if dot < 0 then {
                return Stage1AstTyp.named(name: name, args: new_args)
            }
            let prefix = name[from 0 until dot]
            let rest = name[from dot + 1 until name.length()]
            let mutable resolved = ""
            let mutable found = false
            when maps.get(imports, prefix) is {
                Option.some(value: mname) => {
                    resolved = mname
                    found = true
                }
                Option.none => {
                    when self_opt is {
                        Option.some(value: self_m) => {
                            if self_m == prefix then {
                                resolved = self_m
                                found = true
                            }
                        }
                        Option.none => { }
                    }
                }
            }
            if not found then {
                stage1_lower_fail(pos, "unknown module `" + prefix + "` in type `" + name + "`")
            }
            let sym = stage1_lower_resolve_module_type_symbol(info, resolved, rest)
            if not stage1_lower_module_has_symbol(info, resolved, sym) then {
                stage1_lower_fail(pos, "module `" + resolved + "` has no type named `" + rest + "`")
            }
            if not stage1_lower_option_string_is(self_opt, resolved) then {
                stage1_lower_check_module_visible(info, resolved, sym, pos)
            }
            return Stage1AstTyp.named(name: sym, args: new_args)
        }
        Stage1AstTyp.list_of(elem: elem) => {
            return Stage1AstTyp.list_of(elem: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, elem))
        }
        Stage1AstTyp.array_of(elem: elem, length: length) => {
            return Stage1AstTyp.array_of(
                elem: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, elem),
                length: length)
        }
        Stage1AstTyp.map_of(key: key, value: value) => {
            return Stage1AstTyp.map_of(
                key: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, key),
                value: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, value))
        }
        Stage1AstTyp.tuple_of(items: items) => {
            return Stage1AstTyp.tuple_of(
                items: stage1_lower_normalize_typ_list(info, imports, self_opt, pos, items))
        }
        Stage1AstTyp.union_of(items: items) => {
            return Stage1AstTyp.union_of(
                items: stage1_lower_normalize_typ_list(info, imports, self_opt, pos, items))
        }
        Stage1AstTyp.func_of(args: args, ret: ret) => {
            return Stage1AstTyp.func_of(
                args: stage1_lower_normalize_typ_list(info, imports, self_opt, pos, args),
                ret: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, ret))
        }
        Stage1AstTyp.channel_of(elem: elem, direction: direction) => {
            return Stage1AstTyp.channel_of(
                elem: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, elem),
                direction: direction)
        }
    }
    return ty
}

// ---------------------------------------------------------------- info lookups

function stage1_lower_resolve_record_ty(info: Stage1LowerInfo, visited: [string], ty: Stage1AstTyp) -> Option<Stage1LowerRecordEntry> {
    when ty is {
        Stage1AstTyp.named(name: n, args: _args) => {
            if stage1_lower_list_contains_string(visited, n) then {
                return Option.none
            }
            when maps.get(info.records, n) is {
                Option.some(value: re) => { return Option.some(value: re) }
                Option.none => {
                    let next_visited = stage1_lower_cons_string(n, visited)
                    when maps.get(info.aliases, n) is {
                        Option.some(value: t2) => { return stage1_lower_resolve_record_ty(info, next_visited, t2) }
                        Option.none => {
                            when maps.get(info.newtypes, n) is {
                                Option.some(value: t2) => { return stage1_lower_resolve_record_ty(info, next_visited, t2) }
                                Option.none => { return Option.none }
                            }
                        }
                    }
                }
            }
        }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_record_field_info(info: Stage1LowerInfo, ty: Stage1AstTyp, name: string) -> Option<Stage1LowerFieldInfo> {
    when stage1_lower_resolve_record_ty(info, [], ty) is {
        Option.none => { return Option.none }
        Option.some(value: re) => {
            let fields = re.re_fields
            let mutable i = 0
            while i < fields.length() {
                if fields[i].fld_name == name then {
                    return Option.some(value: Stage1LowerFieldInfo(
                        fi_record_id: re.re_id,
                        fi_index: i,
                        fi_type: fields[i].fld_type))
                }
                i += 1
            }
            return Option.none
        }
    }
    return Option.none
}

function stage1_lower_record_by_id(info: Stage1LowerInfo, tid: integer) -> Option<Stage1LowerRecordEntry> {
    let all = maps.values(info.records)
    let mutable i = 0
    while i < all.length() {
        let re = all[i]
        if re.re_id == tid then {
            return Option.some(value: re)
        }
        i += 1
    }
    return Option.none
}

function stage1_lower_choice_name_by_id(info: Stage1LowerInfo, cid: integer) -> Option<string> {
    let all = maps.values(info.choices)
    let mutable i = 0
    while i < all.length() {
        let ce = all[i]
        if ce.ce_id == cid then {
            return Option.some(value: ce.ce_name)
        }
        i += 1
    }
    return Option.none
}

function stage1_lower_record_field_type_by_id(info: Stage1LowerInfo, tid: integer, idx: integer) -> Option<Stage1AstTyp> {
    when stage1_lower_record_by_id(info, tid) is {
        Option.none => { return Option.none }
        Option.some(value: re) => {
            if idx < 0 or idx >= re.re_fields.length() then {
                return Option.none
            }
            return Option.some(value: re.re_fields[idx].fld_type)
        }
    }
    return Option.none
}

// ---------------------------------------------------------------- slot types

function stage1_lower_slot_type(ctx: Stage1LowerCtx, s: integer) -> Option<Stage1AstTyp> {
    return maps.get(ctx.slot_types, s)
}

function stage1_lower_channel_type_go(info: Stage1LowerInfo, seen: [string], ty: Stage1AstTyp) -> Option<Stage1AstTyp> {
    when ty is {
        Stage1AstTyp.channel_of(elem: _e, direction: _d) => { return Option.some(value: ty) }
        Stage1AstTyp.named(name: n, args: _args) => {
            if stage1_lower_list_contains_string(seen, n) then {
                return Option.none
            }
            when maps.get(info.aliases, n) is {
                Option.some(value: t) => {
                    return stage1_lower_channel_type_go(info, stage1_lower_cons_string(n, seen), t)
                }
                Option.none => { return Option.none }
            }
        }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_channel_type_of_slot(ctx: Stage1LowerCtx, s: integer) -> Option<Stage1AstTyp> {
    when stage1_lower_slot_type(ctx, s) is {
        Option.some(value: t) => { return stage1_lower_channel_type_go(ctx.info, [], t) }
        Option.none => { return Option.none }
    }
    return Option.none
}

function stage1_lower_set_slot_type(mutable ctx: Stage1LowerCtx, s: integer, ty: Stage1AstTyp) {
    when ty is {
        Stage1AstTyp.infer => {
            maps.remove(ctx.slot_types, s)
        }
        _ => {
            when maps.get(ctx.slot_types, s) is {
                Option.none => { maps.set(ctx.slot_types, s, ty) }
                Option.some(value: old) => {
                    if not stage1_lower_typ_equal(old, ty) then {
                        maps.remove(ctx.slot_types, s)
                    }
                }
            }
        }
    }
}

function stage1_lower_check_basic_types(pos: Stage1AstPos, what: string, expected: Stage1AstTyp, actual: Stage1AstTyp) {
    when expected is {
        Stage1AstTyp.basic(name: e) => {
            when actual is {
                Stage1AstTyp.basic(name: a) => {
                    if e != a then {
                        stage1_lower_fail(pos,
                            what + " expects `" + e + "` but got `" + a
                            + "`; use `as " + e + "` for an explicit conversion")
                    }
                }
                _ => { }
            }
        }
        _ => { }
    }
}

function stage1_lower_check_slot_expected(ctx: Stage1LowerCtx, pos: Stage1AstPos, what: string, expected: Stage1AstTyp, slot: integer) {
    when expected is {
        Stage1AstTyp.infer => { return }
        _ => { }
    }
    when stage1_lower_slot_type(ctx, slot) is {
        Option.none => { return }
        Option.some(value: actual) => {
            stage1_lower_check_basic_types(pos, what, expected, actual)
        }
    }
}

// ---------------------------------------------------------------- slot-kind inference per instruction

function stage1_lower_infer_set(mutable ctx: Stage1LowerCtx, dst: integer, ty: Option<Stage1AstTyp>) {
    when ty is {
        Option.some(value: t) => {
            when t is {
                Stage1AstTyp.infer => { }
                _ => { stage1_lower_set_slot_type(ctx, dst, t) }
            }
        }
        Option.none => { }
    }
}

function stage1_lower_infer_index_result(mutable ctx: Stage1LowerCtx, dst: integer, obj: integer) {
    when stage1_lower_slot_type(ctx, obj) is {
        Option.some(value: ot) => {
            when ot is {
                Stage1AstTyp.list_of(elem: t) => {
                    if not stage1_lower_typ_is_infer(t) then {
                        stage1_lower_set_slot_type(ctx, dst, t)
                    }
                }
                Stage1AstTyp.array_of(elem: t, length: _n) => {
                    if not stage1_lower_typ_is_infer(t) then {
                        stage1_lower_set_slot_type(ctx, dst, t)
                    }
                }
                Stage1AstTyp.map_of(key: _k, value: v) => {
                    if not stage1_lower_typ_is_infer(v) then {
                        stage1_lower_set_slot_type(ctx, dst, v)
                    }
                }
                Stage1AstTyp.basic(name: bn) => {
                    if bn == "string" then {
                        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("character"))
                    }
                }
                _ => { }
            }
        }
        Option.none => { }
    }
}

function stage1_lower_infer_index_set(mutable ctx: Stage1LowerCtx, obj: integer, value_slot: integer) {
    when stage1_lower_slot_type(ctx, obj) is {
        Option.some(value: ot) => {
            when ot is {
                Stage1AstTyp.list_of(elem: et) => {
                    if stage1_lower_typ_is_infer(et) then {
                        when stage1_lower_slot_type(ctx, value_slot) is {
                            Option.some(value: vt) => {
                                if not stage1_lower_typ_is_infer(vt) then {
                                    maps.set(ctx.slot_types, obj, Stage1AstTyp.list_of(elem: vt))
                                }
                            }
                            Option.none => { }
                        }
                    }
                }
                _ => { }
            }
        }
        Option.none => { }
    }
}

function stage1_lower_infer_builtin(mutable ctx: Stage1LowerCtx, dst: integer, name: string, slots: [integer]) {
    if name == "argument_integer" or name == "parse_integer" or name == "length" or name == "strings.length" then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("integer"))
    } else if (name == "argument_string" or name == "format_fixed" or name == "strings.fixed"
        or name == "strings.pad_left" or name == "strings.join" or name == "read_stdin_all"
        or name == "_runtime_format_scientific" or name == "_runtime_format_fixed") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("string"))
    } else if (name == "sqrt" or name == "clock_seconds" or name == "_runtime_math_floor"
        or name == "_runtime_math_ceil" or name == "_runtime_math_round"
        or name == "_runtime_math_trunc" or name == "_runtime_math_pow"
        or name == "_runtime_math_exp" or name == "_runtime_math_log"
        or name == "_runtime_math_log10" or name == "_runtime_math_sin"
        or name == "_runtime_math_cos" or name == "_runtime_math_tan"
        or name == "_runtime_math_asin" or name == "_runtime_math_acos"
        or name == "_runtime_math_atan" or name == "_runtime_math_atan2"
        or name == "_runtime_math_hypot") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("float"))
    } else if (name == "_runtime_math_is_nan" or name == "_runtime_math_is_finite"
        or name == "_runtime_math_is_infinite") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("boolean"))
    } else if (name == "_runtime_math_wrapping_add" or name == "_runtime_math_wrapping_sub"
        or name == "_runtime_math_wrapping_mul" or name == "_runtime_math_wrapping_negate"
        or name == "_runtime_bytes_length" or name == "_runtime_bytes_get") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("integer"))
    } else if (name == "_runtime_bytes_set" or name == "_runtime_bytes_clear"
        or name == "_runtime_bytes_append_byte" or name == "_runtime_bytes_append_bytes"
        or name == "_runtime_bytes_append_string") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit"))
    } else if name == "_runtime_fail" then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit"))
    } else if name == "new_string_builder" then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_named("$builder"))
    } else if name == "abs" then {
        if slots.length() > 0 then {
            when stage1_lower_slot_type(ctx, slots[0]) is {
                Option.some(value: t) => { stage1_lower_set_slot_type(ctx, dst, t) }
                Option.none => { }
            }
        }
    }
}

function stage1_lower_infer_method_call(mutable ctx: Stage1LowerCtx, dst: integer, obj: integer, name: string, xs: [integer]) {
    if name == "push" and xs.length() == 1 then {
        when stage1_lower_slot_type(ctx, obj) is {
            Option.some(value: ot) => {
                when ot is {
                    Stage1AstTyp.list_of(elem: et) => {
                        if stage1_lower_typ_is_infer(et) then {
                            when stage1_lower_slot_type(ctx, xs[0]) is {
                                Option.some(value: vt) => {
                                    if not stage1_lower_typ_is_infer(vt) then {
                                        maps.set(ctx.slot_types, obj, Stage1AstTyp.list_of(elem: vt))
                                    }
                                }
                                Option.none => { }
                            }
                        }
                    }
                    _ => { }
                }
            }
            Option.none => { }
        }
    }
    if name == "length" then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("integer"))
    } else if name == "to_string" then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("string"))
    } else if (name == "push" or name == "pop" or name == "clear" or name == "append"
        or name == "append_string" or name == "append_integer" or name == "append_char"
        or name == "append_byte") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit"))
    }
}

function stage1_lower_infer_as_type(mutable ctx: Stage1LowerCtx, dst: integer, tt: Stage1XirTypetest) {
    when tt is {
        Stage1XirTypetest.tt_integer => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("integer")) }
        Stage1XirTypetest.tt_float => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("float")) }
        Stage1XirTypetest.tt_boolean => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("boolean")) }
        Stage1XirTypetest.tt_character => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("character")) }
        Stage1XirTypetest.tt_string => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("string")) }
        Stage1XirTypetest.tt_unit => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit")) }
        Stage1XirTypetest.tt_none => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("none")) }
        Stage1XirTypetest.tt_list => {
            stage1_lower_set_slot_type(ctx, dst, Stage1AstTyp.list_of(elem: Stage1AstTyp.infer))
        }
        Stage1XirTypetest.tt_map => { }
        Stage1XirTypetest.tt_record(id: tid) => {
            when stage1_lower_record_by_id(ctx.info, tid) is {
                Option.some(value: re) => {
                    stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_named(re.re_name))
                }
                Option.none => { }
            }
        }
        Stage1XirTypetest.tt_choice(id: cid) => {
            when stage1_lower_choice_name_by_id(ctx.info, cid) is {
                Option.some(value: cname) => {
                    stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_named(cname))
                }
                Option.none => { }
            }
        }
        Stage1XirTypetest.tt_tuple => { }
        Stage1XirTypetest.tt_any => { }
    }
}

function stage1_lower_infer_instr(mutable ctx: Stage1LowerCtx, instr: Stage1XirInstr) {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("integer"))
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("float"))
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("character"))
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("string"))
        }
        Stage1XirInstr.i_const_unit(dst: dst) => {
            stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit"))
        }
        Stage1XirInstr.i_const_none(dst: dst) => {
            stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("none"))
        }
        Stage1XirInstr.i_move(payload: p) => {
            when stage1_lower_slot_type(ctx, p.src) is {
                Option.some(value: t) => {
                    if not stage1_lower_typ_is_infer(t) then {
                        stage1_lower_set_slot_type(ctx, p.dst, t)
                    } else {
                        maps.remove(ctx.slot_types, p.dst)
                    }
                }
                Option.none => { maps.remove(ctx.slot_types, p.dst) }
            }
        }
        Stage1XirInstr.i_unary(payload: p) => {
            if p.op == "not" then {
                stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
            } else if p.op == "-" or p.op == "+" then {
                when stage1_lower_slot_type(ctx, p.src) is {
                    Option.some(value: t) => { stage1_lower_set_slot_type(ctx, p.dst, t) }
                    Option.none => { }
                }
            } else if p.op == "~" then {
                stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("integer"))
            }
        }
        Stage1XirInstr.i_binary(payload: p) => {
            if (p.op == "==" or p.op == "!=" or p.op == "<" or p.op == "<=" or p.op == ">"
                or p.op == ">=" or p.op == "in" or p.op == "and" or p.op == "or") then {
                stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
            } else if p.op == "+" then {
                when stage1_lower_slot_type(ctx, p.left) is {
                    Option.some(value: lt) => {
                        when lt is {
                            Stage1AstTyp.basic(name: ln) => {
                                when stage1_lower_slot_type(ctx, p.right) is {
                                    Option.some(value: rt) => {
                                        when rt is {
                                            Stage1AstTyp.basic(name: rn) => {
                                                if ln == rn and (ln == "float" or ln == "integer" or ln == "string") then {
                                                    stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic(ln))
                                                }
                                            }
                                            _ => { }
                                        }
                                    }
                                    Option.none => { }
                                }
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
            } else if (p.op == "-" or p.op == "*" or p.op == "/" or p.op == "%") then {
                when stage1_lower_slot_type(ctx, p.left) is {
                    Option.some(value: lt) => {
                        when lt is {
                            Stage1AstTyp.basic(name: ln) => {
                                when stage1_lower_slot_type(ctx, p.right) is {
                                    Option.some(value: rt) => {
                                        when rt is {
                                            Stage1AstTyp.basic(name: rn) => {
                                                if ln == rn and (ln == "float" or ln == "integer") then {
                                                    stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic(ln))
                                                }
                                            }
                                            _ => { }
                                        }
                                    }
                                    Option.none => { }
                                }
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
            } else if (p.op == "&" or p.op == "|" or p.op == "^" or p.op == "<<" or p.op == ">>") then {
                stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("integer"))
            }
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            let xs = p.items
            if xs.length() == 0 then {
                stage1_lower_set_slot_type(ctx, p.dst, Stage1AstTyp.list_of(elem: Stage1AstTyp.infer))
            } else {
                when stage1_lower_slot_type(ctx, xs[0]) is {
                    Option.some(value: t) => {
                        when t is {
                            Stage1AstTyp.infer => { }
                            _ => {
                                let mutable all_same = true
                                let mutable i = 1
                                while i < xs.length() and all_same {
                                    when stage1_lower_slot_type(ctx, xs[i]) is {
                                        Option.some(value: ti) => {
                                            if not stage1_lower_typ_equal(ti, t) then {
                                                all_same = false
                                            }
                                        }
                                        Option.none => { all_same = false }
                                    }
                                    i += 1
                                }
                                if all_same then {
                                    stage1_lower_set_slot_type(ctx, p.dst, Stage1AstTyp.list_of(elem: t))
                                }
                            }
                        }
                    }
                    Option.none => { }
                }
            }
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            let xs = p.items
            let mutable ts: [Stage1AstTyp] = []
            let mutable all_known = true
            let mutable i = 0
            while i < xs.length() {
                when stage1_lower_slot_type(ctx, xs[i]) is {
                    Option.some(value: t) => { ts.push(t) }
                    Option.none => { all_known = false }
                }
                i += 1
            }
            if all_known then {
                stage1_lower_set_slot_type(ctx, p.dst, Stage1AstTyp.tuple_of(items: ts))
            }
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            maps.remove(ctx.slot_types, p.dst)
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            stage1_lower_infer_index_result(ctx, p.dst, p.obj)
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            stage1_lower_infer_index_result(ctx, p.dst, p.obj)
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("character"))
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("integer"))
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("unit"))
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("unit"))
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("string"))
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            stage1_lower_infer_index_set(ctx, p.obj, p.value)
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            stage1_lower_infer_index_set(ctx, p.obj, p.value)
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            when stage1_lower_slot_type(ctx, p.obj) is {
                Option.some(value: ot) => {
                    when ot is {
                        Stage1AstTyp.basic(name: bn) => {
                            if bn == "string" then {
                                stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("string"))
                            }
                        }
                        Stage1AstTyp.list_of(elem: t) => {
                            stage1_lower_set_slot_type(ctx, p.dst, Stage1AstTyp.list_of(elem: t))
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            stage1_lower_infer_set(ctx, p.dst,
                stage1_lower_record_field_type_by_id(ctx.info, p.record_id, p.index))
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            when stage1_lower_slot_type(ctx, p.obj) is {
                Option.some(value: ot) => {
                    when ot is {
                        Stage1AstTyp.tuple_of(items: ts) => {
                            if p.index >= 0 and p.index < ts.length() then {
                                stage1_lower_infer_set(ctx, p.dst, Option.some(value: ts[p.index]))
                            }
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            when stage1_lower_record_by_id(ctx.info, p.record_id) is {
                Option.some(value: re) => {
                    stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_named(re.re_name))
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            when stage1_lower_choice_name_by_id(ctx.info, p.choice_id) is {
                Option.some(value: cname) => {
                    stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_named(cname))
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_call(payload: p) => {
            when maps.get(ctx.info.funcs, p.name) is {
                Option.some(value: fd) => {
                    when fd.fret is {
                        Option.some(value: t) => {
                            if not stage1_lower_typ_is_infer(t) then {
                                stage1_lower_set_slot_type(ctx, p.dst, t)
                            }
                        }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            when stage1_lower_slot_type(ctx, p.fn) is {
                Option.some(value: ft) => {
                    when ft is {
                        Stage1AstTyp.func_of(args: _args, ret: ret) => {
                            if not stage1_lower_typ_is_infer(ret) then {
                                stage1_lower_set_slot_type(ctx, p.dst, ret)
                            }
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            stage1_lower_infer_builtin(ctx, p.dst, p.name, p.args)
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            stage1_lower_infer_method_call(ctx, p.dst, p.receiver, p.name, p.args)
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            stage1_lower_infer_as_type(ctx, p.dst, p.ty)
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("string"))
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("string"))
        }
        Stage1XirInstr.i_channel_receive(payload: p) => {
            when stage1_lower_slot_type(ctx, p.channel) is {
                Option.some(value: ct) => {
                    when ct is {
                        Stage1AstTyp.channel_of(elem: elem, direction: _dir) => {
                            if not stage1_lower_typ_is_infer(elem) then {
                                stage1_lower_set_slot_type(ctx, p.dst, elem)
                            }
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            when maps.get(ctx.info.constants, p.name) is {
                Option.some(value: entry) => {
                    when entry.co_type is {
                        Option.some(value: t) => {
                            if not stage1_lower_typ_is_infer(t) then {
                                stage1_lower_set_slot_type(ctx, p.dst, t)
                            }
                        }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
        }
        _ => { }
    }
}

// ---------------------------------------------------------------- emission helpers

function stage1_lower_new_slot(mutable ctx: Stage1LowerCtx) -> integer {
    let s = ctx.nslots
    ctx.nslots = s + 1
    return s
}

function stage1_lower_fresh_label(mutable ctx: Stage1LowerCtx) -> integer {
    let l = ctx.next_label
    ctx.next_label = l + 1
    return l
}

function stage1_lower_emit(mutable ctx: Stage1LowerCtx, instr: Stage1XirInstr) {
    stage1_lower_infer_instr(ctx, instr)
    ctx.code.push(instr)
}

function stage1_lower_get_rethrow_label(mutable ctx: Stage1LowerCtx) -> integer {
    when ctx.rethrow_label is {
        Option.some(value: l) => { return l }
        Option.none => { }
    }
    let l = stage1_lower_fresh_label(ctx)
    ctx.rethrow_label = Option.some(value: l)
    return l
}

function stage1_lower_emit_check_throw(mutable ctx: Stage1LowerCtx) {
    let mutable target = 0
    if ctx.handlers.length() > 0 then {
        target = ctx.handlers[0]
    } else {
        target = stage1_lower_get_rethrow_label(ctx)
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_throw(label: target))
}

function stage1_lower_emit_join_tasks_raw(mutable ctx: Stage1LowerCtx) {
    when ctx.task_group is {
        Option.none => { }
        Option.some(value: g) => {
            let d = stage1_lower_new_slot(ctx)
            let mutable args: [integer] = [g]
            stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
                dst: d, name: "_runtime_task_join_all", args: args)))
        }
    }
}

function stage1_lower_is_integer_slot(ctx: Stage1LowerCtx, s: integer) -> boolean {
    when stage1_lower_slot_type(ctx, s) is {
        Option.some(value: t) => { return stage1_lower_typ_is_basic(t, "integer") }
        Option.none => { return false }
    }
    return false
}

function stage1_lower_is_list_slot(ctx: Stage1LowerCtx, s: integer) -> boolean {
    when stage1_lower_slot_type(ctx, s) is {
        Option.some(value: t) => { return stage1_lower_typ_is_list_or_array(t) }
        Option.none => { return false }
    }
    return false
}

function stage1_lower_is_string_slot(ctx: Stage1LowerCtx, s: integer) -> boolean {
    when stage1_lower_slot_type(ctx, s) is {
        Option.some(value: t) => { return stage1_lower_typ_is_basic(t, "string") }
        Option.none => { return false }
    }
    return false
}

function stage1_lower_emit_index_get(mutable ctx: Stage1LowerCtx, dst: integer, obj: integer, index: integer) {
    if stage1_lower_is_integer_slot(ctx, index) then {
        if stage1_lower_is_list_slot(ctx, obj) then {
            stage1_lower_emit(ctx, Stage1XirInstr.i_typed_index_get(payload: Stage1XirTypedIndexGet(
                dst: dst, obj: obj, index: index)))
        } else if stage1_lower_is_string_slot(ctx, obj) then {
            stage1_lower_emit(ctx, Stage1XirInstr.i_typed_string_get(payload: Stage1XirTypedStringGet(
                dst: dst, obj: obj, index: index)))
        } else {
            stage1_lower_emit(ctx, Stage1XirInstr.i_index_get(payload: Stage1XirIndexGet(
                dst: dst, obj: obj, index: index)))
        }
    } else {
        stage1_lower_emit(ctx, Stage1XirInstr.i_index_get(payload: Stage1XirIndexGet(
            dst: dst, obj: obj, index: index)))
    }
}

function stage1_lower_emit_index_set(mutable ctx: Stage1LowerCtx, obj: integer, index: integer, value_slot: integer) {
    if stage1_lower_is_integer_slot(ctx, index) and stage1_lower_is_list_slot(ctx, obj) then {
        stage1_lower_emit(ctx, Stage1XirInstr.i_typed_index_set(payload: Stage1XirTypedIndexSet(
            obj: obj, index: index, value: value_slot)))
    } else {
        stage1_lower_emit(ctx, Stage1XirInstr.i_index_set(payload: Stage1XirIndexSet(
            obj: obj, index: index, value: value_slot)))
    }
}

function stage1_lower_emit_const_int(mutable ctx: Stage1LowerCtx, n: integer) -> integer {
    let s = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: s, value: n)))
    return s
}

// ---------------------------------------------------------------- scopes and bindings

function stage1_lower_push_scope(mutable ctx: Stage1LowerCtx) {
    let mutable items: [(string, Stage1LowerBinding)] = []
    ctx.scopes.push(Stage1LowerScope(sc_items: items))
}

function stage1_lower_pop_scope(mutable ctx: Stage1LowerCtx) {
    if ctx.scopes.length() > 1 then {
        ctx.scopes.pop()
    }
}

function stage1_lower_lookup(ctx: Stage1LowerCtx, name: string) -> Option<Stage1LowerBinding> {
    let mutable si = ctx.scopes.length() - 1
    while si >= 0 {
        let scope = ctx.scopes[si]
        let mutable ii = scope.sc_items.length() - 1
        while ii >= 0 {
            let (item_name, binding) = scope.sc_items[ii]
            if item_name == name then {
                return Option.some(value: binding)
            }
            ii -= 1
        }
        si -= 1
    }
    return Option.none
}

function stage1_lower_declare_slot(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    slot: integer,
    is_mutable: boolean,
    boxed: boolean) {
    let scope = ctx.scopes[ctx.scopes.length() - 1]
    let mutable i = 0
    while i < scope.sc_items.length() {
        let (item_name, _binding) = scope.sc_items[i]
        if item_name == name then {
            stage1_lower_fail(pos,
                "`" + name + "` is already declared in this block; choose a new name or use an inner block to shadow it")
        }
        i += 1
    }
    let mutable top = ctx.scopes[ctx.scopes.length() - 1]
    top.sc_items.push((name, Stage1LowerBinding(b_slot: slot, b_mutable: is_mutable, b_boxed: boxed)))
}

function stage1_lower_declare_new(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    is_mutable: boolean,
    boxed: boolean) -> integer {
    let slot = stage1_lower_new_slot(ctx)
    stage1_lower_declare_slot(ctx, pos, name, slot, is_mutable, boxed)
    return slot
}

function stage1_lower_root_of_expr(e: Stage1AstExpr) -> Option<Stage1LowerRoot> {
    when e.desc is {
        Stage1AstExprDesc.e_var(name: n) => {
            return Option.some(value: Stage1LowerRoot.root_var(name: n))
        }
        Stage1AstExprDesc.e_self => {
            return Option.some(value: Stage1LowerRoot.root_self)
        }
        Stage1AstExprDesc.e_index(target: o, index: _idx) => {
            return stage1_lower_root_of_expr(o)
        }
        Stage1AstExprDesc.e_member(receiver: o, name: _n) => {
            return stage1_lower_root_of_expr(o)
        }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_check_mutable_root(mutable ctx: Stage1LowerCtx, pos: Stage1AstPos, target: Stage1AstExpr) {
    when stage1_lower_root_of_expr(target) is {
        Option.none => { }
        Option.some(value: root) => {
            when root is {
                Stage1LowerRoot.root_var(name: n) => {
                    when stage1_lower_lookup(ctx, n) is {
                        Option.some(value: b) => {
                            if not b.b_mutable then {
                                stage1_lower_fail(pos,
                                    "cannot change `" + n + "` because it is not declared with `let mutable`")
                            }
                        }
                        Option.none => {
                            if maps.contains_key(ctx.info.constants, n) then {
                                stage1_lower_fail(pos, "cannot assign to constant `" + n + "`")
                            }
                        }
                    }
                }
                Stage1LowerRoot.root_self => {
                    when stage1_lower_lookup(ctx, "self") is {
                        Option.some(value: b) => {
                            if not b.b_mutable then {
                                stage1_lower_fail(pos,
                                    "this method was not declared with `mutable self`, so it cannot change `self`")
                            }
                        }
                        Option.none => { }
                    }
                }
            }
        }
    }
}

// ---------------------------------------------------------------- type tests

function stage1_lower_resolve_alias_go(
    info: Stage1LowerInfo,
    visited: [string],
    ty: Stage1AstTyp) -> Result<Stage1AstTyp, string> {
    when ty is {
        Stage1AstTyp.named(name: n, args: _args) => {
            if stage1_lower_list_contains_string(visited, n) then {
                return Result.error(problem: "cyclic type alias involving `" + n + "`")
            }
            when maps.get(info.aliases, n) is {
                Option.some(value: t2) => {
                    return stage1_lower_resolve_alias_go(info, stage1_lower_cons_string(n, visited), t2)
                }
                Option.none => {
                    when maps.get(info.newtypes, n) is {
                        Option.some(value: t2) => {
                            return stage1_lower_resolve_alias_go(info, stage1_lower_cons_string(n, visited), t2)
                        }
                        Option.none => { return Result.ok(value: ty) }
                    }
                }
            }
        }
        _ => { return Result.ok(value: ty) }
    }
    return Result.ok(value: ty)
}

function stage1_lower_resolve_alias_type(info: Stage1LowerInfo, name: string) -> Result<Stage1AstTyp, string> {
    when maps.get(info.aliases, name) is {
        Option.some(value: t) => {
            let mutable start: [string] = [name]
            return stage1_lower_resolve_alias_go(info, start, t)
        }
        Option.none => {
            when maps.get(info.newtypes, name) is {
                Option.some(value: t) => {
                    let mutable start: [string] = [name]
                    return stage1_lower_resolve_alias_go(info, start, t)
                }
                Option.none => { return Result.error(problem: "unknown type `" + name + "`") }
            }
        }
    }
    return Result.error(problem: "unknown type `" + name + "`")
}

function stage1_lower_typetest_of_type(
    ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    ty: Stage1AstTyp) -> Stage1XirTypetest {
    let norm = stage1_lower_normalize_qualified_type(ctx.info, ctx.imports, ctx.module_name, pos, ty)
    when norm is {
        Stage1AstTyp.basic(name: n) => {
            if n == "integer" then { return Stage1XirTypetest.tt_integer }
            if n == "float" then { return Stage1XirTypetest.tt_float }
            if n == "boolean" then { return Stage1XirTypetest.tt_boolean }
            if n == "character" then { return Stage1XirTypetest.tt_character }
            if n == "string" then { return Stage1XirTypetest.tt_string }
            if n == "unit" then { return Stage1XirTypetest.tt_unit }
            stage1_lower_fail(pos, "unknown basic type `" + n + "`")
        }
        Stage1AstTyp.list_of(elem: _e) => { return Stage1XirTypetest.tt_list }
        Stage1AstTyp.array_of(elem: _e, length: _n) => { return Stage1XirTypetest.tt_list }
        Stage1AstTyp.map_of(key: _k, value: _v) => { return Stage1XirTypetest.tt_map }
        Stage1AstTyp.tuple_of(items: _items) => { return Stage1XirTypetest.tt_tuple }
        Stage1AstTyp.func_of(args: _args, ret: _ret) => { return Stage1XirTypetest.tt_any }
        Stage1AstTyp.channel_of(elem: _e, direction: _d) => { return Stage1XirTypetest.tt_any }
        Stage1AstTyp.union_of(items: _items) => {
            stage1_lower_fail(pos, "a union type cannot be used here directly")
        }
        Stage1AstTyp.infer => { return Stage1XirTypetest.tt_any }
        Stage1AstTyp.named(name: n, args: _args) => {
            if stage1_lower_list_contains_string(ctx.type_params, n) then {
                return Stage1XirTypetest.tt_any
            }
            when maps.get(ctx.info.choices, n) is {
                Option.some(value: ce) => { return Stage1XirTypetest.tt_choice(id: ce.ce_id) }
                Option.none => { }
            }
            when maps.get(ctx.info.records, n) is {
                Option.some(value: re) => { return Stage1XirTypetest.tt_record(id: re.re_id) }
                Option.none => { }
            }
            when stage1_lower_resolve_alias_type(ctx.info, n) is {
                Result.ok(value: resolved) => {
                    return stage1_lower_typetest_of_type(ctx, pos, resolved)
                }
                Result.error(problem: msg) => {
                    stage1_lower_fail(pos, msg)
                }
            }
        }
    }
    return Stage1XirTypetest.tt_any
}

function stage1_lower_emit_type_test(
    mutable ctx: Stage1LowerCtx,
    subject: integer,
    ty: Stage1AstTyp,
    pos: Stage1AstPos) -> integer {
    when ty is {
        Stage1AstTyp.union_of(items: ts) => {
            if ts.length() == 0 then {
                stage1_lower_fail(pos, "a union type needs at least one member")
            }
            let mutable acc_opt: Option<integer> = Option.none
            let mutable i = 0
            while i < ts.length() {
                let t = ts[i]
                let d = stage1_lower_new_slot(ctx)
                let tt = stage1_lower_typetest_of_type(ctx, pos, t)
                stage1_lower_emit(ctx, Stage1XirInstr.i_is_type(payload: Stage1XirIsType(
                    dst: d, src: subject, ty: tt)))
                when acc_opt is {
                    Option.none => { acc_opt = Option.some(value: d) }
                    Option.some(value: a) => {
                        let d2 = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                            dst: d2, op: "or", left: a, right: d)))
                        acc_opt = Option.some(value: d2)
                    }
                }
                i += 1
            }
            when acc_opt is {
                Option.some(value: d) => { return d }
                Option.none => { stage1_lower_fail(pos, "empty union type") }
            }
        }
        _ => {
            let d = stage1_lower_new_slot(ctx)
            let tt = stage1_lower_typetest_of_type(ctx, pos, ty)
            stage1_lower_emit(ctx, Stage1XirInstr.i_is_type(payload: Stage1XirIsType(
                dst: d, src: subject, ty: tt)))
            return d
        }
    }
    return 0
}

// ---------------------------------------------------------------- free-variable scanning

function stage1_lower_concat_strings(a: [string], b: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    i = 0
    while i < b.length() {
        out.push(b[i])
        i += 1
    }
    return out
}

function stage1_lower_fv_add(mutable found: [string], name: string) {
    if not stage1_lower_list_contains_string(found, name) then {
        found.push(name)
    }
}

function stage1_lower_pattern_names(pat: Stage1AstPattern) -> [string] {
    let mutable out: [string] = []
    when pat is {
        Stage1AstPattern.p_wild => { }
        Stage1AstPattern.p_lit(lit: _lit) => { }
        Stage1AstPattern.p_qual(segments: _segs, args: args_opt) => {
            when args_opt is {
                Option.some(value: args) => {
                    let mutable i = 0
                    while i < args.length() {
                        let names = stage1_lower_pattern_names(args[i].pat_value)
                        let mutable j = 0
                        while j < names.length() {
                            out.push(names[j])
                            j += 1
                        }
                        i += 1
                    }
                }
                Option.none => { }
            }
        }
        Stage1AstPattern.p_var(name: n) => { out.push(n) }
        Stage1AstPattern.p_type(ty: _ty, name: nm) => {
            when nm is {
                Option.some(value: n) => { out.push(n) }
                Option.none => { }
            }
        }
        Stage1AstPattern.p_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                let names = stage1_lower_pattern_names(items[i])
                let mutable j = 0
                while j < names.length() {
                    out.push(names[j])
                    j += 1
                }
                i += 1
            }
        }
    }
    return out
}

function stage1_lower_binding_names(binding: Stage1AstBinding) -> [string] {
    let mutable out: [string] = []
    when binding is {
        Stage1AstBinding.b_name(name: n) => { out.push(n) }
        Stage1AstBinding.b_wild => { }
        Stage1AstBinding.b_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                let names = stage1_lower_binding_names(items[i])
                let mutable j = 0
                while j < names.length() {
                    out.push(names[j])
                    j += 1
                }
                i += 1
            }
        }
    }
    return out
}

function stage1_lower_scan_func_names(mutable found: [string], bound: [string], fd: Stage1AstFuncDecl) {
    let mutable params: [string] = []
    let mutable i = 0
    while i < fd.fparams.length() {
        let p = fd.fparams[i]
        if p.pself then {
            params.push("self")
        } else {
            params.push(p.pname)
        }
        i += 1
    }
    let bound_prime = stage1_lower_concat_strings(params, bound)
    i = 0
    while i < fd.fparams.length() {
        when fd.fparams[i].pdefault is {
            Option.some(value: e) => { stage1_lower_scan_expr_names(found, bound_prime, e) }
            Option.none => { }
        }
        i += 1
    }
    stage1_lower_scan_block_names(found, bound_prime, fd.fbody)
}

function stage1_lower_scan_block_names(mutable found: [string], bound: [string], stmts: [Stage1AstStmt]) {
    let mutable current = bound
    let mutable i = 0
    while i < stmts.length() {
        current = stage1_lower_scan_stmt_names(found, current, stmts[i])
        i += 1
    }
}

function stage1_lower_scan_expr_names(mutable found: [string], bound: [string], e: Stage1AstExpr) {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => {
            when lit is {
                Stage1AstLiteral.string_lit(fragments: frags) => {
                    let mutable i = 0
                    while i < frags.length() {
                        when frags[i] is {
                            Stage1AstStrFrag.str_lit(text: _t) => { }
                            Stage1AstStrFrag.str_interp(expr: sub) => {
                                stage1_lower_scan_expr_names(found, bound, sub)
                            }
                        }
                        i += 1
                    }
                }
                _ => { }
            }
        }
        Stage1AstExprDesc.e_unit => { }
        Stage1AstExprDesc.e_var(name: n) => {
            if not stage1_lower_list_contains_string(bound, n) then {
                stage1_lower_fv_add(found, n)
            }
        }
        Stage1AstExprDesc.e_self => {
            if not stage1_lower_list_contains_string(bound, "self") then {
                stage1_lower_fv_add(found, "self")
            }
        }
        Stage1AstExprDesc.e_unary(op: _op, operand: a) => {
            stage1_lower_scan_expr_names(found, bound, a)
        }
        Stage1AstExprDesc.e_is(value: a, ty: _ty) => {
            stage1_lower_scan_expr_names(found, bound, a)
        }
        Stage1AstExprDesc.e_as(value: a, ty: _ty) => {
            stage1_lower_scan_expr_names(found, bound, a)
        }
        Stage1AstExprDesc.e_binary(op: _op, left: a, right: b) => {
            stage1_lower_scan_expr_names(found, bound, a)
            stage1_lower_scan_expr_names(found, bound, b)
        }
        Stage1AstExprDesc.e_range(start: a, stop: b, inclusive: _inc) => {
            stage1_lower_scan_expr_names(found, bound, a)
            stage1_lower_scan_expr_names(found, bound, b)
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            stage1_lower_scan_expr_names(found, bound, callee)
            let mutable i = 0
            while i < args.length() {
                stage1_lower_scan_expr_names(found, bound, args[i].arg_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: _n, args: args) => {
            stage1_lower_scan_expr_names(found, bound, recv)
            let mutable i = 0
            while i < args.length() {
                stage1_lower_scan_expr_names(found, bound, args[i].arg_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: _n) => {
            stage1_lower_scan_expr_names(found, bound, recv)
        }
        Stage1AstExprDesc.e_index(target: target, index: index) => {
            stage1_lower_scan_expr_names(found, bound, target)
            stage1_lower_scan_expr_names(found, bound, index)
        }
        Stage1AstExprDesc.e_slice(target: target, start_kind: start_kind, stop_kind: stop_kind) => {
            stage1_lower_scan_expr_names(found, bound, target)
            when start_kind is {
                Stage1AstSliceStart.slice_start_omitted => { }
                Stage1AstSliceStart.slice_start_from(value: x) => {
                    stage1_lower_scan_expr_names(found, bound, x)
                }
            }
            when stop_kind is {
                Stage1AstSliceStop.slice_stop_omitted => { }
                Stage1AstSliceStop.slice_stop_until(value: x) => {
                    stage1_lower_scan_expr_names(found, bound, x)
                }
                Stage1AstSliceStop.slice_stop_through(value: x) => {
                    stage1_lower_scan_expr_names(found, bound, x)
                }
            }
        }
        Stage1AstExprDesc.e_list(items: items) => {
            let mutable i = 0
            while i < items.length() {
                stage1_lower_scan_expr_names(found, bound, items[i])
                i += 1
            }
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                stage1_lower_scan_expr_names(found, bound, items[i])
                i += 1
            }
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable i = 0
            while i < entries.length() {
                stage1_lower_scan_expr_names(found, bound, entries[i].map_key)
                stage1_lower_scan_expr_names(found, bound, entries[i].map_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_anon_func(value: fd) => {
            stage1_lower_scan_func_names(found, bound, fd)
        }
        Stage1AstExprDesc.e_channel_new(elem: _ty, direction: _dir) => { }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            let mutable i = 0
            while i < ia.ia_outputs.length() {
                stage1_lower_scan_expr_names(found, bound, ia.ia_outputs[i].ao_expr)
                i += 1
            }
            i = 0
            while i < ia.ia_inputs.length() {
                stage1_lower_scan_expr_names(found, bound, ia.ia_inputs[i].ao_expr)
                i += 1
            }
        }
    }
}

function stage1_lower_scan_stmt_names(mutable found: [string], bound: [string], s: Stage1AstStmt) -> [string] {
    when s.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: _m, binding: binding, ty: _ty, value: value) => {
            stage1_lower_scan_expr_names(found, bound, value)
            return stage1_lower_concat_strings(stage1_lower_binding_names(binding), bound)
        }
        Stage1AstStmtDesc.s_assign(target: target, op: _op, value: value) => {
            stage1_lower_scan_expr_names(found, bound, target)
            stage1_lower_scan_expr_names(found, bound, value)
        }
        Stage1AstStmtDesc.s_expr(value: value) => {
            stage1_lower_scan_expr_names(found, bound, value)
        }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            stage1_lower_scan_expr_names(found, bound, cond)
            stage1_lower_scan_block_names(found, bound, then_block)
            when else_block is {
                Option.some(value: b) => { stage1_lower_scan_block_names(found, bound, b) }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            stage1_lower_scan_expr_names(found, bound, cond)
            stage1_lower_scan_block_names(found, bound, body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            stage1_lower_scan_block_names(found, bound, body)
        }
        Stage1AstStmtDesc.s_labeled(label: _label, inner: inner) => {
            return stage1_lower_scan_stmt_names(found, bound, inner)
        }
        Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
            stage1_lower_scan_expr_names(found, bound, iterable)
            stage1_lower_scan_block_names(found, stage1_lower_concat_strings(bindings, bound), body)
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            stage1_lower_scan_expr_names(found, bound, subject)
            let mutable i = 0
            while i < arms.length() {
                let arm = arms[i]
                let mutable names: [string] = []
                let mutable pi = 0
                while pi < arm.arm_patterns.length() {
                    let pnames = stage1_lower_pattern_names(arm.arm_patterns[pi])
                    let mutable j = 0
                    while j < pnames.length() {
                        names.push(pnames[j])
                        j += 1
                    }
                    pi += 1
                }
                let b_prime = stage1_lower_concat_strings(names, bound)
                when arm.arm_guard is {
                    Option.some(value: g) => { stage1_lower_scan_expr_names(found, b_prime, g) }
                    Option.none => { }
                }
                stage1_lower_scan_block_names(found, b_prime, arm.arm_body)
                i += 1
            }
        }
        Stage1AstStmtDesc.s_break(label: _label) => { }
        Stage1AstStmtDesc.s_continue(label: _label) => { }
        Stage1AstStmtDesc.s_return(value: value) => {
            when value is {
                Option.some(value: e) => { stage1_lower_scan_expr_names(found, bound, e) }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_throw(value: value) => {
            stage1_lower_scan_expr_names(found, bound, value)
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            stage1_lower_scan_block_names(found, bound, body)
            let mutable i = 0
            while i < catches.length() {
                let c = catches[i]
                let b_prime = stage1_lower_scan_catch_bound(c, bound)
                stage1_lower_scan_block_names(found, b_prime, c.catch_body)
                i += 1
            }
            when finally_block is {
                Option.some(value: b) => { stage1_lower_scan_block_names(found, bound, b) }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_concurrently(body: body) => {
            stage1_lower_scan_block_names(found, bound, body)
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            let mutable i = 0
            while i < clauses.length() {
                let c = clauses[i]
                stage1_lower_scan_expr_names(found, bound, c.wait_expr)
                let mutable names: [string] = []
                when c.wait_binding is {
                    Option.some(value: p) => { names = stage1_lower_pattern_names(p) }
                    Option.none => { }
                }
                stage1_lower_scan_block_names(found, stage1_lower_concat_strings(names, bound), c.wait_body)
                i += 1
            }
        }
    }
    return bound
}

function stage1_lower_scan_catch_bound(c: Stage1AstCatchClause, bound: [string]) -> [string] {
    when c.catch_name is {
        Option.some(value: n) => { return stage1_lower_cons_string(n, bound) }
        Option.none => { return bound }
    }
    return bound
}

function stage1_lower_free_vars_func(fd: Stage1AstFuncDecl) -> [string] {
    let mutable found: [string] = []
    let mutable empty: [string] = []
    stage1_lower_scan_func_names(found, empty, fd)
    return found
}

// ---------------------------------------------------------------- anon / concurrently scans

function stage1_lower_expr_has_anon(e: Stage1AstExpr) -> boolean {
    when e.desc is {
        Stage1AstExprDesc.e_anon_func(value: _fd) => { return true }
        Stage1AstExprDesc.e_channel_new(elem: _ty, direction: _dir) => { return false }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            let mutable i = 0
            while i < ia.ia_outputs.length() {
                if stage1_lower_expr_has_anon(ia.ia_outputs[i].ao_expr) then {
                    return true
                }
                i += 1
            }
            i = 0
            while i < ia.ia_inputs.length() {
                if stage1_lower_expr_has_anon(ia.ia_inputs[i].ao_expr) then {
                    return true
                }
                i += 1
            }
            return false
        }
        Stage1AstExprDesc.e_lit(lit: lit) => {
            when lit is {
                Stage1AstLiteral.string_lit(fragments: frags) => {
                    let mutable i = 0
                    while i < frags.length() {
                        when frags[i] is {
                            Stage1AstStrFrag.str_lit(text: _t) => { }
                            Stage1AstStrFrag.str_interp(expr: sub) => {
                                if stage1_lower_expr_has_anon(sub) then {
                                    return true
                                }
                            }
                        }
                        i += 1
                    }
                    return false
                }
                _ => { return false }
            }
        }
        Stage1AstExprDesc.e_unit => { return false }
        Stage1AstExprDesc.e_var(name: _n) => { return false }
        Stage1AstExprDesc.e_self => { return false }
        Stage1AstExprDesc.e_unary(op: _op, operand: a) => { return stage1_lower_expr_has_anon(a) }
        Stage1AstExprDesc.e_as(value: a, ty: _ty) => { return stage1_lower_expr_has_anon(a) }
        Stage1AstExprDesc.e_is(value: a, ty: _ty) => { return stage1_lower_expr_has_anon(a) }
        Stage1AstExprDesc.e_binary(op: _op, left: a, right: b) => {
            if stage1_lower_expr_has_anon(a) then { return true }
            return stage1_lower_expr_has_anon(b)
        }
        Stage1AstExprDesc.e_range(start: a, stop: b, inclusive: _inc) => {
            if stage1_lower_expr_has_anon(a) then { return true }
            return stage1_lower_expr_has_anon(b)
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            if stage1_lower_expr_has_anon(callee) then { return true }
            let mutable i = 0
            while i < args.length() {
                if stage1_lower_expr_has_anon(args[i].arg_value) then { return true }
                i += 1
            }
            return false
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: _n, args: args) => {
            if stage1_lower_expr_has_anon(recv) then { return true }
            let mutable i = 0
            while i < args.length() {
                if stage1_lower_expr_has_anon(args[i].arg_value) then { return true }
                i += 1
            }
            return false
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: _n) => {
            return stage1_lower_expr_has_anon(recv)
        }
        Stage1AstExprDesc.e_index(target: a, index: b) => {
            if stage1_lower_expr_has_anon(a) then { return true }
            return stage1_lower_expr_has_anon(b)
        }
        Stage1AstExprDesc.e_slice(target: target, start_kind: start_kind, stop_kind: stop_kind) => {
            if stage1_lower_expr_has_anon(target) then { return true }
            when start_kind is {
                Stage1AstSliceStart.slice_start_omitted => { }
                Stage1AstSliceStart.slice_start_from(value: x) => {
                    if stage1_lower_expr_has_anon(x) then { return true }
                }
            }
            when stop_kind is {
                Stage1AstSliceStop.slice_stop_omitted => { }
                Stage1AstSliceStop.slice_stop_until(value: x) => {
                    if stage1_lower_expr_has_anon(x) then { return true }
                }
                Stage1AstSliceStop.slice_stop_through(value: x) => {
                    if stage1_lower_expr_has_anon(x) then { return true }
                }
            }
            return false
        }
        Stage1AstExprDesc.e_list(items: items) => {
            let mutable i = 0
            while i < items.length() {
                if stage1_lower_expr_has_anon(items[i]) then { return true }
                i += 1
            }
            return false
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                if stage1_lower_expr_has_anon(items[i]) then { return true }
                i += 1
            }
            return false
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable i = 0
            while i < entries.length() {
                if stage1_lower_expr_has_anon(entries[i].map_key) then { return true }
                if stage1_lower_expr_has_anon(entries[i].map_value) then { return true }
                i += 1
            }
            return false
        }
    }
    return false
}

function stage1_lower_block_has_anon(stmts: [Stage1AstStmt]) -> boolean {
    let mutable i = 0
    while i < stmts.length() {
        if stage1_lower_stmt_has_anon(stmts[i]) then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lower_stmt_has_anon(s: Stage1AstStmt) -> boolean {
    when s.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: _m, binding: _b, ty: _ty, value: value) => {
            return stage1_lower_expr_has_anon(value)
        }
        Stage1AstStmtDesc.s_assign(target: target, op: _op, value: value) => {
            if stage1_lower_expr_has_anon(target) then { return true }
            return stage1_lower_expr_has_anon(value)
        }
        Stage1AstStmtDesc.s_expr(value: e) => { return stage1_lower_expr_has_anon(e) }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            if stage1_lower_expr_has_anon(cond) then { return true }
            if stage1_lower_block_has_anon(then_block) then { return true }
            when else_block is {
                Option.some(value: b) => { return stage1_lower_block_has_anon(b) }
                Option.none => { return false }
            }
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            if stage1_lower_expr_has_anon(cond) then { return true }
            return stage1_lower_block_has_anon(body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => { return stage1_lower_block_has_anon(body) }
        Stage1AstStmtDesc.s_labeled(label: _label, inner: inner) => {
            return stage1_lower_stmt_has_anon(inner)
        }
        Stage1AstStmtDesc.s_for(bindings: _b, iterable: iterable, body: body) => {
            if stage1_lower_expr_has_anon(iterable) then { return true }
            return stage1_lower_block_has_anon(body)
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            if stage1_lower_expr_has_anon(subject) then { return true }
            let mutable i = 0
            while i < arms.length() {
                let arm = arms[i]
                when arm.arm_guard is {
                    Option.some(value: g) => {
                        if stage1_lower_expr_has_anon(g) then { return true }
                    }
                    Option.none => { }
                }
                if stage1_lower_block_has_anon(arm.arm_body) then { return true }
                i += 1
            }
            return false
        }
        Stage1AstStmtDesc.s_break(label: _label) => { return false }
        Stage1AstStmtDesc.s_continue(label: _label) => { return false }
        Stage1AstStmtDesc.s_return(value: value) => {
            when value is {
                Option.some(value: e) => { return stage1_lower_expr_has_anon(e) }
                Option.none => { return false }
            }
        }
        Stage1AstStmtDesc.s_throw(value: e) => { return stage1_lower_expr_has_anon(e) }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            if stage1_lower_block_has_anon(body) then { return true }
            let mutable i = 0
            while i < catches.length() {
                if stage1_lower_block_has_anon(catches[i].catch_body) then { return true }
                i += 1
            }
            when finally_block is {
                Option.some(value: b) => { return stage1_lower_block_has_anon(b) }
                Option.none => { return false }
            }
        }
        Stage1AstStmtDesc.s_concurrently(body: _body) => { return true }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            let mutable i = 0
            while i < clauses.length() {
                let c = clauses[i]
                if stage1_lower_expr_has_anon(c.wait_expr) then { return true }
                if stage1_lower_block_has_anon(c.wait_body) then { return true }
                i += 1
            }
            return false
        }
    }
    return false
}

function stage1_lower_block_has_concurrently(stmts: [Stage1AstStmt]) -> boolean {
    let mutable i = 0
    while i < stmts.length() {
        if stage1_lower_stmt_has_concurrently(stmts[i]) then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lower_stmt_has_concurrently(s: Stage1AstStmt) -> boolean {
    when s.desc is {
        Stage1AstStmtDesc.s_concurrently(body: _body) => { return true }
        Stage1AstStmtDesc.s_let(is_mutable: _m, binding: _b, ty: _ty, value: _v) => { return false }
        Stage1AstStmtDesc.s_assign(target: _t, op: _op, value: _v) => { return false }
        Stage1AstStmtDesc.s_expr(value: _v) => { return false }
        Stage1AstStmtDesc.s_return(value: _v) => { return false }
        Stage1AstStmtDesc.s_throw(value: _v) => { return false }
        Stage1AstStmtDesc.s_break(label: _l) => { return false }
        Stage1AstStmtDesc.s_continue(label: _l) => { return false }
        Stage1AstStmtDesc.s_if(cond: _c, then_block: then_block, else_block: else_block) => {
            if stage1_lower_block_has_concurrently(then_block) then { return true }
            when else_block is {
                Option.some(value: b) => { return stage1_lower_block_has_concurrently(b) }
                Option.none => { return false }
            }
        }
        Stage1AstStmtDesc.s_while(cond: _c, body: body) => {
            return stage1_lower_block_has_concurrently(body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            return stage1_lower_block_has_concurrently(body)
        }
        Stage1AstStmtDesc.s_labeled(label: _l, inner: inner) => {
            return stage1_lower_stmt_has_concurrently(inner)
        }
        Stage1AstStmtDesc.s_for(bindings: _b, iterable: _i, body: body) => {
            return stage1_lower_block_has_concurrently(body)
        }
        Stage1AstStmtDesc.s_when(subject: _s, arms: arms) => {
            let mutable i = 0
            while i < arms.length() {
                if stage1_lower_block_has_concurrently(arms[i].arm_body) then {
                    return true
                }
                i += 1
            }
            return false
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            if stage1_lower_block_has_concurrently(body) then { return true }
            let mutable i = 0
            while i < catches.length() {
                if stage1_lower_block_has_concurrently(catches[i].catch_body) then {
                    return true
                }
                i += 1
            }
            when finally_block is {
                Option.some(value: b) => { return stage1_lower_block_has_concurrently(b) }
                Option.none => { return false }
            }
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            let mutable i = 0
            while i < clauses.length() {
                if stage1_lower_block_has_concurrently(clauses[i].wait_body) then {
                    return true
                }
                i += 1
            }
            return false
        }
    }
    return false
}

// ---------------------------------------------------------------- call helpers

record Stage1LowerModChoice {
    mc_module: string,
    mc_choice: Stage1LowerChoiceEntry,
}

function stage1_lower_lookup_none(ctx: Stage1LowerCtx, name: string) -> boolean {
    when stage1_lower_lookup(ctx, name) is {
        Option.none => { return true }
        Option.some(value: _b) => { return false }
    }
    return true
}

function stage1_lower_map_get_string_or(map: {string: string}, key: string, fallback: string) -> string {
    when maps.get(map, key) is {
        Option.some(value: v) => { return v }
        Option.none => { return fallback }
    }
    return fallback
}

function stage1_lower_field_params(fields: [Stage1AstFieldDecl]) -> [Stage1LowerParamSpec] {
    let mutable out: [Stage1LowerParamSpec] = []
    let mutable i = 0
    while i < fields.length() {
        let f = fields[i]
        out.push(Stage1LowerParamSpec(
            ps_name: f.fld_name,
            ps_type: f.fld_type,
            ps_default: Option.none))
        i += 1
    }
    return out
}

function stage1_lower_params_of_ast(params: [Stage1AstParam]) -> [Stage1LowerParamSpec] {
    let mutable out: [Stage1LowerParamSpec] = []
    let mutable i = 0
    while i < params.length() {
        let p = params[i]
        out.push(Stage1LowerParamSpec(
            ps_name: p.pname,
            ps_type: p.ptype,
            ps_default: p.pdefault))
        i += 1
    }
    return out
}

function stage1_lower_arity_error(pos: Stage1AstPos, name: string, expected: integer, got: integer) {
    let mutable expected_text = string(expected)
    let mutable expected_plural = "s"
    if expected == 1 then {
        expected_text = "1"
        expected_plural = ""
    }
    let mutable got_word = "were"
    if got == 1 then {
        got_word = "was"
    }
    stage1_lower_fail(pos,
        "`" + name + "` expects " + expected_text + " argument" + expected_plural
        + ", but " + string(got) + " " + got_word + " given")
}

function stage1_lower_lower_args_builtin(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    args: [Stage1AstCallArg]) -> [integer] {
    let mutable i = 0
    while i < args.length() {
        let arg = args[i]
        when arg.arg_name is {
            Option.some(value: _n) => {
                stage1_lower_fail(arg.arg_value.pos,
                    "built-in function `" + name + "` takes positional arguments only")
            }
            Option.none => { }
        }
        i += 1
    }
    let mutable slots: [integer] = []
    i = 0
    while i < args.length() {
        slots.push(stage1_lower_lower_expr(ctx, args[i].arg_value))
        i += 1
    }
    return slots
}

function stage1_lower_lower_and_builtin(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    builtin_name: string,
    arity_n: integer,
    args: [Stage1AstCallArg]) -> integer {
    let got = args.length()
    if got != arity_n then {
        stage1_lower_arity_error(pos, name, arity_n, got)
    }
    let slots = stage1_lower_lower_args_builtin(ctx, pos, name, args)
    let d = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
        dst: d, name: builtin_name, args: slots)))
    stage1_lower_emit_check_throw(ctx)
    return d
}

function stage1_lower_lower_builtin(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    args: [Stage1AstCallArg]) -> integer {
    if name == "string" then {
        let got = args.length()
        if got != 1 then {
            stage1_lower_arity_error(pos, name, 1, got)
        }
        let a = stage1_lower_lower_expr(ctx, args[0].arg_value)
        let d = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_to_string_value(payload: Stage1XirToStringValue(
            dst: d, src: a)))
        return d
    }
    if name == "print" then {
        let slots = stage1_lower_lower_args_builtin(ctx, pos, name, args)
        let d = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
            dst: d, name: "print", args: slots)))
        return d
    }
    if name == "write_string" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "write_string", 1, args)
    }
    if name == "clock_seconds" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "clock_seconds", 0, args)
    }
    if name == "format_fixed" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "format_fixed", 2, args)
    }
    if name == "sqrt" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "sqrt", 1, args)
    }
    if name == "new_string_builder" or name == "StringBuilder" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "new_string_builder", 0, args)
    }
    if name == "argument_integer" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "argument_integer", 2, args)
    }
    if name == "argument_string" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "argument_string", 2, args)
    }
    if name == "read_stdin_all" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "read_stdin_all", 0, args)
    }
    if name == "abs" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "abs", 1, args)
    }
    if name == "parse_integer" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "parse_integer", 1, args)
    }
    if name == "length" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "length", 1, args)
    }
    if name == "exit_program" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "exit_program", 1, args)
    }
    if (name == "_runtime_fail" or name == "_runtime_parse_float" or name == "_runtime_math_floor"
        or name == "_runtime_math_ceil" or name == "_runtime_math_round"
        or name == "_runtime_math_trunc" or name == "_runtime_math_exp"
        or name == "_runtime_math_log" or name == "_runtime_math_log10"
        or name == "_runtime_math_sin" or name == "_runtime_math_cos"
        or name == "_runtime_math_tan" or name == "_runtime_math_asin"
        or name == "_runtime_math_acos" or name == "_runtime_math_atan"
        or name == "_runtime_math_is_nan" or name == "_runtime_math_is_finite"
        or name == "_runtime_math_is_infinite" or name == "_runtime_math_wrapping_negate"
        or name == "_runtime_bytes_new" or name == "_runtime_bytes_from_string"
        or name == "_runtime_bytes_to_string" or name == "_runtime_bytes_length"
        or name == "_runtime_bytes_copy" or name == "_runtime_bytes_clear") then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, name, 1, args)
    }
    if (name == "_runtime_math_pow" or name == "_runtime_math_atan2" or name == "_runtime_math_hypot"
        or name == "_runtime_math_wrapping_add" or name == "_runtime_math_wrapping_sub"
        or name == "_runtime_math_wrapping_mul" or name == "_runtime_format_scientific"
        or name == "_runtime_format_fixed" or name == "_runtime_bytes_get"
        or name == "_runtime_bytes_append_byte" or name == "_runtime_bytes_append_bytes"
        or name == "_runtime_bytes_append_string") then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, name, 2, args)
    }
    if name == "_runtime_bytes_set" or name == "_runtime_bytes_slice" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, name, 3, args)
    }
    when stage1_lower_runtime_builtin_arity(name) is {
        Option.some(value: arity) => {
            return stage1_lower_lower_and_builtin(ctx, pos, name, name, arity, args)
        }
        Option.none => {
            stage1_lower_fail(pos, "unknown built-in function `" + name + "`")
        }
    }
    return 0
}

function stage1_lower_find_param(params: [Stage1LowerParamSpec], name: string) -> Option<integer> {
    let mutable i = 0
    while i < params.length() {
        if params[i].ps_name == name then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function stage1_lower_resolve_call_args(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    what: string,
    scope_prefix: [(string, integer)],
    params: [Stage1LowerParamSpec],
    args: [Stage1AstCallArg]) -> [integer] {
    let n = params.length()
    let mutable slots: [Option<integer>] = []
    let mutable i = 0
    while i < n {
        slots.push(Option.none)
        i += 1
    }
    let mutable next_pos = 0
    let mutable saw_named = false
    let mutable ai = 0
    while ai < args.length() {
        let arg = args[ai]
        let mutable idx = 0
        when arg.arg_name is {
            Option.none => {
                if saw_named then {
                    stage1_lower_fail(arg.arg_value.pos, "positional arguments must come before named arguments")
                }
                if next_pos >= n then {
                    stage1_lower_fail(arg.arg_value.pos, "too many arguments for " + what)
                }
                idx = next_pos
                next_pos = next_pos + 1
            }
            Option.some(value: pname) => {
                saw_named = true
                when stage1_lower_find_param(params, pname) is {
                    Option.some(value: found_idx) => { idx = found_idx }
                    Option.none => {
                        stage1_lower_fail(arg.arg_value.pos,
                            what + " has no parameter named `" + pname + "`")
                    }
                }
            }
        }
        when slots[idx] is {
            Option.some(value: _prev) => {
                stage1_lower_fail(arg.arg_value.pos,
                    "the argument for `" + params[idx].ps_name + "` of " + what
                    + " is given more than once")
            }
            Option.none => { }
        }
        let slot = stage1_lower_lower_expr(ctx, arg.arg_value)
        stage1_lower_check_slot_expected(ctx, arg.arg_value.pos,
            "argument `" + params[idx].ps_name + "` of " + what,
            params[idx].ps_type, slot)
        slots[idx] = Option.some(value: slot)
        ai += 1
    }
    let mutable pi = 0
    while pi < n {
        when slots[pi] is {
            Option.some(value: _s) => { }
            Option.none => {
                let ps = params[pi]
                when ps.ps_default is {
                    Option.some(value: default_expr) => {
                        let mutable env_items: [(string, Stage1LowerBinding)] = []
                        let mutable k = 0
                        while k < scope_prefix.length() {
                            let (pn, pslot) = scope_prefix[k]
                            env_items.push((pn, Stage1LowerBinding(
                                b_slot: pslot, b_mutable: false, b_boxed: false)))
                            k += 1
                        }
                        k = 0
                        while k < pi {
                            let psj = params[k]
                            when slots[k] is {
                                Option.some(value: sj) => {
                                    env_items.push((psj.ps_name, Stage1LowerBinding(
                                        b_slot: sj, b_mutable: false, b_boxed: false)))
                                }
                                Option.none => { }
                            }
                            k += 1
                        }
                        let saved_scopes = ctx.scopes
                        let mutable new_scopes: [Stage1LowerScope] = [Stage1LowerScope(sc_items: env_items)]
                        ctx.scopes = new_scopes
                        let slot = stage1_lower_lower_expr(ctx, default_expr)
                        ctx.scopes = saved_scopes
                        stage1_lower_check_slot_expected(ctx, default_expr.pos,
                            "default for argument `" + ps.ps_name + "` of " + what,
                            ps.ps_type, slot)
                        slots[pi] = Option.some(value: slot)
                    }
                    Option.none => {
                        stage1_lower_fail(pos, "missing argument `" + ps.ps_name + "` for " + what)
                    }
                }
            }
        }
        pi += 1
    }
    let mutable out: [integer] = []
    i = 0
    while i < n {
        when slots[i] is {
            Option.some(value: s) => { out.push(s) }
            Option.none => { }
        }
        i += 1
    }
    return out
}

function stage1_lower_lower_string_frags(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    frags: [Stage1AstStrFrag]) -> integer {
    let mutable parts: [integer] = []
    let mutable i = 0
    while i < frags.length() {
        when frags[i] is {
            Stage1AstStrFrag.str_lit(text: s) => {
                let d = stage1_lower_new_slot(ctx)
                stage1_lower_emit(ctx, Stage1XirInstr.i_const_string(payload: Stage1XirConstString(
                    dst: d, text: s)))
                parts.push(d)
            }
            Stage1AstStrFrag.str_interp(expr: e) => {
                let s = stage1_lower_lower_expr(ctx, e)
                let d = stage1_lower_new_slot(ctx)
                stage1_lower_emit(ctx, Stage1XirInstr.i_to_string_value(payload: Stage1XirToStringValue(
                    dst: d, src: s)))
                parts.push(d)
            }
        }
        i += 1
    }
    if parts.length() == 0 then {
        let d = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_const_string(payload: Stage1XirConstString(
            dst: d, text: "")))
        return d
    }
    let mutable acc = parts[0]
    i = 1
    while i < parts.length() {
        let d = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_concat_string(payload: Stage1XirConcatString(
            dst: d, left: acc, right: parts[i])))
        acc = d
        i += 1
    }
    return acc
}

// ---------------------------------------------------------------- expression helpers

function stage1_lower_expr_var_name(e: Stage1AstExpr) -> Option<string> {
    when e.desc is {
        Stage1AstExprDesc.e_var(name: n) => { return Option.some(value: n) }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_module_qualified_choice(ctx: Stage1LowerCtx, recv: Stage1AstExpr) -> Option<Stage1LowerModChoice> {
    when recv.desc is {
        Stage1AstExprDesc.e_member(receiver: inner, name: cname) => {
            when inner.desc is {
                Stage1AstExprDesc.e_var(name: mn) => {
                    if maps.contains_key(ctx.imports, mn) and stage1_lower_lookup_none(ctx, mn) then {
                        let m = stage1_lower_map_get_string_or(ctx.imports, mn, "")
                        let sym = stage1_lower_resolve_module_type_symbol(ctx.info, m, cname)
                        when maps.get(ctx.info.choices, sym) is {
                            Option.some(value: ce) => {
                                return Option.some(value: Stage1LowerModChoice(mc_module: m, mc_choice: ce))
                            }
                            Option.none => { }
                        }
                    }
                }
                _ => { }
            }
        }
        _ => { }
    }
    return Option.none
}

function stage1_lower_check_recv_mutable(ctx: Stage1LowerCtx, pos: Stage1AstPos, recv: Stage1AstExpr, name: string) {
    when stage1_lower_root_of_expr(recv) is {
        Option.some(value: root) => {
            when root is {
                Stage1LowerRoot.root_var(name: n) => {
                    when stage1_lower_lookup(ctx, n) is {
                        Option.some(value: b) => {
                            if not b.b_mutable then {
                                stage1_lower_fail(pos,
                                    "method `" + name + "` changes its receiver, but `" + n
                                    + "` is not declared with `let mutable`")
                            }
                        }
                        Option.none => { }
                    }
                }
                Stage1LowerRoot.root_self => {
                    when stage1_lower_lookup(ctx, "self") is {
                        Option.some(value: b) => {
                            if not b.b_mutable then {
                                stage1_lower_fail(pos,
                                    "method changes `self`, but this method is not declared with `mutable self`")
                            }
                        }
                        Option.none => { }
                    }
                }
            }
        }
        Option.none => { }
    }
}

function stage1_lower_variant_field_count_text(n: integer) -> string {
    let mutable plural = "s"
    if n == 1 then {
        plural = ""
    }
    return string(n) + " field" + plural
}

function stage1_lower_lower_closure_call(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    fn_slot: integer,
    args: [Stage1AstCallArg]) -> integer {
    let mutable saw_named = false
    let mutable arg_slots: [Stage1XirClosureArg] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        when a.arg_name is {
            Option.none => {
                if saw_named then {
                    stage1_lower_fail(a.arg_value.pos, "positional arguments must come before named arguments")
                }
                let slot = stage1_lower_lower_expr(ctx, a.arg_value)
                arg_slots.push(Stage1XirClosureArg(arg_name: Option.none, slot: slot))
            }
            Option.some(value: n) => {
                saw_named = true
                let slot = stage1_lower_lower_expr(ctx, a.arg_value)
                arg_slots.push(Stage1XirClosureArg(
                    arg_name: Option.some(value: n), slot: slot))
            }
        }
        i += 1
    }
    let d = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_call_closure(payload: Stage1XirCallClosure(
        dst: d, fn: fn_slot, args: arg_slots)))
    stage1_lower_emit_check_throw(ctx)
    return d
}

function stage1_lower_bind_binding(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    is_mutable: boolean,
    ann: Option<Stage1AstTyp>,
    binding: Stage1AstBinding,
    value_slot: integer) {
    when binding is {
        Stage1AstBinding.b_name(name: n) => {
            let boxed = is_mutable and ctx.box_mutable_locals
            let slot = stage1_lower_declare_new(ctx, pos, n, is_mutable, boxed)
            let mutable handled_ann = false
            when ann is {
                Option.some(value: t) => {
                    if not stage1_lower_typ_is_infer(t) then {
                        handled_ann = true
                        let norm = stage1_lower_normalize_qualified_type(
                            ctx.info, ctx.imports, ctx.module_name, pos, t)
                        stage1_lower_check_slot_expected(ctx, pos,
                            "binding `" + n + "`", norm, value_slot)
                        if boxed then {
                            stage1_lower_emit(ctx, Stage1XirInstr.i_box_new(payload: Stage1XirBoxNew(
                                dst: slot, init: value_slot)))
                        } else {
                            stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                                dst: slot, src: value_slot)))
                            maps.set(ctx.slot_types, slot, norm)
                            maps.set(ctx.slot_declared, slot, norm)
                        }
                    }
                }
                Option.none => { }
            }
            if not handled_ann then {
                if boxed then {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_box_new(payload: Stage1XirBoxNew(
                        dst: slot, init: value_slot)))
                } else {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                        dst: slot, src: value_slot)))
                }
            }
        }
        Stage1AstBinding.b_wild => { }
        Stage1AstBinding.b_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                let t = stage1_lower_new_slot(ctx)
                stage1_lower_emit(ctx, Stage1XirInstr.i_tuple_get(payload: Stage1XirTupleGet(
                    dst: t, obj: value_slot, index: i)))
                stage1_lower_bind_binding(ctx, pos, is_mutable, Option.none, items[i], t)
                i += 1
            }
        }
    }
}

function stage1_lower_lower_function_ref(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    fd: Stage1AstFuncDecl) -> integer {
    let mutable i = 0
    while i < fd.fparams.length() {
        when fd.fparams[i].pdefault is {
            Option.some(value: _d) => {
                stage1_lower_fail(pos,
                    "function `" + name + "` has default parameters and cannot be used as a function value yet")
            }
            Option.none => { }
        }
        i += 1
    }
    if stage1_lower_string_contains_char(name, '#') then {
        stage1_lower_fail(pos, "record methods cannot be used as first-class function values yet")
    }
    let d = stage1_lower_new_slot(ctx)
    let mutable captures: [integer] = []
    stage1_lower_emit(ctx, Stage1XirInstr.i_make_closure(payload: Stage1XirMakeClosure(
        dst: d, name: name, captures: captures)))
    let mutable ret: Stage1AstTyp = Stage1AstTyp.basic(name: "unit")
    when fd.fret is {
        Option.some(value: t) => { ret = t }
        Option.none => { }
    }
    let arg_types = stage1_lower_param_types(fd.fparams)
    let ty = Stage1AstTyp.func_of(args: arg_types, ret: ret)
    stage1_lower_set_slot_type(ctx, d, ty)
    maps.set(ctx.slot_declared, d, ty)
    return d
}

function stage1_lower_param_types(params: [Stage1AstParam]) -> [Stage1AstTyp] {
    let mutable out: [Stage1AstTyp] = []
    let mutable i = 0
    while i < params.length() {
        out.push(params[i].ptype)
        i += 1
    }
    return out
}

function stage1_lower_concat_params(a: [Stage1AstParam], b: [Stage1AstParam]) -> [Stage1AstParam] {
    let mutable out: [Stage1AstParam] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    i = 0
    while i < b.length() {
        out.push(b[i])
        i += 1
    }
    return out
}

function stage1_lower_lower_anon_func(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    fd: Stage1AstFuncDecl) -> integer {
    let mutable i = 0
    while i < fd.fparams.length() {
        if fd.fparams[i].pself then {
            stage1_lower_fail(pos,
                "an anonymous function cannot declare `self`; declare it as a method on a record instead")
        }
        i += 1
    }
    i = 0
    while i < fd.fparams.length() {
        when fd.fparams[i].pdefault is {
            Option.some(value: _d) => {
                stage1_lower_fail(pos,
                    "anonymous functions with default parameter values are not supported yet; pass every argument explicitly")
            }
            Option.none => { }
        }
        i += 1
    }
    let free = stage1_lower_free_vars_func(fd)
    let mutable captured_names: [string] = []
    let mutable captured_bindings: [Stage1LowerBinding] = []
    i = 0
    while i < free.length() {
        when stage1_lower_lookup(ctx, free[i]) is {
            Option.some(value: b) => {
                captured_names.push(free[i])
                captured_bindings.push(b)
            }
            Option.none => { }
        }
        i += 1
    }
    let mutable hidden_params: [Stage1AstParam] = []
    let mutable capture_boxed: [boolean] = []
    i = 0
    while i < captured_names.length() {
        let b = captured_bindings[i]
        let mutable ptype = Stage1AstTyp.infer
        if not b.b_boxed then {
            when stage1_lower_slot_type(ctx, b.b_slot) is {
                Option.some(value: t) => { ptype = t }
                Option.none => { }
            }
        }
        hidden_params.push(Stage1AstParam(
            pname: captured_names[i],
            ptype: ptype,
            pdefault: Option.none,
            pmutable: b.b_mutable,
            pself: false,
            ppos: pos))
        capture_boxed.push(b.b_boxed)
        i += 1
    }
    let mutable capture_slots: [integer] = []
    i = 0
    while i < captured_names.length() {
        let b = captured_bindings[i]
        if b.b_boxed then {
            capture_slots.push(b.b_slot)
        } else {
            let var_expr = Stage1AstExpr(
                desc: Stage1AstExprDesc.e_var(name: captured_names[i]),
                pos: pos)
            capture_slots.push(stage1_lower_lower_expr(ctx, var_expr))
        }
        i += 1
    }
    let n = ctx.info.lambda_counter
    ctx.info.lambda_counter = n + 1
    let lname = "$anon_" + string(n)
    let lifted = Stage1AstFuncDecl(
        fname: lname,
        ftype_params: fd.ftype_params,
        fparams: stage1_lower_concat_params(hidden_params, fd.fparams),
        fret: fd.fret,
        fbody: fd.fbody,
        fmethod: fd.fmethod,
        fexport: fd.fexport,
        fnaked: fd.fnaked,
        fpos: fd.fpos,
        fmodule: ctx.module_name)
    ctx.info.extra_functions.push(Stage1LowerExtraFunc(
        ex_fd: lifted,
        ex_capture_count: hidden_params.length(),
        ex_capture_boxed: capture_boxed))
    let d = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_make_closure(payload: Stage1XirMakeClosure(
        dst: d, name: lname, captures: capture_slots)))
    let mutable ret: Stage1AstTyp = Stage1AstTyp.basic(name: "unit")
    when fd.fret is {
        Option.some(value: t) => { ret = t }
        Option.none => { }
    }
    let ty = Stage1AstTyp.func_of(args: stage1_lower_param_types(fd.fparams), ret: ret)
    stage1_lower_set_slot_type(ctx, d, ty)
    maps.set(ctx.slot_declared, d, ty)
    return d
}

// ---------------------------------------------------------------- expression lowering

function stage1_lower_lower_inline_asm(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    ia: Stage1AstInlineAsm) -> integer {
    if ia.ia_naked and not ctx.in_naked then {
        stage1_lower_fail(ia.ia_pos, "`naked_asm` can only be used inside a `naked function`")
    }
    if (ia.ia_outputs.length() != 0 or ia.ia_inputs.length() != 0 or ia.ia_clobbers.length() != 0) and ctx.in_naked then {
        stage1_lower_fail(ia.ia_pos, "asm in a naked function cannot have operands or clobbers")
    }
    let mutable outs: [Stage1XirAsmOperand] = []
    let mutable i = 0
    while i < ia.ia_outputs.length() {
        let op = ia.ia_outputs[i]
        let c = stage1_lower_trim_asm_string(op.ao_constraint)
        if c == "" then {
            stage1_lower_fail(op.ao_pos, "an asm output constraint cannot be empty")
        }
        if c[0] != '=' and c[0] != '+' then {
            stage1_lower_fail(op.ao_pos, "an asm output constraint must start with `=` or `+`")
        }
        when stage1_lower_expr_var_name(op.ao_expr) is {
            Option.none => {
                stage1_lower_fail(op.ao_pos, "an inline asm output must be a mutable variable")
            }
            Option.some(value: name) => {
                when stage1_lower_lookup(ctx, name) is {
                    Option.some(value: b) => {
                        if not b.b_mutable then {
                            stage1_lower_fail(op.ao_pos,
                                "inline asm output `" + name + "` must be declared with `let mutable`")
                        }
                        if b.b_boxed then {
                            stage1_lower_fail(op.ao_pos,
                                "inline asm output cannot target a captured mutable variable")
                        }
                        outs.push(Stage1XirAsmOperand(operand: c, slot: b.b_slot))
                    }
                    Option.none => {
                        stage1_lower_fail(op.ao_pos,
                            "unknown inline asm output variable `" + name + "`")
                    }
                }
            }
        }
        i += 1
    }
    let mutable ins: [Stage1XirAsmOperand] = []
    i = 0
    while i < ia.ia_inputs.length() {
        let op = ia.ia_inputs[i]
        let c = stage1_lower_trim_asm_string(op.ao_constraint)
        if c == "" then {
            stage1_lower_fail(op.ao_pos, "an asm input constraint cannot be empty")
        }
        let slot = stage1_lower_lower_expr(ctx, op.ao_expr)
        let mutable bad_type = false
        when stage1_lower_slot_type(ctx, slot) is {
            Option.some(value: st) => {
                when st is {
                    Stage1AstTyp.basic(name: bn) => {
                        if bn != "integer" and bn != "float" and bn != "boolean" and bn != "character" then {
                            bad_type = true
                        }
                    }
                    _ => { bad_type = true }
                }
            }
            Option.none => { }
        }
        if bad_type then {
            stage1_lower_fail(op.ao_pos,
                "an inline asm operand must be an integer, float, boolean, or character")
        }
        ins.push(Stage1XirAsmOperand(operand: c, slot: slot))
        i += 1
    }
    let mutable clobbers: [string] = []
    i = 0
    while i < ia.ia_clobbers.length() {
        let t = stage1_lower_trim_asm_string(ia.ia_clobbers[i])
        if t == "" then {
            stage1_lower_fail(ia.ia_pos, "an asm clobber cannot be empty")
        }
        clobbers.push(t)
        i += 1
    }
    let d = stage1_lower_new_slot(ctx)
    stage1_lower_set_slot_type(ctx, d, stage1_lower_typ_basic("unit"))
    stage1_lower_emit(ctx, Stage1XirInstr.i_inline_asm(payload: Stage1XirInlineAsm(
        dst: d,
        template: ia.ia_template,
        outputs: outs,
        inputs: ins,
        clobbers: clobbers)))
    return d
}

function stage1_lower_lower_expr(mutable ctx: Stage1LowerCtx, e: Stage1AstExpr) -> integer {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => {
            when lit is {
                Stage1AstLiteral.int_lit(value: n) => {
                    let d = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                        dst: d, value: n)))
                    return d
                }
                Stage1AstLiteral.float_lit(value: f) => {
                    let d = stage1_lower_new_slot(ctx)
                    let bits = math.to_bits(f)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(
                        dst: d, bits: bits)))
                    return d
                }
                Stage1AstLiteral.bool_lit(value: b) => {
                    let d = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(
                        dst: d, value: b)))
                    return d
                }
                Stage1AstLiteral.char_lit(value: c) => {
                    let d = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(
                        dst: d, value: c)))
                    return d
                }
                Stage1AstLiteral.string_lit(fragments: frags) => {
                    return stage1_lower_lower_string_frags(ctx, e.pos, frags)
                }
                Stage1AstLiteral.raw_string_lit(value: s) => {
                    let d = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_string(payload: Stage1XirConstString(
                        dst: d, text: s)))
                    return d
                }
                Stage1AstLiteral.none_lit => {
                    let d = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_none(dst: d))
                    return d
                }
            }
        }
        Stage1AstExprDesc.e_unit => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_unit(dst: d))
            return d
        }
        Stage1AstExprDesc.e_var(name: name) => {
            when stage1_lower_lookup(ctx, name) is {
                Option.some(value: b) => {
                    if b.b_boxed then {
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_box_get(payload: Stage1XirBoxGet(
                            dst: d, box: b.b_slot)))
                        return d
                    }
                    return b.b_slot
                }
                Option.none => {
                    if maps.contains_key(ctx.info.constants, name) then {
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(
                            dst: d, name: name)))
                        return d
                    }
                    when maps.get(ctx.info.funcs, name) is {
                        Option.some(value: fd) => {
                            return stage1_lower_lower_function_ref(ctx, e.pos, name, fd)
                        }
                        Option.none => {
                            stage1_lower_fail(e.pos, "unknown name `" + name + "`")
                        }
                    }
                }
            }
        }
        Stage1AstExprDesc.e_self => {
            when stage1_lower_lookup(ctx, "self") is {
                Option.some(value: b) => {
                    if b.b_boxed then {
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_box_get(payload: Stage1XirBoxGet(
                            dst: d, box: b.b_slot)))
                        return d
                    }
                    return b.b_slot
                }
                Option.none => {
                    stage1_lower_fail(e.pos, "`self` can only be used inside a method")
                }
            }
        }
        Stage1AstExprDesc.e_unary(op: op, operand: a) => {
            let sa = stage1_lower_lower_expr(ctx, a)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_unary(payload: Stage1XirUnary(
                dst: d, op: op, src: sa)))
            return d
        }
        Stage1AstExprDesc.e_binary(op: op, left: a, right: b) => {
            if op == "and" or op == "or" then {
                let d = stage1_lower_new_slot(ctx)
                let end_lbl = stage1_lower_fresh_label(ctx)
                let mutable init_bool = false
                if op == "or" then {
                    init_bool = true
                }
                stage1_lower_emit(ctx, Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(
                    dst: d, value: init_bool)))
                let sa = stage1_lower_lower_expr(ctx, a)
                if op == "and" then {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                        src: sa, label: end_lbl)))
                } else {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(
                        src: sa, label: end_lbl)))
                }
                let sb = stage1_lower_lower_expr(ctx, b)
                stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                    dst: d, src: sb)))
                stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
                return d
            }
            let sa = stage1_lower_lower_expr(ctx, a)
            let sb = stage1_lower_lower_expr(ctx, b)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                dst: d, op: op, left: sa, right: sb)))
            return d
        }
        Stage1AstExprDesc.e_range(start: a, stop: b, inclusive: inclusive) => {
            let sa = stage1_lower_lower_expr(ctx, a)
            let sb = stage1_lower_lower_expr(ctx, b)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_make_range(payload: Stage1XirMakeRange(
                dst: d, start: sa, stop: sb, inclusive: inclusive)))
            return d
        }
        Stage1AstExprDesc.e_is(value: a, ty: ty) => {
            let sa = stage1_lower_lower_expr(ctx, a)
            return stage1_lower_emit_type_test(ctx, sa, ty, e.pos)
        }
        Stage1AstExprDesc.e_as(value: a, ty: ty) => {
            let sa = stage1_lower_lower_expr(ctx, a)
            when ty is {
                Stage1AstTyp.union_of(items: _items) => {
                    stage1_lower_fail(e.pos, "`as` needs a single target type, not a union")
                }
                _ => { }
            }
            let tt = stage1_lower_typetest_of_type(ctx, e.pos, ty)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_as_type(payload: Stage1XirAsType(
                dst: d, src: sa, ty: tt)))
            return d
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            let callee_var = stage1_lower_expr_var_name(callee)
            when callee_var is {
                Option.some(value: name) => {
                    if maps.contains_key(ctx.info.funcs, name) then {
                        let mutable fd_opt: Option<Stage1AstFuncDecl> = Option.none
                        when maps.get(ctx.info.funcs, name) is {
                            Option.some(value: fd) => { fd_opt = Option.some(value: fd) }
                            Option.none => { }
                        }
                        let mutable fd = Stage1AstFuncDecl(
                            fname: "", ftype_params: [], fparams: [],
                            fret: Option.none, fbody: [], fmethod: false,
                            fexport: false, fnaked: false,
                            fpos: e.pos, fmodule: Option.none)
                        when fd_opt is {
                            Option.some(value: fdv) => { fd = fdv }
                            Option.none => { }
                        }
                        let params = stage1_lower_params_of_ast(fd.fparams)
                        let mutable empty_prefix: [(string, integer)] = []
                        let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                            "function `" + name + "`", empty_prefix, params, args)
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_call(payload: Stage1XirCall(
                            dst: d, name: name, args: slots)))
                        stage1_lower_emit_check_throw(ctx)
                        return d
                    }
                    if maps.contains_key(ctx.info.records, name) then {
                        let mutable re_opt: Option<Stage1LowerRecordEntry> = Option.none
                        when maps.get(ctx.info.records, name) is {
                            Option.some(value: re) => { re_opt = Option.some(value: re) }
                            Option.none => { }
                        }
                        let mutable re = Stage1LowerRecordEntry(
                            re_name: name, re_id: 0, re_fields: [], re_methods: {})
                        when re_opt is {
                            Option.some(value: rev) => { re = rev }
                            Option.none => { }
                        }
                        let params = stage1_lower_field_params(re.re_fields)
                        let mutable empty_prefix: [(string, integer)] = []
                        let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                            "record `" + name + "`", empty_prefix, params, args)
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_record_new(payload: Stage1XirRecordNew(
                            dst: d, record_id: re.re_id, fields: slots)))
                        return d
                    }
                    if name == "Channel" then {
                        if args.length() != 0 then {
                            stage1_lower_fail(e.pos,
                                "Channel creation takes no arguments; write `Channel<type>()` or `Channel()`")
                        }
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_channel_new(dst: d))
                        stage1_lower_set_slot_type(ctx, d, Stage1AstTyp.channel_of(
                            elem: Stage1AstTyp.infer, direction: Option.none))
                        return d
                    }
                    if stage1_lower_is_builtin_name(name) then {
                        return stage1_lower_lower_builtin(ctx, e.pos, name, args)
                    }
                    if maps.contains_key(ctx.info.choices, name) then {
                        stage1_lower_fail(e.pos,
                            "`" + name + "` is a choice type; construct a variant with `" + name + ".variant(...)`")
                    }
                    if (not stage1_lower_lookup_none(ctx, name)) or maps.contains_key(ctx.info.constants, name) then {
                        let fn_slot = stage1_lower_lower_expr(ctx, callee)
                        return stage1_lower_lower_closure_call(ctx, e.pos, fn_slot, args)
                    }
                    stage1_lower_fail(e.pos, "unknown function or type `" + name + "`")
                }
                Option.none => { }
            }
            let fn_slot = stage1_lower_lower_expr(ctx, callee)
            return stage1_lower_lower_closure_call(ctx, e.pos, fn_slot, args)
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: name, args: args) => {
            let mq = stage1_lower_module_qualified_choice(ctx, recv)
            when mq is {
                Option.some(value: mc) => {
                    let ce = mc.mc_choice
                    stage1_lower_check_ctx_type_symbol_visible(ctx, mc.mc_module, ce.ce_name, e.pos)
                    when maps.get(ce.ce_variants, name) is {
                        Option.none => {
                            stage1_lower_fail(e.pos,
                                "choice `" + ce.ce_name + "` has no variant named `" + name + "`")
                        }
                        Option.some(value: cv) => {
                            let params = stage1_lower_field_params(cv.cv_fields)
                            let mutable empty_prefix: [(string, integer)] = []
                            let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                                "variant `" + ce.ce_name + "." + name + "`", empty_prefix, params, args)
                            let d = stage1_lower_new_slot(ctx)
                            stage1_lower_emit(ctx, Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
                                dst: d, choice_id: ce.ce_id, variant_id: cv.cv_id, fields: slots)))
                            return d
                        }
                    }
                }
                Option.none => { }
            }
            let recv_var = stage1_lower_expr_var_name(recv)
            when recv_var is {
                Option.some(value: tname) => {
                    if maps.contains_key(ctx.info.choices, tname) then {
                        let mutable ce_opt: Option<Stage1LowerChoiceEntry> = Option.none
                        when maps.get(ctx.info.choices, tname) is {
                            Option.some(value: ce) => { ce_opt = Option.some(value: ce) }
                            Option.none => { }
                        }
                        let mutable ce = Stage1LowerChoiceEntry(
                            ce_name: tname, ce_id: 0, ce_variants: {}, ce_list: [])
                        when ce_opt is {
                            Option.some(value: cev) => { ce = cev }
                            Option.none => { }
                        }
                        when maps.get(ce.ce_variants, name) is {
                            Option.none => {
                                stage1_lower_fail(e.pos,
                                    "choice `" + tname + "` has no variant named `" + name + "`")
                            }
                            Option.some(value: cv) => {
                                let params = stage1_lower_field_params(cv.cv_fields)
                                let mutable empty_prefix: [(string, integer)] = []
                                let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                                    "variant `" + tname + "." + name + "`", empty_prefix, params, args)
                                let d = stage1_lower_new_slot(ctx)
                                stage1_lower_emit(ctx, Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
                                    dst: d, choice_id: ce.ce_id, variant_id: cv.cv_id, fields: slots)))
                                return d
                            }
                        }
                    }
                    if maps.contains_key(ctx.imports, tname) and stage1_lower_lookup_none(ctx, tname) then {
                        let module_name = stage1_lower_map_get_string_or(ctx.imports, tname, "")
                        when stage1_lower_find_module_function(ctx.info, module_name, name) is {
                            Option.some(value: fname) => {
                                stage1_lower_check_ctx_symbol_visible(ctx, module_name, fname, e.pos)
                                let mutable fd_opt: Option<Stage1AstFuncDecl> = Option.none
                                when maps.get(ctx.info.funcs, fname) is {
                                    Option.some(value: fd) => { fd_opt = Option.some(value: fd) }
                                    Option.none => { }
                                }
                                let mutable fd = Stage1AstFuncDecl(
                                    fname: "", ftype_params: [], fparams: [],
                                    fret: Option.none, fbody: [], fmethod: false,
                                    fexport: false, fnaked: false,
                                    fpos: e.pos, fmodule: Option.none)
                                when fd_opt is {
                                    Option.some(value: fdv) => { fd = fdv }
                                    Option.none => { }
                                }
                                let params = stage1_lower_params_of_ast(fd.fparams)
                                let mutable empty_prefix: [(string, integer)] = []
                                let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                                    "function `" + fname + "`", empty_prefix, params, args)
                                let d = stage1_lower_new_slot(ctx)
                                stage1_lower_emit(ctx, Stage1XirInstr.i_call(payload: Stage1XirCall(
                                    dst: d, name: fname, args: slots)))
                                stage1_lower_emit_check_throw(ctx)
                                return d
                            }
                            Option.none => {
                                let rec_sym = stage1_lower_resolve_module_type_symbol(ctx.info, module_name, name)
                                when maps.get(ctx.info.records, rec_sym) is {
                                    Option.some(value: re) => {
                                        stage1_lower_check_ctx_type_symbol_visible(ctx, module_name, rec_sym, e.pos)
                                        let params = stage1_lower_field_params(re.re_fields)
                                        let mutable empty_prefix: [(string, integer)] = []
                                        let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                                            "record `" + name + "`", empty_prefix, params, args)
                                        let d = stage1_lower_new_slot(ctx)
                                        stage1_lower_emit(ctx, Stage1XirInstr.i_record_new(payload: Stage1XirRecordNew(
                                            dst: d, record_id: re.re_id, fields: slots)))
                                        return d
                                    }
                                    Option.none => {
                                        stage1_lower_fail(e.pos,
                                            "module `" + module_name + "` has no function named `" + name + "`")
                                    }
                                }
                            }
                        }
                    }
                }
                Option.none => { }
            }
            let recv_slot = stage1_lower_lower_expr(ctx, recv)
            let mutable channel_result: Option<integer> = Option.none
            if name == "send" then {
                when stage1_lower_channel_type_of_slot(ctx, recv_slot) is {
                    Option.some(value: cty) => {
                        if args.length() != 1 then {
                            stage1_lower_fail(e.pos,
                                "channel `.send(value)` expects exactly one value argument")
                        }
                        when cty is {
                            Stage1AstTyp.channel_of(elem: elem, direction: dir) => {
                                when dir is {
                                    Option.some(value: d) => {
                                        if d == "receive" then {
                                            stage1_lower_fail(e.pos,
                                                "cannot send on a receive-only `Channel<receive: T>`")
                                        }
                                    }
                                    Option.none => { }
                                }
                                let arg = args[0]
                                when arg.arg_name is {
                                    Option.some(value: _n) => {
                                        stage1_lower_fail(arg.arg_value.pos,
                                            "channel `.send(value)` takes a positional argument")
                                    }
                                    Option.none => { }
                                }
                                let v = stage1_lower_lower_expr(ctx, arg.arg_value)
                                if not stage1_lower_typ_is_infer(elem) then {
                                    when stage1_lower_slot_type(ctx, v) is {
                                        Option.some(value: actual) => {
                                            stage1_lower_check_basic_types(e.pos, "channel send", elem, actual)
                                        }
                                        Option.none => { }
                                    }
                                }
                                stage1_lower_emit(ctx, Stage1XirInstr.i_channel_send(payload: Stage1XirChannelSend(
                                    channel: recv_slot, value: v)))
                                let d = stage1_lower_new_slot(ctx)
                                stage1_lower_emit(ctx, Stage1XirInstr.i_const_unit(dst: d))
                                channel_result = Option.some(value: d)
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
            } else if name == "receive" then {
                when stage1_lower_channel_type_of_slot(ctx, recv_slot) is {
                    Option.some(value: cty) => {
                        if args.length() != 0 then {
                            stage1_lower_fail(e.pos, "channel `.receive()` takes no arguments")
                        }
                        when cty is {
                            Stage1AstTyp.channel_of(elem: elem, direction: dir) => {
                                when dir is {
                                    Option.some(value: d) => {
                                        if d == "send" then {
                                            stage1_lower_fail(e.pos,
                                                "cannot receive from a send-only `Channel<send: T>`")
                                        }
                                    }
                                    Option.none => { }
                                }
                                let d = stage1_lower_new_slot(ctx)
                                stage1_lower_emit(ctx, Stage1XirInstr.i_channel_receive(payload: Stage1XirChannelReceive(
                                    dst: d, channel: recv_slot)))
                                if not stage1_lower_typ_is_infer(elem) then {
                                    stage1_lower_set_slot_type(ctx, d, elem)
                                }
                                channel_result = Option.some(value: d)
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
            }
            when channel_result is {
                Option.some(value: d) => { return d }
                Option.none => { }
            }
            if stage1_lower_is_mutating_method(name) then {
                stage1_lower_check_recv_mutable(ctx, e.pos, recv, name)
            }
            let mutable record_recv: Option<Stage1LowerRecordEntry> = Option.none
            when stage1_lower_slot_type(ctx, recv_slot) is {
                Option.some(value: ty) => {
                    record_recv = stage1_lower_resolve_record_ty(ctx.info, [], ty)
                }
                Option.none => { }
            }
            let mutable method_result: Option<integer> = Option.none
            when record_recv is {
                Option.some(value: re) => {
                    when maps.get(re.re_methods, name) is {
                        Option.some(value: mfd) => {
                            let mutable has_self = false
                            let mutable mutable_self = false
                            let mutable pi = 0
                            while pi < mfd.fparams.length() {
                                let p = mfd.fparams[pi]
                                if p.pself then {
                                    has_self = true
                                    if p.pmutable then {
                                        mutable_self = true
                                    }
                                }
                                pi += 1
                            }
                            if mutable_self then {
                                stage1_lower_check_recv_mutable(ctx, e.pos, recv, name)
                            }
                            let mutable non_self: [Stage1AstParam] = []
                            pi = 0
                            while pi < mfd.fparams.length() {
                                if not mfd.fparams[pi].pself then {
                                    non_self.push(mfd.fparams[pi])
                                }
                                pi += 1
                            }
                            let params = stage1_lower_params_of_ast(non_self)
                            let mutable scope_prefix: [(string, integer)] = []
                            if has_self then {
                                scope_prefix.push(("self", recv_slot))
                            }
                            let resolved = stage1_lower_resolve_call_args(ctx, e.pos,
                                "method `" + name + "` of record `" + re.re_name + "`",
                                scope_prefix, params, args)
                            let mutable full_slots: [integer] = []
                            let mutable ri = 0
                            pi = 0
                            while pi < mfd.fparams.length() {
                                let p = mfd.fparams[pi]
                                if p.pself then {
                                    full_slots.push(recv_slot)
                                } else {
                                    if ri >= resolved.length() then {
                                        stage1_lower_fail(e.pos, "internal: missing method argument slot")
                                    }
                                    full_slots.push(resolved[ri])
                                    ri += 1
                                }
                                pi += 1
                            }
                            let d = stage1_lower_new_slot(ctx)
                            stage1_lower_emit(ctx, Stage1XirInstr.i_call(payload: Stage1XirCall(
                                dst: d, name: mfd.fname, args: full_slots)))
                            stage1_lower_emit_check_throw(ctx)
                            method_result = Option.some(value: d)
                        }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
            when method_result is {
                Option.some(value: d) => { return d }
                Option.none => { }
            }
            let slots = stage1_lower_lower_args_builtin(ctx, e.pos, "." + name, args)
            let d = stage1_lower_new_slot(ctx)
            let mutable handled_built = false
            when stage1_lower_slot_type(ctx, recv_slot) is {
                Option.some(value: rt) => {
                    if stage1_lower_typ_is_list_or_array(rt) and name == "length" and slots.length() == 0 then {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_typed_list_length(payload: Stage1XirTypedListLength(
                            dst: d, obj: recv_slot)))
                        handled_built = true
                    } else if stage1_lower_typ_is_builder(rt) and name == "clear" and slots.length() == 0 then {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_typed_builder_clear(payload: Stage1XirTypedBuilderClear(
                            dst: d, obj: recv_slot)))
                        handled_built = true
                    } else if stage1_lower_typ_is_builder(rt) and name == "append_char" and slots.length() == 1 then {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_typed_builder_append_char(payload: Stage1XirTypedBuilderAppendChar(
                            dst: d, obj: recv_slot, value: slots[0])))
                        handled_built = true
                    } else if stage1_lower_typ_is_builder(rt) and name == "to_string" and slots.length() == 0 then {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_typed_builder_to_string(payload: Stage1XirTypedBuilderToString(
                            dst: d, obj: recv_slot)))
                        handled_built = true
                    }
                }
                Option.none => { }
            }
            if not handled_built then {
                stage1_lower_emit(ctx, Stage1XirInstr.i_method_call(payload: Stage1XirMethodCall(
                    dst: d, receiver: recv_slot, name: name, args: slots)))
            }
            return d
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: name) => {
            let mq = stage1_lower_module_qualified_choice(ctx, recv)
            when mq is {
                Option.some(value: mc) => {
                    let ce = mc.mc_choice
                    stage1_lower_check_ctx_type_symbol_visible(ctx, mc.mc_module, ce.ce_name, e.pos)
                    when maps.get(ce.ce_variants, name) is {
                        Option.none => {
                            stage1_lower_fail(e.pos,
                                "choice `" + ce.ce_name + "` has no variant named `" + name + "`")
                        }
                        Option.some(value: cv) => {
                            if cv.cv_fields.length() != 0 then {
                                stage1_lower_fail(e.pos,
                                    "variant `" + ce.ce_name + "." + name + "` needs "
                                    + stage1_lower_variant_field_count_text(cv.cv_fields.length())
                                    + "; construct it with `" + ce.ce_name + "." + name + "(...)`")
                            }
                            let d = stage1_lower_new_slot(ctx)
                            let mutable empty_fields: [integer] = []
                            stage1_lower_emit(ctx, Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
                                dst: d, choice_id: ce.ce_id, variant_id: cv.cv_id, fields: empty_fields)))
                            return d
                        }
                    }
                }
                Option.none => { }
            }
            let recv_var = stage1_lower_expr_var_name(recv)
            when recv_var is {
                Option.some(value: tname) => {
                    if maps.contains_key(ctx.info.choices, tname) then {
                        let mutable ce_opt: Option<Stage1LowerChoiceEntry> = Option.none
                        when maps.get(ctx.info.choices, tname) is {
                            Option.some(value: ce) => { ce_opt = Option.some(value: ce) }
                            Option.none => { }
                        }
                        let mutable ce = Stage1LowerChoiceEntry(
                            ce_name: tname, ce_id: 0, ce_variants: {}, ce_list: [])
                        when ce_opt is {
                            Option.some(value: cev) => { ce = cev }
                            Option.none => { }
                        }
                        when maps.get(ce.ce_variants, name) is {
                            Option.none => {
                                stage1_lower_fail(e.pos,
                                    "choice `" + tname + "` has no variant named `" + name + "`")
                            }
                            Option.some(value: cv) => {
                                if cv.cv_fields.length() != 0 then {
                                    stage1_lower_fail(e.pos,
                                        "variant `" + tname + "." + name + "` needs "
                                        + stage1_lower_variant_field_count_text(cv.cv_fields.length())
                                        + "; construct it with `" + tname + "." + name + "(...)`")
                                }
                                let d = stage1_lower_new_slot(ctx)
                                let mutable empty_fields: [integer] = []
                                stage1_lower_emit(ctx, Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
                                    dst: d, choice_id: ce.ce_id, variant_id: cv.cv_id, fields: empty_fields)))
                                return d
                            }
                        }
                    }
                    if maps.contains_key(ctx.imports, tname) and stage1_lower_lookup_none(ctx, tname) then {
                        let module_name = stage1_lower_map_get_string_or(ctx.imports, tname, "")
                        let upper_const = stage1_lower_ascii_uppercase(module_name) + "_" + name
                        if maps.contains_key(ctx.info.constants, upper_const) then {
                            stage1_lower_check_ctx_symbol_visible(ctx, module_name, upper_const, e.pos)
                            let d = stage1_lower_new_slot(ctx)
                            stage1_lower_emit(ctx, Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(
                                dst: d, name: upper_const)))
                            return d
                        }
                        let mutable handled_nested = false
                        when recv.desc is {
                            Stage1AstExprDesc.e_member(receiver: inner2, name: choice_name) => {
                                handled_nested = true
                                let sym = stage1_lower_resolve_module_type_symbol(ctx.info, module_name, choice_name)
                                when maps.get(ctx.info.choices, sym) is {
                                    Option.some(value: ce) => {
                                        stage1_lower_check_ctx_type_symbol_visible(ctx, module_name, sym, e.pos)
                                        let mutable variant_ok = false
                                        let mutable cv_opt: Option<Stage1LowerChoiceVariant> = Option.none
                                        when maps.get(ce.ce_variants, name) is {
                                            Option.some(value: cv) => {
                                                if cv.cv_fields.length() == 0 then {
                                                    cv_opt = Option.some(value: cv)
                                                }
                                            }
                                            Option.none => { }
                                        }
                                        when cv_opt is {
                                            Option.some(value: cv) => {
                                                let d = stage1_lower_new_slot(ctx)
                                                let mutable empty_fields: [integer] = []
                                                stage1_lower_emit(ctx, Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
                                                    dst: d, choice_id: ce.ce_id, variant_id: cv.cv_id, fields: empty_fields)))
                                                return d
                                            }
                                            Option.none => {
                                                stage1_lower_fail(e.pos,
                                                    "module `" + module_name + "` has no symbol named `"
                                                    + choice_name + "." + name + "`")
                                            }
                                        }
                                    }
                                    Option.none => {
                                        when stage1_lower_find_module_constant(ctx.info, module_name, name) is {
                                            Option.some(value: cname) => {
                                                stage1_lower_check_ctx_symbol_visible(ctx, module_name, cname, e.pos)
                                                let d = stage1_lower_new_slot(ctx)
                                                stage1_lower_emit(ctx, Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(
                                                    dst: d, name: cname)))
                                                return d
                                            }
                                            Option.none => {
                                                stage1_lower_fail(e.pos,
                                                    "module `" + module_name + "` has no constant named `" + name + "`")
                                            }
                                        }
                                    }
                                }
                            }
                            _ => { }
                        }
                        if not handled_nested then {
                            when stage1_lower_find_module_constant(ctx.info, module_name, name) is {
                                Option.some(value: cname) => {
                                    stage1_lower_check_ctx_symbol_visible(ctx, module_name, cname, e.pos)
                                    let d = stage1_lower_new_slot(ctx)
                                    stage1_lower_emit(ctx, Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(
                                        dst: d, name: cname)))
                                    return d
                                }
                                Option.none => {
                                    stage1_lower_fail(e.pos,
                                        "module `" + module_name + "` has no constant named `" + name + "`")
                                }
                            }
                        }
                    }
                }
                Option.none => { }
            }
            let s = stage1_lower_lower_expr(ctx, recv)
            let d = stage1_lower_new_slot(ctx)
            let mutable is_typed_field = false
            let mutable fi = Stage1LowerFieldInfo(
                fi_record_id: 0, fi_index: 0, fi_type: Stage1AstTyp.infer)
            when stage1_lower_slot_type(ctx, s) is {
                Option.some(value: ty) => {
                    when stage1_lower_record_field_info(ctx.info, ty, name) is {
                        Option.some(value: info) => {
                            fi = info
                            is_typed_field = true
                        }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
            if is_typed_field then {
                stage1_lower_emit(ctx, Stage1XirInstr.i_typed_field_get(payload: Stage1XirTypedFieldGet(
                    dst: d, obj: s, name: name, record_id: fi.fi_record_id, index: fi.fi_index)))
            } else {
                stage1_lower_emit(ctx, Stage1XirInstr.i_member_get(payload: Stage1XirMemberGet(
                    dst: d, obj: s, name: name)))
            }
            return d
        }
        Stage1AstExprDesc.e_index(target: target, index: index) => {
            let st = stage1_lower_lower_expr(ctx, target)
            let si = stage1_lower_lower_expr(ctx, index)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit_index_get(ctx, d, st, si)
            return d
        }
        Stage1AstExprDesc.e_slice(target: target, start_kind: start_kind, stop_kind: stop_kind) => {
            let st = stage1_lower_lower_expr(ctx, target)
            let mutable sstart = Stage1XirSliceStart.start_none
            when start_kind is {
                Stage1AstSliceStart.slice_start_omitted => { }
                Stage1AstSliceStart.slice_start_from(value: e2) => {
                    let s2 = stage1_lower_lower_expr(ctx, e2)
                    sstart = Stage1XirSliceStart.start_slot(slot: s2)
                }
            }
            let mutable sstop = Stage1XirSliceStop.stop_none
            when stop_kind is {
                Stage1AstSliceStop.slice_stop_omitted => { }
                Stage1AstSliceStop.slice_stop_until(value: e2) => {
                    let s2 = stage1_lower_lower_expr(ctx, e2)
                    sstop = Stage1XirSliceStop.stop_until(slot: s2)
                }
                Stage1AstSliceStop.slice_stop_through(value: e2) => {
                    let s2 = stage1_lower_lower_expr(ctx, e2)
                    sstop = Stage1XirSliceStop.stop_through(slot: s2)
                }
            }
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
                dst: d, obj: st, start: sstart, stop: sstop)))
            return d
        }
        Stage1AstExprDesc.e_list(items: items) => {
            let mutable slots: [integer] = []
            let mutable i = 0
            while i < items.length() {
                slots.push(stage1_lower_lower_expr(ctx, items[i]))
                i += 1
            }
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_make_list(payload: Stage1XirMakeList(
                dst: d, items: slots)))
            return d
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable pairs: [Stage1XirMapEntry] = []
            let mutable i = 0
            while i < entries.length() {
                let ks = stage1_lower_lower_expr(ctx, entries[i].map_key)
                let vs = stage1_lower_lower_expr(ctx, entries[i].map_value)
                pairs.push(Stage1XirMapEntry(key: ks, value: vs))
                i += 1
            }
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_make_map(payload: Stage1XirMakeMap(
                dst: d, entries: pairs)))
            return d
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            let mutable slots: [integer] = []
            let mutable i = 0
            while i < items.length() {
                slots.push(stage1_lower_lower_expr(ctx, items[i]))
                i += 1
            }
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_make_tuple(payload: Stage1XirMakeTuple(
                dst: d, items: slots)))
            return d
        }
        Stage1AstExprDesc.e_anon_func(value: fd) => {
            return stage1_lower_lower_anon_func(ctx, e.pos, fd)
        }
        Stage1AstExprDesc.e_channel_new(elem: elem, direction: dir) => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_channel_new(dst: d))
            stage1_lower_set_slot_type(ctx, d, Stage1AstTyp.channel_of(elem: elem, direction: dir))
            return d
        }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            return stage1_lower_lower_inline_asm(ctx, e.pos, ia)
        }
    }
    return 0
}

// ---------------------------------------------------------------- statements and patterns

record Stage1LowerWaitPrep {
    wp_clause: Stage1AstWaitClause,
    wp_kind: Stage1LowerWaitKind,
}

choice Stage1LowerWaitKind {
    wait_receive(channel: integer, slot: integer),
    wait_send(channel: integer, value: integer),
}

function stage1_lower_declare_loop_binding(mutable ctx: Stage1LowerCtx, pos: Stage1AstPos, name: string, slot: integer) {
    if name != "_" then {
        stage1_lower_declare_slot(ctx, pos, name, slot, false, false)
    }
}

function stage1_lower_find_loop(ctx: Stage1LowerCtx, pos: Stage1AstPos, label: Option<string>) -> Stage1LowerLoopCtx {
    when label is {
        Option.none => {
            if ctx.loops.length() == 0 then {
                stage1_lower_fail(pos, "`break`/`continue` can only be used inside a loop")
            }
            return ctx.loops[0]
        }
        Option.some(value: target) => {
            let mutable i = 0
            while i < ctx.loops.length() {
                let lc = ctx.loops[i]
                when lc.l_label is {
                    Option.some(value: lname) => {
                        if lname == target then {
                            return lc
                        }
                    }
                    Option.none => { }
                }
                i += 1
            }
            stage1_lower_fail(pos, "no enclosing loop is labeled `" + target + "`")
        }
    }
    return Stage1LowerLoopCtx(l_label: Option.none, l_break: 0, l_continue: 0, l_id: 0)
}

function stage1_lower_lower_while(
    mutable ctx: Stage1LowerCtx,
    label: Option<string>,
    pos: Stage1AstPos,
    cond: Stage1AstExpr,
    body: [Stage1AstStmt]) {
    let cond_lbl = stage1_lower_fresh_label(ctx)
    let end_lbl = stage1_lower_fresh_label(ctx)
    let lc = Stage1LowerLoopCtx(
        l_label: label, l_break: end_lbl, l_continue: cond_lbl, l_id: end_lbl)
    ctx.loops = stage1_lower_cons_loop(lc, ctx.loops)
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: cond_lbl))
    let cs = stage1_lower_lower_expr(ctx, cond)
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
        src: cs, label: end_lbl)))
    stage1_lower_lower_block(ctx, body)
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: cond_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
    ctx.loops = stage1_lower_tail_loop(ctx.loops)
}

function stage1_lower_lower_loop_stmt(
    mutable ctx: Stage1LowerCtx,
    label: Option<string>,
    body: [Stage1AstStmt]) {
    let start_lbl = stage1_lower_fresh_label(ctx)
    let end_lbl = stage1_lower_fresh_label(ctx)
    let lc = Stage1LowerLoopCtx(
        l_label: label, l_break: end_lbl, l_continue: start_lbl, l_id: end_lbl)
    ctx.loops = stage1_lower_cons_loop(lc, ctx.loops)
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: start_lbl))
    stage1_lower_lower_block(ctx, body)
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: start_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
    ctx.loops = stage1_lower_tail_loop(ctx.loops)
}

function stage1_lower_lower_for(
    mutable ctx: Stage1LowerCtx,
    label: Option<string>,
    pos: Stage1AstPos,
    bindings: [string],
    iterable: Stage1AstExpr,
    body: [Stage1AstStmt]) {
    let mutable is_range = false
    let mutable start_expr = iterable
    let mutable stop_expr = iterable
    let mutable inclusive = false
    when iterable.desc is {
        Stage1AstExprDesc.e_range(start: se, stop: te, inclusive: inc) => {
            is_range = true
            start_expr = se
            stop_expr = te
            inclusive = inc
        }
        _ => { }
    }
    if is_range then {
        let sstart = stage1_lower_lower_expr(ctx, start_expr)
        let sstop = stage1_lower_lower_expr(ctx, stop_expr)
        let value_slot = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
            dst: value_slot, src: sstart)))
        let mutable count_slot_opt: Option<integer> = Option.none
        if bindings.length() == 2 then {
            let c = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                dst: c, value: 0)))
            count_slot_opt = Option.some(value: c)
        }
        let cond_lbl = stage1_lower_fresh_label(ctx)
        let incr_lbl = stage1_lower_fresh_label(ctx)
        let end_lbl = stage1_lower_fresh_label(ctx)
        let lc = Stage1LowerLoopCtx(
            l_label: label, l_break: end_lbl, l_continue: incr_lbl, l_id: end_lbl)
        ctx.loops = stage1_lower_cons_loop(lc, ctx.loops)
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: cond_lbl))
        let cmp = stage1_lower_new_slot(ctx)
        let mutable cmp_op = "<"
        if inclusive then {
            cmp_op = "<="
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
            dst: cmp, op: cmp_op, left: value_slot, right: sstop)))
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
            src: cmp, label: end_lbl)))
        stage1_lower_push_scope(ctx)
        if bindings.length() == 1 then {
            stage1_lower_declare_loop_binding(ctx, pos, bindings[0], value_slot)
        } else if bindings.length() == 2 then {
            let mutable cslot = 0
            when count_slot_opt is {
                Option.some(value: c) => { cslot = c }
                Option.none => { }
            }
            stage1_lower_declare_loop_binding(ctx, pos, bindings[0], cslot)
            stage1_lower_declare_loop_binding(ctx, pos, bindings[1], value_slot)
        } else {
            stage1_lower_fail(pos, "a `for` loop has one or two binding names")
        }
        stage1_lower_lower_block(ctx, body)
        stage1_lower_pop_scope(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: incr_lbl))
        if inclusive then {
            let eq = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                dst: eq, op: "==", left: value_slot, right: sstop)))
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(
                src: eq, label: end_lbl)))
        }
        let one = stage1_lower_emit_const_int(ctx, 1)
        let t = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
            dst: t, op: "+", left: value_slot, right: one)))
        stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
            dst: value_slot, src: t)))
        when count_slot_opt is {
            Option.some(value: cs) => {
                let one2 = stage1_lower_emit_const_int(ctx, 1)
                let t2 = stage1_lower_new_slot(ctx)
                stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                    dst: t2, op: "+", left: cs, right: one2)))
                stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                    dst: cs, src: t2)))
            }
            Option.none => { }
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: cond_lbl))
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
        ctx.loops = stage1_lower_tail_loop(ctx.loops)
        return
    }
    let src = stage1_lower_lower_expr(ctx, iterable)
    let it = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_iter_new(payload: Stage1XirIterNew(dst: it, src: src)))
    let cond = stage1_lower_new_slot(ctx)
    let key = stage1_lower_new_slot(ctx)
    let value = stage1_lower_new_slot(ctx)
    let next_lbl = stage1_lower_fresh_label(ctx)
    let end_lbl = stage1_lower_fresh_label(ctx)
    let lc = Stage1LowerLoopCtx(
        l_label: label, l_break: end_lbl, l_continue: next_lbl, l_id: end_lbl)
    ctx.loops = stage1_lower_cons_loop(lc, ctx.loops)
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: next_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_iter_step(payload: Stage1XirIterStep(
        dst: cond, iter: it, key: key, value: value)))
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
        src: cond, label: end_lbl)))
    stage1_lower_push_scope(ctx)
    if bindings.length() == 1 then {
        stage1_lower_declare_loop_binding(ctx, pos, bindings[0], value)
    } else if bindings.length() == 2 then {
        stage1_lower_declare_loop_binding(ctx, pos, bindings[0], key)
        stage1_lower_declare_loop_binding(ctx, pos, bindings[1], value)
    } else {
        stage1_lower_fail(pos, "a `for` loop has one or two binding names")
    }
    stage1_lower_lower_block(ctx, body)
    stage1_lower_pop_scope(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: next_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
    ctx.loops = stage1_lower_tail_loop(ctx.loops)
}

function stage1_lower_lower_pattern_literal(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    lit: Stage1AstLiteral) -> integer {
    when lit is {
        Stage1AstLiteral.int_lit(value: n) => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                dst: d, value: n)))
            return d
        }
        Stage1AstLiteral.float_lit(value: f) => {
            let d = stage1_lower_new_slot(ctx)
            let bits = math.to_bits(f)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(
                dst: d, bits: bits)))
            return d
        }
        Stage1AstLiteral.bool_lit(value: b) => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(
                dst: d, value: b)))
            return d
        }
        Stage1AstLiteral.char_lit(value: c) => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(
                dst: d, value: c)))
            return d
        }
        Stage1AstLiteral.raw_string_lit(value: s) => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_string(payload: Stage1XirConstString(
                dst: d, text: s)))
            return d
        }
        Stage1AstLiteral.none_lit => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_none(dst: d))
            return d
        }
        Stage1AstLiteral.string_lit(fragments: frags) => {
            let mutable buf = new_string_builder()
            let mutable i = 0
            while i < frags.length() {
                when frags[i] is {
                    Stage1AstStrFrag.str_lit(text: s) => { buf.append(s) }
                    Stage1AstStrFrag.str_interp(expr: _e) => {
                        stage1_lower_fail(pos, "a string pattern cannot contain interpolation")
                    }
                }
                i += 1
            }
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_string(payload: Stage1XirConstString(
                dst: d, text: buf.to_string())))
            return d
        }
    }
    return 0
}

function stage1_lower_compile_pattern(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    pat: Stage1AstPattern,
    subject: integer,
    fail_lbl: integer) {
    when pat is {
        Stage1AstPattern.p_wild => { }
        Stage1AstPattern.p_lit(lit: lit) => {
            let c = stage1_lower_lower_pattern_literal(ctx, pos, lit)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                dst: d, op: "==", left: subject, right: c)))
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                src: d, label: fail_lbl)))
        }
        Stage1AstPattern.p_var(name: n) => {
            when stage1_lower_lookup(ctx, n) is {
                Option.some(value: b) => {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                        dst: b.b_slot, src: subject)))
                }
                Option.none => {
                    stage1_lower_fail(pos, "internal: pattern variable `" + n + "` has no slot")
                }
            }
        }
        Stage1AstPattern.p_type(ty: ty, name: bname) => {
            let d = stage1_lower_emit_type_test(ctx, subject, ty, pos)
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                src: d, label: fail_lbl)))
            when bname is {
                Option.some(value: n) => {
                    when stage1_lower_lookup(ctx, n) is {
                        Option.some(value: b) => {
                            stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                                dst: b.b_slot, src: subject)))
                        }
                        Option.none => {
                            stage1_lower_fail(pos, "internal: pattern variable `" + n + "` has no slot")
                        }
                    }
                }
                Option.none => { }
            }
        }
        Stage1AstPattern.p_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                let t = stage1_lower_new_slot(ctx)
                stage1_lower_emit(ctx, Stage1XirInstr.i_tuple_get(payload: Stage1XirTupleGet(
                    dst: t, obj: subject, index: i)))
                stage1_lower_compile_pattern(ctx, pos, items[i], t, fail_lbl)
                i += 1
            }
        }
        Stage1AstPattern.p_qual(segments: segs, args: args_opt) => {
            let mutable tname = ""
            let mutable vname = ""
            if segs.length() == 3 then {
                let m = segs[0]
                let t = segs[1]
                let v = segs[2]
                when maps.get(ctx.imports, m) is {
                    Option.some(value: mname) => {
                        let sym = stage1_lower_resolve_module_type_symbol(ctx.info, mname, t)
                        when maps.get(ctx.info.choices, sym) is {
                            Option.some(value: ce) => {
                                if not stage1_lower_option_string_is(ctx.module_name, mname) then {
                                    stage1_lower_check_ctx_type_symbol_visible(ctx, mname, sym, pos)
                                }
                                tname = ce.ce_name
                                vname = v
                            }
                            Option.none => {
                                stage1_lower_fail(pos,
                                    "module `" + mname + "` has no choice type named `" + t + "`")
                            }
                        }
                    }
                    Option.none => {
                        stage1_lower_fail(pos, "unknown module `" + m + "` in pattern")
                    }
                }
            } else if segs.length() == 2 then {
                tname = segs[0]
                vname = segs[1]
            } else if segs.length() == 1 then {
                tname = segs[0]
                vname = segs[0]
            } else {
                stage1_lower_fail(pos,
                    "constructor pattern `" + stage1_lower_join_strings(segs, ".")
                    + "` must be a qualified type.variant name")
            }
            if not maps.contains_key(ctx.info.choices, tname) then {
                if maps.contains_key(ctx.info.choices, vname) then {
                    stage1_lower_fail(pos,
                        "write a constructor pattern as `" + vname + ".variant`; `" + vname
                        + "` is a type, not a variant")
                }
                stage1_lower_fail(pos, "unknown choice type `" + tname + "` in pattern")
            }
            let mutable ce_opt: Option<Stage1LowerChoiceEntry> = Option.none
            when maps.get(ctx.info.choices, tname) is {
                Option.some(value: ce) => { ce_opt = Option.some(value: ce) }
                Option.none => { }
            }
            let mutable ce = Stage1LowerChoiceEntry(
                ce_name: tname, ce_id: 0, ce_variants: {}, ce_list: [])
            when ce_opt is {
                Option.some(value: cev) => { ce = cev }
                Option.none => { }
            }
            when maps.get(ce.ce_variants, vname) is {
                Option.none => {
                    stage1_lower_fail(pos,
                        "choice `" + tname + "` has no variant named `" + vname + "`")
                }
                Option.some(value: cv) => {
                    let test = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_choice_test(payload: Stage1XirChoiceTest(
                        dst: test, src: subject, choice_id: ce.ce_id, variant_id: cv.cv_id)))
                    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                        src: test, label: fail_lbl)))
                    when args_opt is {
                        Option.none => { }
                        Option.some(value: pargs) => {
                            let fields = cv.cv_fields
                            let mutable next_index = 0
                            let mutable ai = 0
                            while ai < pargs.length() {
                                let pa = pargs[ai]
                                let mutable idx = 0
                                let mutable found_idx = false
                                when pa.pat_name is {
                                    Option.some(value: fname) => {
                                        let mutable fi = 0
                                        while fi < fields.length() {
                                            if fields[fi].fld_name == fname then {
                                                idx = fi
                                                found_idx = true
                                            }
                                            fi += 1
                                        }
                                        if not found_idx then {
                                            stage1_lower_fail(pos,
                                                "variant `" + tname + "." + vname
                                                + "` has no field named `" + fname + "`")
                                        }
                                    }
                                    Option.none => {
                                        if next_index >= fields.length() then {
                                            stage1_lower_fail(pos,
                                                "too many positional fields for variant `"
                                                + tname + "." + vname + "`")
                                        }
                                        idx = next_index
                                        next_index += 1
                                    }
                                }
                                let t = stage1_lower_new_slot(ctx)
                                stage1_lower_emit(ctx, Stage1XirInstr.i_field_get(payload: Stage1XirFieldGet(
                                    dst: t, obj: subject, index: idx)))
                                stage1_lower_compile_pattern(ctx, pos, pa.pat_value, t, fail_lbl)
                                ai += 1
                            }
                        }
                    }
                }
            }
        }
    }
}

function stage1_lower_lower_when(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    subject: Stage1AstExpr,
    arms: [Stage1AstWhenArm]) {
    let subj = stage1_lower_lower_expr(ctx, subject)
    let done_lbl = stage1_lower_fresh_label(ctx)
    let no_match_lbl = stage1_lower_fresh_label(ctx)
    let mutable arm_start_labels: [integer] = []
    let mutable i = 0
    while i < arms.length() {
        arm_start_labels.push(stage1_lower_fresh_label(ctx))
        i += 1
    }
    let n_arms = arms.length()
    let mutable arm_index = 0
    while arm_index < n_arms {
        let arm = arms[arm_index]
        let mutable fail_target = no_match_lbl
        if arm_index + 1 < n_arms then {
            fail_target = arm_start_labels[arm_index + 1]
        }
        stage1_lower_push_scope(ctx)
        let mutable pat_names_list: [[string]] = []
        let mutable pi = 0
        while pi < arm.arm_patterns.length() {
            pat_names_list.push(stage1_lower_pattern_names(arm.arm_patterns[pi]))
            pi += 1
        }
        if pat_names_list.length() == 0 then {
            stage1_lower_fail(arm.arm_pos, "a `when` branch needs at least one pattern")
        }
        let all_names = pat_names_list[0]
        let sorted_all = stage1_lower_sort_strings(all_names)
        let mutable ni = 0
        while ni < pat_names_list.length() {
            let sorted_ns = stage1_lower_sort_strings(pat_names_list[ni])
            if not stage1_lower_string_lists_equal(sorted_all, sorted_ns) then {
                stage1_lower_fail(arm.arm_pos,
                    "all patterns in one `when` branch must bind the same set of names")
            }
            ni += 1
        }
        let mutable di = 1
        while di < sorted_all.length() {
            if sorted_all[di] == sorted_all[di - 1] then {
                stage1_lower_fail(arm.arm_pos,
                    "name `" + sorted_all[di] + "` is bound twice in a pattern")
            }
            di += 1
        }
        ni = 0
        while ni < all_names.length() {
            let slot = stage1_lower_new_slot(ctx)
            stage1_lower_declare_slot(ctx, arm.arm_pos, all_names[ni], slot, false, false)
            ni += 1
        }
        let guard_lbl = stage1_lower_fresh_label(ctx)
        let n_pats = arm.arm_patterns.length()
        let mutable alt_labels: [integer] = []
        let mutable alt_i = 0
        while alt_i < n_pats - 1 {
            alt_labels.push(stage1_lower_fresh_label(ctx))
            alt_i += 1
        }
        pi = 0
        while pi < n_pats {
            if pi > 0 then {
                stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: alt_labels[pi - 1]))
            }
            let mutable fail_lbl = fail_target
            if pi + 1 < n_pats then {
                fail_lbl = alt_labels[pi]
            }
            stage1_lower_compile_pattern(ctx, arm.arm_pos, arm.arm_patterns[pi], subj, fail_lbl)
            if pi + 1 < n_pats then {
                stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: guard_lbl))
            }
            pi += 1
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: guard_lbl))
        when arm.arm_guard is {
            Option.none => { }
            Option.some(value: g) => {
                let gs = stage1_lower_lower_expr(ctx, g)
                stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                    src: gs, label: fail_target)))
            }
        }
        stage1_lower_lower_block(ctx, arm.arm_body)
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: done_lbl))
        stage1_lower_pop_scope(ctx)
        if arm_index + 1 < n_arms then {
            stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: arm_start_labels[arm_index + 1]))
        }
        arm_index += 1
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: no_match_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_fail(message: "no matching branch in `when`"))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: done_lbl))
}

function stage1_lower_combine_assignment(
    mutable ctx: Stage1LowerCtx,
    binop: Option<string>,
    old_opt: Option<integer>,
    rhs: integer) -> integer {
    when binop is {
        Option.none => { return rhs }
        Option.some(value: bop) => {
            when old_opt is {
                Option.some(value: old) => {
                    let t = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                        dst: t, op: bop, left: old, right: rhs)))
                    return t
                }
                Option.none => { return rhs }
            }
        }
    }
    return rhs
}

function stage1_lower_lower_assignment(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    target: Stage1AstExpr,
    op: string,
    value: Stage1AstExpr) {
    let mutable binop: Option<string> = Option.none
    if op != "=" then {
        let bop = op[from 0 until op.length() - 1]
        binop = Option.some(value: bop)
    }
    when target.desc is {
        Stage1AstExprDesc.e_var(name: name) => {
            when stage1_lower_lookup(ctx, name) is {
                Option.some(value: b) => {
                    if not b.b_mutable then {
                        stage1_lower_fail(pos,
                            "cannot assign to `" + name
                            + "` because it is not declared with `let mutable`")
                    }
                    let mutable old_opt: Option<integer> = Option.none
                    when binop is {
                        Option.some(value: _bop) => {
                            let old = stage1_lower_new_slot(ctx)
                            if b.b_boxed then {
                                stage1_lower_emit(ctx, Stage1XirInstr.i_box_get(payload: Stage1XirBoxGet(
                                    dst: old, box: b.b_slot)))
                            } else {
                                stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                                    dst: old, src: b.b_slot)))
                            }
                            old_opt = Option.some(value: old)
                        }
                        Option.none => { }
                    }
                    let rhs = stage1_lower_lower_expr(ctx, value)
                    let result_slot = stage1_lower_combine_assignment(ctx, binop, old_opt, rhs)
                    when maps.get(ctx.slot_declared, b.b_slot) is {
                        Option.some(value: expected) => {
                            stage1_lower_check_slot_expected(ctx, pos,
                                "assignment to `" + name + "`", expected, result_slot)
                        }
                        Option.none => { }
                    }
                    if b.b_boxed then {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_box_set(payload: Stage1XirBoxSet(
                            box: b.b_slot, value: result_slot)))
                    } else {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                            dst: b.b_slot, src: result_slot)))
                    }
                }
                Option.none => {
                    if maps.contains_key(ctx.info.constants, name) then {
                        stage1_lower_fail(pos, "cannot assign to constant `" + name + "`")
                    }
                    stage1_lower_fail(pos, "unknown name `" + name + "`")
                }
            }
        }
        Stage1AstExprDesc.e_index(target: obj, index: idx) => {
            stage1_lower_check_mutable_root(ctx, pos, target)
            let so = stage1_lower_lower_expr(ctx, obj)
            let si = stage1_lower_lower_expr(ctx, idx)
            let mutable old_opt: Option<integer> = Option.none
            when binop is {
                Option.some(value: _bop) => {
                    let old = stage1_lower_new_slot(ctx)
                    stage1_lower_emit_index_get(ctx, old, so, si)
                    old_opt = Option.some(value: old)
                }
                Option.none => { }
            }
            let rhs = stage1_lower_lower_expr(ctx, value)
            let newv = stage1_lower_combine_assignment(ctx, binop, old_opt, rhs)
            stage1_lower_emit_index_set(ctx, so, si, newv)
        }
        Stage1AstExprDesc.e_member(receiver: obj, name: field) => {
            stage1_lower_check_mutable_root(ctx, pos, target)
            let so = stage1_lower_lower_expr(ctx, obj)
            let mutable finfo_opt: Option<Stage1LowerFieldInfo> = Option.none
            when stage1_lower_slot_type(ctx, so) is {
                Option.some(value: ty) => {
                    finfo_opt = stage1_lower_record_field_info(ctx.info, ty, field)
                }
                Option.none => { }
            }
            let mutable old_opt: Option<integer> = Option.none
            when binop is {
                Option.some(value: _bop) => {
                    let old = stage1_lower_new_slot(ctx)
                    when finfo_opt is {
                        Option.some(value: fi) => {
                            stage1_lower_emit(ctx, Stage1XirInstr.i_typed_field_get(payload: Stage1XirTypedFieldGet(
                                dst: old, obj: so, name: field,
                                record_id: fi.fi_record_id, index: fi.fi_index)))
                        }
                        Option.none => {
                            stage1_lower_emit(ctx, Stage1XirInstr.i_member_get(payload: Stage1XirMemberGet(
                                dst: old, obj: so, name: field)))
                        }
                    }
                    old_opt = Option.some(value: old)
                }
                Option.none => { }
            }
            let rhs = stage1_lower_lower_expr(ctx, value)
            let newv = stage1_lower_combine_assignment(ctx, binop, old_opt, rhs)
            when finfo_opt is {
                Option.some(value: fi) => {
                    stage1_lower_check_slot_expected(ctx, pos,
                        "assignment to field `" + field + "`", fi.fi_type, newv)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_typed_field_set(payload: Stage1XirTypedFieldSet(
                        obj: so, name: field, record_id: fi.fi_record_id,
                        index: fi.fi_index, value: newv)))
                }
                Option.none => {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_member_set(payload: Stage1XirMemberSet(
                        obj: so, name: field, value: newv)))
                }
            }
        }
        _ => {
            stage1_lower_fail(pos,
                "the left side of an assignment must be a variable, an indexed element, or a member")
        }
    }
}

function stage1_lower_propagate_pending(mutable ctx: Stage1LowerCtx, outer_handlers: [integer]) {
    if outer_handlers.length() > 0 then {
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: outer_handlers[0]))
    } else {
        stage1_lower_emit(ctx, Stage1XirInstr.i_rethrow)
    }
}

function stage1_lower_run_all_cleanups(mutable ctx: Stage1LowerCtx, frames: [Stage1LowerTryCleanup]) {
    if frames.length() == 0 then {
        return
    }
    let tc = frames[0]
    let rest = stage1_lower_tail_cleanup(frames)
    let saved_cleanups = ctx.try_cleanups
    let saved_handlers = ctx.handlers
    ctx.try_cleanups = rest
    ctx.handlers = tc.tc_outer_handlers
    stage1_lower_lower_block(ctx, tc.tc_finally)
    ctx.try_cleanups = saved_cleanups
    ctx.handlers = saved_handlers
    stage1_lower_run_all_cleanups(ctx, rest)
}

function stage1_lower_run_cleanup_prefix(mutable ctx: Stage1LowerCtx, target_loop_id: integer, frames: [Stage1LowerTryCleanup]) {
    let mutable current = frames
    let mutable running = true
    while running and current.length() > 0 {
        let tc = current[0]
        if stage1_lower_list_contains_int(tc.tc_outer_loops, target_loop_id) then {
            let rest = stage1_lower_tail_cleanup(current)
            let saved_cleanups = ctx.try_cleanups
            let saved_handlers = ctx.handlers
            ctx.try_cleanups = rest
            ctx.handlers = tc.tc_outer_handlers
            stage1_lower_lower_block(ctx, tc.tc_finally)
            ctx.try_cleanups = saved_cleanups
            ctx.handlers = saved_handlers
            current = rest
        } else {
            running = false
        }
    }
}

function stage1_lower_lower_try(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    body: [Stage1AstStmt],
    catches: [Stage1AstCatchClause],
    finally_block: Option<[Stage1AstStmt]>) {
    let dispatch = stage1_lower_fresh_label(ctx)
    let norm_exit = stage1_lower_fresh_label(ctx)
    let done_lbl = stage1_lower_fresh_label(ctx)
    let outer_handlers = ctx.handlers
    let mutable outer_loops: [integer] = []
    let mutable li = 0
    while li < ctx.loops.length() {
        outer_loops.push(ctx.loops[li].l_id)
        li += 1
    }
    let mutable has_cleanup = false
    let mutable cleanup_tc = Stage1LowerTryCleanup(
        tc_id: 0, tc_finally: [], tc_outer_handlers: [], tc_outer_loops: [])
    when finally_block is {
        Option.some(value: fb) => {
            has_cleanup = true
            let tc_id = stage1_lower_fresh_label(ctx)
            cleanup_tc = Stage1LowerTryCleanup(
                tc_id: tc_id,
                tc_finally: fb,
                tc_outer_handlers: outer_handlers,
                tc_outer_loops: outer_loops)
        }
        Option.none => { }
    }
    if has_cleanup then {
        ctx.try_cleanups = stage1_lower_cons_cleanup(cleanup_tc, ctx.try_cleanups)
    }
    ctx.handlers = stage1_lower_cons_int(dispatch, outer_handlers)
    stage1_lower_lower_block(ctx, body)
    ctx.handlers = outer_handlers
    if has_cleanup then {
        ctx.try_cleanups = stage1_lower_tail_cleanup(ctx.try_cleanups)
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: norm_exit))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: dispatch))
    let thrown = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_get_thrown(dst: thrown))
    let mutable exc_label_opt: Option<integer> = Option.none
    if has_cleanup then {
        exc_label_opt = Option.some(value: stage1_lower_fresh_label(ctx))
    }
    let mutable ci = 0
    while ci < catches.length() {
        let c = catches[ci]
        let mutable next_catch: Option<integer> = Option.none
        when c.catch_type is {
            Option.some(value: _ty) => {
                next_catch = Option.some(value: stage1_lower_fresh_label(ctx))
            }
            Option.none => { }
        }
        when c.catch_type is {
            Option.some(value: ty) => {
                when next_catch is {
                    Option.some(value: lbl) => {
                        let test = stage1_lower_emit_type_test(ctx, thrown, ty, c.catch_pos)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                            src: test, label: lbl)))
                    }
                    Option.none => { }
                }
            }
            Option.none => { }
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_clear_throw)
        stage1_lower_push_scope(ctx)
        when c.catch_name is {
            Option.some(value: n) => {
                let slot = stage1_lower_declare_new(ctx, c.catch_pos, n, false, false)
                stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                    dst: slot, src: thrown)))
            }
            Option.none => { }
        }
        if has_cleanup then {
            ctx.try_cleanups = stage1_lower_cons_cleanup(cleanup_tc, ctx.try_cleanups)
        }
        when exc_label_opt is {
            Option.some(value: lbl) => {
                ctx.handlers = stage1_lower_cons_int(lbl, outer_handlers)
            }
            Option.none => { ctx.handlers = outer_handlers }
        }
        stage1_lower_lower_block(ctx, c.catch_body)
        ctx.handlers = outer_handlers
        if has_cleanup then {
            ctx.try_cleanups = stage1_lower_tail_cleanup(ctx.try_cleanups)
        }
        stage1_lower_pop_scope(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: norm_exit))
        when next_catch is {
            Option.some(value: lbl) => {
                stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: lbl))
            }
            Option.none => { }
        }
        ci += 1
    }
    when exc_label_opt is {
        Option.some(value: lbl) => {
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: lbl))
        }
        Option.none => {
            stage1_lower_propagate_pending(ctx, outer_handlers)
        }
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: norm_exit))
    if has_cleanup then {
        let fb = cleanup_tc.tc_finally
        ctx.handlers = outer_handlers
        stage1_lower_lower_block(ctx, fb)
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: done_lbl))
        let mutable lbl = 0
        when exc_label_opt is {
            Option.some(value: l2) => { lbl = l2 }
            Option.none => { }
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: lbl))
        let saved = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_get_thrown(dst: saved))
        stage1_lower_emit(ctx, Stage1XirInstr.i_clear_throw)
        ctx.handlers = outer_handlers
        stage1_lower_lower_block(ctx, fb)
        stage1_lower_emit(ctx, Stage1XirInstr.i_set_throw(src: saved))
        stage1_lower_propagate_pending(ctx, outer_handlers)
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: done_lbl))
    }
}

function stage1_lower_lower_wait_any(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    clauses: [Stage1AstWaitClause]) {
    if clauses.length() == 0 then {
        stage1_lower_fail(pos, "`wait for any` needs at least one clause")
    }
    let mutable prepared: [Stage1LowerWaitPrep] = []
    let mutable i = 0
    while i < clauses.length() {
        let c = clauses[i]
        let mutable matched_kind = false
        when c.wait_expr.desc is {
            Stage1AstExprDesc.e_method_call(receiver: recv, name: mname, args: aargs) => {
                if mname == "receive" and aargs.length() == 0 then {
                    matched_kind = true
                    let ch = stage1_lower_lower_expr(ctx, recv)
                    when stage1_lower_channel_type_of_slot(ctx, ch) is {
                        Option.some(value: cty) => {
                            when cty is {
                                Stage1AstTyp.channel_of(elem: _e, direction: dir) => {
                                    when dir is {
                                        Option.some(value: d) => {
                                            if d == "send" then {
                                                stage1_lower_fail(c.wait_pos,
                                                    "cannot receive from a send-only `Channel<send: T>`")
                                            }
                                        }
                                        Option.none => { }
                                    }
                                }
                                _ => { }
                            }
                        }
                        Option.none => { }
                    }
                    let slot = stage1_lower_new_slot(ctx)
                    prepared.push(Stage1LowerWaitPrep(
                        wp_clause: c,
                        wp_kind: Stage1LowerWaitKind.wait_receive(channel: ch, slot: slot)))
                } else if mname == "send" and aargs.length() == 1 then {
                    matched_kind = true
                    when c.wait_binding is {
                        Option.some(value: _pat) => {
                            stage1_lower_fail(c.wait_pos,
                                "`let` binding is only allowed with `receive()` in `wait for any`")
                        }
                        Option.none => { }
                    }
                    let arg = aargs[0]
                    when arg.arg_name is {
                        Option.some(value: _n) => {
                            stage1_lower_fail(arg.arg_value.pos,
                                "channel `.send(value)` takes a positional argument")
                        }
                        Option.none => { }
                    }
                    let ch = stage1_lower_lower_expr(ctx, recv)
                    let cty = stage1_lower_channel_type_of_slot(ctx, ch)
                    when cty is {
                        Option.some(value: tv) => {
                            when tv is {
                                Stage1AstTyp.channel_of(elem: _e, direction: dir) => {
                                    when dir is {
                                        Option.some(value: d) => {
                                            if d == "receive" then {
                                                stage1_lower_fail(c.wait_pos,
                                                    "cannot send on a receive-only `Channel<receive: T>`")
                                            }
                                        }
                                        Option.none => { }
                                    }
                                }
                                _ => { }
                            }
                        }
                        Option.none => { }
                    }
                    let av = stage1_lower_lower_expr(ctx, arg.arg_value)
                    when cty is {
                        Option.some(value: tv) => {
                            when tv is {
                                Stage1AstTyp.channel_of(elem: elem, direction: _dir) => {
                                    if not stage1_lower_typ_is_infer(elem) then {
                                        when stage1_lower_slot_type(ctx, av) is {
                                            Option.some(value: actual) => {
                                                stage1_lower_check_basic_types(c.wait_pos,
                                                    "channel send", elem, actual)
                                            }
                                            Option.none => { }
                                        }
                                    }
                                }
                                _ => { }
                            }
                        }
                        Option.none => { }
                    }
                    prepared.push(Stage1LowerWaitPrep(
                        wp_clause: c,
                        wp_kind: Stage1LowerWaitKind.wait_send(channel: ch, value: av)))
                }
            }
            _ => { }
        }
        if not matched_kind then {
            stage1_lower_fail(c.wait_expr.pos,
                "a `wait for any` clause must be a channel `.receive()` or `.send(value)` operation")
        }
        i += 1
    }
    let start_lbl = stage1_lower_fresh_label(ctx)
    let done_lbl = stage1_lower_fresh_label(ctx)
    let fail_lbl = stage1_lower_fresh_label(ctx)
    let mutable body_labels: [integer] = []
    i = 0
    while i < prepared.length() {
        body_labels.push(stage1_lower_fresh_label(ctx))
        i += 1
    }
    let mutable offer_channels: [integer] = []
    i = 0
    while i < prepared.length() {
        when prepared[i].wp_kind is {
            Stage1LowerWaitKind.wait_receive(channel: ch, slot: _v) => {
                offer_channels.push(ch)
            }
            Stage1LowerWaitKind.wait_send(channel: _ch, value: _v) => { }
        }
        i += 1
    }
    i = 0
    while i < offer_channels.length() {
        let tmp = stage1_lower_new_slot(ctx)
        let mutable args: [integer] = [offer_channels[i]]
        stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
            dst: tmp, name: "_runtime_channel_add_receive_offer", args: args)))
        i += 1
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: start_lbl))
    i = 0
    while i < prepared.length() {
        let t = stage1_lower_new_slot(ctx)
        when prepared[i].wp_kind is {
            Stage1LowerWaitKind.wait_receive(channel: ch, slot: _v) => {
                let mutable args: [integer] = [ch]
                stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
                    dst: t, name: "_runtime_channel_can_receive", args: args)))
            }
            Stage1LowerWaitKind.wait_send(channel: ch, value: _v) => {
                let mutable args: [integer] = [ch]
                stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
                    dst: t, name: "_runtime_channel_can_send", args: args)))
            }
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(
            src: t, label: body_labels[i])))
        i += 1
    }
    let w = stage1_lower_new_slot(ctx)
    let mutable empty_args: [integer] = []
    stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
        dst: w, name: "_runtime_wait_channel_change", args: empty_args)))
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: start_lbl))
    i = 0
    while i < prepared.length() {
        let c = prepared[i].wp_clause
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: body_labels[i]))
        let mutable oi = 0
        while oi < offer_channels.length() {
            let tmp = stage1_lower_new_slot(ctx)
            let mutable args: [integer] = [offer_channels[oi]]
            stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
                dst: tmp, name: "_runtime_channel_remove_receive_offer", args: args)))
            oi += 1
        }
        stage1_lower_push_scope(ctx)
        when prepared[i].wp_kind is {
            Stage1LowerWaitKind.wait_receive(channel: ch, slot: v) => {
                stage1_lower_emit(ctx, Stage1XirInstr.i_channel_receive(payload: Stage1XirChannelReceive(
                    dst: v, channel: ch)))
                when c.wait_binding is {
                    Option.none => { }
                    Option.some(value: pat) => {
                        let names = stage1_lower_pattern_names(pat)
                        let mutable seen: {string: boolean} = {}
                        let mutable ni = 0
                        while ni < names.length() {
                            let n = names[ni]
                            if maps.contains_key(seen, n) then {
                                stage1_lower_fail(c.wait_pos,
                                    "name `" + n + "` is bound twice in a pattern")
                            }
                            maps.set(seen, n, true)
                            let sl = stage1_lower_new_slot(ctx)
                            stage1_lower_declare_slot(ctx, c.wait_pos, n, sl, false, false)
                            ni += 1
                        }
                        stage1_lower_compile_pattern(ctx, c.wait_pos, pat, v, fail_lbl)
                    }
                }
            }
            Stage1LowerWaitKind.wait_send(channel: ch, value: av) => {
                stage1_lower_emit(ctx, Stage1XirInstr.i_channel_send(payload: Stage1XirChannelSend(
                    channel: ch, value: av)))
            }
        }
        stage1_lower_lower_block(ctx, c.wait_body)
        stage1_lower_pop_scope(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: done_lbl))
        i += 1
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: fail_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_fail(message: "wait for any pattern did not match"))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: done_lbl))
}

function stage1_lower_lower_block(mutable ctx: Stage1LowerCtx, stmts: [Stage1AstStmt]) {
    stage1_lower_push_scope(ctx)
    let mutable i = 0
    while i < stmts.length() {
        stage1_lower_lower_stmt(ctx, stmts[i])
        i += 1
    }
    stage1_lower_pop_scope(ctx)
}

function stage1_lower_lower_stmt(mutable ctx: Stage1LowerCtx, s: Stage1AstStmt) {
    let pos = s.pos
    when s.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: is_mut, binding: binding, ty: ann, value: value) => {
            let vs = stage1_lower_lower_expr(ctx, value)
            stage1_lower_bind_binding(ctx, pos, is_mut, ann, binding, vs)
        }
        Stage1AstStmtDesc.s_assign(target: target, op: op, value: value) => {
            stage1_lower_lower_assignment(ctx, pos, target, op, value)
        }
        Stage1AstStmtDesc.s_expr(value: e) => {
            let _ignored = stage1_lower_lower_expr(ctx, e)
        }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            let cs = stage1_lower_lower_expr(ctx, cond)
            let else_lbl = stage1_lower_fresh_label(ctx)
            let end_lbl = stage1_lower_fresh_label(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                src: cs, label: else_lbl)))
            stage1_lower_lower_block(ctx, then_block)
            when else_block is {
                Option.none => {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: else_lbl))
                }
                Option.some(value: eb) => {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: end_lbl))
                    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: else_lbl))
                    stage1_lower_lower_block(ctx, eb)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
                }
            }
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            stage1_lower_lower_while(ctx, Option.none, pos, cond, body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            stage1_lower_lower_loop_stmt(ctx, Option.none, body)
        }
        Stage1AstStmtDesc.s_labeled(label: name, inner: inner) => {
            let mutable handled = false
            when inner.desc is {
                Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
                    handled = true
                    stage1_lower_lower_while(ctx, Option.some(value: name), inner.pos, cond, body)
                }
                Stage1AstStmtDesc.s_loop(body: body) => {
                    handled = true
                    stage1_lower_lower_loop_stmt(ctx, Option.some(value: name), body)
                }
                Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
                    handled = true
                    stage1_lower_lower_for(ctx, Option.some(value: name), inner.pos, bindings, iterable, body)
                }
                _ => { }
            }
            if not handled then {
                stage1_lower_fail(pos, "a label can only be attached to a `while`, `loop`, or `for` loop")
            }
        }
        Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
            stage1_lower_lower_for(ctx, Option.none, pos, bindings, iterable, body)
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            stage1_lower_lower_when(ctx, pos, subject, arms)
        }
        Stage1AstStmtDesc.s_break(label: label) => {
            let lc = stage1_lower_find_loop(ctx, pos, label)
            stage1_lower_run_cleanup_prefix(ctx, lc.l_id, ctx.try_cleanups)
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: lc.l_break))
        }
        Stage1AstStmtDesc.s_continue(label: label) => {
            let lc = stage1_lower_find_loop(ctx, pos, label)
            stage1_lower_run_cleanup_prefix(ctx, lc.l_id, ctx.try_cleanups)
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: lc.l_continue))
        }
        Stage1AstStmtDesc.s_return(value: value) => {
            when value is {
                Option.some(value: e) => {
                    let r = stage1_lower_lower_expr(ctx, e)
                    when ctx.ret_type is {
                        Option.some(value: expected) => {
                            stage1_lower_check_slot_expected(ctx, s.pos,
                                "return statement", expected, r)
                        }
                        Option.none => { }
                    }
                    let saved = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                        dst: saved, src: r)))
                    stage1_lower_run_all_cleanups(ctx, ctx.try_cleanups)
                    stage1_lower_emit_join_tasks_raw(ctx)
                    when ctx.task_group is {
                        Option.some(value: _g) => {
                            let lbl = stage1_lower_get_rethrow_label(ctx)
                            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_throw(label: lbl))
                        }
                        Option.none => { }
                    }
                    stage1_lower_emit(ctx, Stage1XirInstr.i_return(value: Option.some(value: saved)))
                }
                Option.none => {
                    stage1_lower_run_all_cleanups(ctx, ctx.try_cleanups)
                    stage1_lower_emit_join_tasks_raw(ctx)
                    when ctx.task_group is {
                        Option.some(value: _g) => {
                            let lbl = stage1_lower_get_rethrow_label(ctx)
                            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_throw(label: lbl))
                        }
                        Option.none => { }
                    }
                    stage1_lower_emit(ctx, Stage1XirInstr.i_return(value: Option.none))
                }
            }
        }
        Stage1AstStmtDesc.s_throw(value: e) => {
            let v = stage1_lower_lower_expr(ctx, e)
            stage1_lower_emit_join_tasks_raw(ctx)
            when ctx.task_group is {
                Option.some(value: _g) => {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_clear_throw)
                }
                Option.none => { }
            }
            if ctx.handlers.length() > 0 then {
                let h = ctx.handlers[0]
                stage1_lower_emit(ctx, Stage1XirInstr.i_set_throw(src: v))
                stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: h))
            } else {
                stage1_lower_emit(ctx, Stage1XirInstr.i_throw(src: v))
            }
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            stage1_lower_lower_try(ctx, pos, body, catches, finally_block)
        }
        Stage1AstStmtDesc.s_concurrently(body: body) => {
            let mutable group = 0
            when ctx.task_group is {
                Option.some(value: g) => { group = g }
                Option.none => {
                    stage1_lower_fail(pos, "`concurrently` can only appear inside a function body")
                }
            }
            let fd = Stage1AstFuncDecl(
                fname: "",
                ftype_params: [],
                fparams: [],
                fret: Option.some(value: Stage1AstTyp.basic(name: "unit")),
                fbody: body,
                fmethod: false,
                fexport: false,
                fnaked: false,
                fpos: pos,
                fmodule: ctx.module_name)
            let cl = stage1_lower_lower_anon_func(ctx, pos, fd)
            let d = stage1_lower_new_slot(ctx)
            let mutable args: [integer] = [group, cl]
            stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
                dst: d, name: "_runtime_task_spawn", args: args)))
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            stage1_lower_lower_wait_any(ctx, pos, clauses)
        }
    }
}

// ---------------------------------------------------------------- context construction and collection

function stage1_lower_imports_for_module(info: Stage1LowerInfo, module_name: Option<string>) -> {string: string} {
    when module_name is {
        Option.some(value: name) => {
            when maps.get(info.module_imports, name) is {
                Option.some(value: t) => { return t }
                Option.none => { return info.imports }
            }
        }
        Option.none => { return info.imports }
    }
    return info.imports
}

function stage1_lower_make_ctx(
    info: Stage1LowerInfo,
    module_name: Option<string>,
    ret_type: Option<Stage1AstTyp>,
    box_mutable_locals: boolean,
    in_naked: boolean,
    fname: string,
    type_params: [string]) -> Stage1LowerCtx {
    let mutable imports = maps.copy(stage1_lower_imports_for_module(info, module_name))
    when module_name is {
        Option.some(value: m) => {
            if not maps.contains_key(imports, m) then {
                maps.set(imports, m, m)
            }
        }
        Option.none => { }
    }
    let mutable empty_items: [(string, Stage1LowerBinding)] = []
    let mutable scopes: [Stage1LowerScope] = [Stage1LowerScope(sc_items: empty_items)]
    let mutable slot_types: {integer: Stage1AstTyp} = {}
    let mutable slot_declared: {integer: Stage1AstTyp} = {}
    let mutable loops: [Stage1LowerLoopCtx] = []
    let mutable code: [Stage1XirInstr] = []
    let mutable handlers: [integer] = []
    let mutable try_cleanups: [Stage1LowerTryCleanup] = []
    return Stage1LowerCtx(
        info: info,
        nslots: 0,
        code: code,
        next_label: 0,
        loops: loops,
        scopes: scopes,
        slot_types: slot_types,
        slot_declared: slot_declared,
        imports: imports,
        ret_type: ret_type,
        fname: fname,
        type_params: type_params,
        module_name: module_name,
        handlers: handlers,
        try_cleanups: try_cleanups,
        rethrow_label: Option.none,
        box_mutable_locals: box_mutable_locals,
        in_naked: in_naked,
        task_group: Option.none)
}

function stage1_lower_check_decl_name(mutable info: Stage1LowerInfo, pos: Stage1AstPos, name: string) {
    if maps.contains_key(info.decl_names, name) then {
        stage1_lower_fail(pos, "`" + name + "` is declared more than once in this module")
    }
    maps.set(info.decl_names, name, pos)
}

function stage1_lower_import_alias(path: string) -> string {
    let len = path.length()
    let mutable idx = -1
    let mutable i = len - 1
    let mutable running = true
    while running and i >= 0 {
        if path[i] == '/' then {
            idx = i
            running = false
        }
        i -= 1
    }
    if idx + 1 < len then {
        return path[from idx + 1 until len]
    }
    if len == 0 then {
        return "module"
    }
    return path
}

function stage1_lower_func_with_name(fd: Stage1AstFuncDecl, new_name: string) -> Stage1AstFuncDecl {
    return Stage1AstFuncDecl(
        fname: new_name,
        ftype_params: fd.ftype_params,
        fparams: fd.fparams,
        fret: fd.fret,
        fbody: fd.fbody,
        fmethod: fd.fmethod,
        fexport: fd.fexport,
        fnaked: fd.fnaked,
        fpos: fd.fpos,
        fmodule: fd.fmodule)
}

function stage1_lower_collect_info(program: Stage1AstProgram) -> Stage1LowerInfo {
    let mutable funcs: {string: Stage1AstFuncDecl} = {}
    let mutable records: {string: Stage1LowerRecordEntry} = {}
    let mutable choices: {string: Stage1LowerChoiceEntry} = {}
    let mutable aliases: {string: Stage1AstTyp} = {}
    let mutable newtypes: {string: Stage1AstTyp} = {}
    let mutable constants: {string: Stage1LowerConstEntry} = {}
    let mutable imports: {string: string} = {}
    let mutable module_imports: {string: {string: string}} = {}
    let mutable constant_modules: {string: string} = {}
    let mutable module_exports: {string: [string]} = {}
    let mutable module_symbols: {string: [string]} = {}
    let mutable decl_names: {string: Stage1AstPos} = {}
    let mutable constant_order: [Stage1LowerConstEntry] = []
    let mutable records_meta: [Stage1XirRecordMeta] = []
    let mutable choices_meta: [Stage1XirChoiceMeta] = []
    let mutable extra_functions: [Stage1LowerExtraFunc] = []
    let mutable info = Stage1LowerInfo(
        funcs: funcs,
        records: records,
        choices: choices,
        aliases: aliases,
        newtypes: newtypes,
        constants: constants,
        constant_order: constant_order,
        imports: imports,
        module_imports: module_imports,
        constant_modules: constant_modules,
        module_exports: module_exports,
        module_symbols: module_symbols,
        type_ids: 0,
        decl_names: decl_names,
        records_meta: records_meta,
        choices_meta: choices_meta,
        extra_functions: extra_functions,
        lambda_counter: 0)
    let mutable i = 0
    while i < program.module_imports.length() {
        let (mname, pairs) = program.module_imports[i]
        let mutable tbl: {string: string} = {}
        let mutable j = 0
        while j < pairs.length() {
            let (a, p) = pairs[j]
            maps.set(tbl, a, p)
            j += 1
        }
        maps.set(info.module_imports, mname, tbl)
        i += 1
    }
    i = 0
    while i < program.constant_modules.length() {
        let (cname, mname) = program.constant_modules[i]
        maps.set(info.constant_modules, cname, mname)
        i += 1
    }
    i = 0
    while i < program.module_exports.length() {
        let (mname, exports) = program.module_exports[i]
        maps.set(info.module_exports, mname, exports)
        i += 1
    }
    i = 0
    while i < program.module_symbols.length() {
        let (mname, symbols) = program.module_symbols[i]
        maps.set(info.module_symbols, mname, symbols)
        i += 1
    }
    i = 0
    while i < program.declarations.length() {
        let decl = program.declarations[i]
        when decl is {
            Stage1AstDecl.d_module(name: _n, pos: _p) => { }
            Stage1AstDecl.d_import(path: path, alias_name: alias_opt, pos: pos) => {
                let mutable alias_name_value = stage1_lower_import_alias(path)
                when alias_opt is {
                    Option.some(value: explicit) => { alias_name_value = explicit }
                    Option.none => { }
                }
                if maps.contains_key(info.imports, alias_name_value) then {
                    stage1_lower_fail(pos,
                        "the import name `" + alias_name_value + "` is already used by another import")
                }
                maps.set(info.imports, alias_name_value, path)
            }
            Stage1AstDecl.d_function(value: fd) => {
                stage1_lower_check_decl_name(info, fd.fpos, fd.fname)
                if stage1_lower_is_builtin_name(fd.fname) then {
                    when fd.fmodule is {
                        Option.none => {
                            stage1_lower_fail(fd.fpos,
                                "`" + fd.fname + "` is a built-in name and cannot be redeclared")
                        }
                        Option.some(value: _m) => { }
                    }
                }
                maps.set(info.funcs, fd.fname, fd)
            }
            Stage1AstDecl.d_record(value: rd) => {
                stage1_lower_check_decl_name(info, rd.rec_pos, rd.rec_name)
                let id = info.type_ids
                info.type_ids = id + 1
                let mutable seen: {string: boolean} = {}
                let mutable fi = 0
                while fi < rd.rec_fields.length() {
                    let f = rd.rec_fields[fi]
                    if maps.contains_key(seen, f.fld_name) then {
                        stage1_lower_fail(f.fld_pos,
                            "field `" + f.fld_name + "` appears twice in record `" + rd.rec_name + "`")
                    }
                    maps.set(seen, f.fld_name, true)
                    fi += 1
                }
                let mutable methods: {string: Stage1AstFuncDecl} = {}
                let mutable mi = 0
                while mi < rd.rec_methods.length() {
                    let m = rd.rec_methods[mi]
                    if maps.contains_key(methods, m.fname) then {
                        stage1_lower_fail(m.fpos,
                            "method `" + m.fname + "` appears twice in record `" + rd.rec_name + "`")
                    }
                    let internal = rd.rec_name + "#" + m.fname
                    let mfd = stage1_lower_func_with_name(m, internal)
                    maps.set(methods, m.fname, mfd)
                    maps.set(info.funcs, internal, mfd)
                    mi += 1
                }
                let re = Stage1LowerRecordEntry(
                    re_name: rd.rec_name,
                    re_id: id,
                    re_fields: rd.rec_fields,
                    re_methods: methods)
                maps.set(info.records, rd.rec_name, re)
                let mutable field_names: [string] = []
                fi = 0
                while fi < rd.rec_fields.length() {
                    field_names.push(rd.rec_fields[fi].fld_name)
                    fi += 1
                }
                info.records_meta.push(Stage1XirRecordMeta(
                    rm_name: rd.rec_name, rm_id: id, rm_fields: field_names))
            }
            Stage1AstDecl.d_choice(value: cd) => {
                stage1_lower_check_decl_name(info, cd.choice_pos, cd.choice_name)
                let id = info.type_ids
                info.type_ids = id + 1
                let mutable vt: {string: Stage1LowerChoiceVariant} = {}
                let mutable seen_v: {string: boolean} = {}
                let mutable variants: [Stage1LowerChoiceVariant] = []
                let mutable vi = 0
                while vi < cd.choice_variants.length() {
                    let vd = cd.choice_variants[vi]
                    if maps.contains_key(seen_v, vd.var_name) then {
                        stage1_lower_fail(vd.var_pos,
                            "variant `" + vd.var_name + "` appears twice in choice `" + cd.choice_name + "`")
                    }
                    maps.set(seen_v, vd.var_name, true)
                    let mutable seenf: {string: boolean} = {}
                    let mutable fldi = 0
                    while fldi < vd.var_fields.length() {
                        let f = vd.var_fields[fldi]
                        if maps.contains_key(seenf, f.fld_name) then {
                            stage1_lower_fail(f.fld_pos,
                                "field `" + f.fld_name + "` appears twice in variant `"
                                + cd.choice_name + "." + vd.var_name + "`")
                        }
                        maps.set(seenf, f.fld_name, true)
                        fldi += 1
                    }
                    let cv = Stage1LowerChoiceVariant(
                        cv_name: vd.var_name, cv_id: vi, cv_fields: vd.var_fields)
                    maps.set(vt, vd.var_name, cv)
                    variants.push(cv)
                    vi += 1
                }
                let ce = Stage1LowerChoiceEntry(
                    ce_name: cd.choice_name,
                    ce_id: id,
                    ce_variants: vt,
                    ce_list: variants)
                maps.set(info.choices, cd.choice_name, ce)
                let mutable metas: [Stage1XirVariantMeta] = []
                vi = 0
                while vi < variants.length() {
                    let cv = variants[vi]
                    let mutable fnames: [string] = []
                    let mutable fi2 = 0
                    while fi2 < cv.cv_fields.length() {
                        fnames.push(cv.cv_fields[fi2].fld_name)
                        fi2 += 1
                    }
                    metas.push(Stage1XirVariantMeta(
                        vm_name: cv.cv_name, vm_id: cv.cv_id, vm_fields: fnames))
                    vi += 1
                }
                info.choices_meta.push(Stage1XirChoiceMeta(
                    cm_name: cd.choice_name, cm_id: id, cm_variants: metas))
            }
            Stage1AstDecl.d_interface(value: idf) => {
                stage1_lower_check_decl_name(info, idf.iface_pos, idf.iface_name)
            }
            Stage1AstDecl.d_newtype(name: name, type_params: _tps, ty: ty, pos: pos) => {
                stage1_lower_check_decl_name(info, pos, name)
                maps.set(info.newtypes, name, ty)
            }
            Stage1AstDecl.d_alias(name: name, type_params: _tps, ty: ty, pos: pos) => {
                stage1_lower_check_decl_name(info, pos, name)
                maps.set(info.aliases, name, ty)
            }
            Stage1AstDecl.d_constant(name: name, ty: ty, value: value, pos: pos) => {
                stage1_lower_check_decl_name(info, pos, name)
                let entry = Stage1LowerConstEntry(
                    co_name: name, co_type: ty, co_expr: value, co_pos: pos)
                maps.set(info.constants, name, entry)
                info.constant_order.push(entry)
            }
            Stage1AstDecl.d_global_asm(template: _template, pos: _pos) => { }
        }
        i += 1
    }
    return info
}

// ---------------------------------------------------------------- constant type inference

function stage1_lower_infer_const_expr_type(
    info: Stage1LowerInfo,
    env: {string: Stage1AstTyp},
    e: Stage1AstExpr) -> Option<Stage1AstTyp> {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => {
            when lit is {
                Stage1AstLiteral.int_lit(value: _n) => { return Option.some(value: Stage1AstTyp.basic(name: "integer")) }
                Stage1AstLiteral.float_lit(value: _f) => { return Option.some(value: Stage1AstTyp.basic(name: "float")) }
                Stage1AstLiteral.bool_lit(value: _b) => { return Option.some(value: Stage1AstTyp.basic(name: "boolean")) }
                Stage1AstLiteral.char_lit(value: _c) => { return Option.some(value: Stage1AstTyp.basic(name: "character")) }
                Stage1AstLiteral.string_lit(fragments: _fr) => { return Option.some(value: Stage1AstTyp.basic(name: "string")) }
                Stage1AstLiteral.raw_string_lit(value: _s) => { return Option.some(value: Stage1AstTyp.basic(name: "string")) }
                Stage1AstLiteral.none_lit => { return Option.none }
            }
        }
        Stage1AstExprDesc.e_unit => { return Option.none }
        Stage1AstExprDesc.e_var(name: n) => {
            when maps.get(env, n) is {
                Option.some(value: t) => { return Option.some(value: t) }
                Option.none => {
                    when maps.get(info.constants, n) is {
                        Option.some(value: entry) => { return entry.co_type }
                        Option.none => { return Option.none }
                    }
                }
            }
        }
        Stage1AstExprDesc.e_as(value: _a, ty: ty) => { return Option.some(value: ty) }
        Stage1AstExprDesc.e_channel_new(elem: elem, direction: dir) => {
            return Option.some(value: Stage1AstTyp.channel_of(elem: elem, direction: dir))
        }
        Stage1AstExprDesc.e_inline_asm(value: _ia) => {
            return Option.some(value: stage1_lower_typ_basic("unit"))
        }
        Stage1AstExprDesc.e_unary(op: op, operand: a) => {
            if op == "not" then { return Option.some(value: Stage1AstTyp.basic(name: "boolean")) }
            if op == "~" then { return Option.some(value: Stage1AstTyp.basic(name: "integer")) }
            if op == "-" or op == "+" then {
                return stage1_lower_infer_const_expr_type(info, env, a)
            }
            return Option.none
        }
        Stage1AstExprDesc.e_binary(op: op, left: a, right: b) => {
            if (op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">"
                or op == ">=" or op == "and" or op == "or" or op == "in") then {
                return Option.some(value: Stage1AstTyp.basic(name: "boolean"))
            }
            if op == "+" or op == "-" or op == "*" or op == "/" or op == "%" then {
                let ta = stage1_lower_infer_const_expr_type(info, env, a)
                let tb = stage1_lower_infer_const_expr_type(info, env, b)
                let mutable both_int = false
                let mutable both_float = false
                let mutable both_string = false
                when ta is {
                    Option.some(value: tv) => {
                        when tv is {
                            Stage1AstTyp.basic(name: an) => {
                                when tb is {
                                    Option.some(value: tv2) => {
                                        when tv2 is {
                                            Stage1AstTyp.basic(name: bn) => {
                                                if an == "integer" and bn == "integer" then { both_int = true }
                                                if an == "float" and bn == "float" then { both_float = true }
                                                if op == "+" and an == "string" and bn == "string" then { both_string = true }
                                            }
                                            _ => { }
                                        }
                                    }
                                    Option.none => { }
                                }
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
                if both_int then { return Option.some(value: Stage1AstTyp.basic(name: "integer")) }
                if both_float then { return Option.some(value: Stage1AstTyp.basic(name: "float")) }
                if both_string then { return Option.some(value: Stage1AstTyp.basic(name: "string")) }
                return Option.none
            }
            if op == "&" or op == "|" or op == "^" or op == "<<" or op == ">>" then {
                return Option.some(value: Stage1AstTyp.basic(name: "integer"))
            }
            return Option.none
        }
        Stage1AstExprDesc.e_call(callee: callee, args: _args) => {
            when callee.desc is {
                Stage1AstExprDesc.e_var(name: n) => {
                    when maps.get(info.funcs, n) is {
                        Option.some(value: fd) => {
                            when fd.fret is {
                                Option.some(value: t) => {
                                    if not stage1_lower_typ_is_infer(t) then {
                                        return Option.some(value: t)
                                    }
                                }
                                Option.none => { }
                            }
                        }
                        Option.none => { }
                    }
                }
                _ => { }
            }
            return Option.none
        }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_infer_constant_types(mutable info: Stage1LowerInfo) {
    let mutable env: {string: Stage1AstTyp} = {}
    let mutable order: [Stage1LowerConstEntry] = []
    let mutable i = 0
    while i < info.constant_order.length() {
        let entry = info.constant_order[i]
        let mutable ty = entry.co_type
        when entry.co_type is {
            Option.some(value: _t) => { }
            Option.none => {
                ty = stage1_lower_infer_const_expr_type(info, env, entry.co_expr)
            }
        }
        when ty is {
            Option.some(value: t) => { maps.set(env, entry.co_name, t) }
            Option.none => { }
        }
        let updated = Stage1LowerConstEntry(
            co_name: entry.co_name,
            co_type: ty,
            co_expr: entry.co_expr,
            co_pos: entry.co_pos)
        maps.set(info.constants, entry.co_name, updated)
        order.push(updated)
        i += 1
    }
    info.constant_order = order
}

function stage1_lower_const_refs_expr(
    info: Stage1LowerInfo,
    mutable acc: [(string, Stage1AstPos)],
    e: Stage1AstExpr) {
    when e.desc is {
        Stage1AstExprDesc.e_var(name: n) => {
            if maps.contains_key(info.constants, n) then {
                acc.push((n, e.pos))
            }
        }
        Stage1AstExprDesc.e_lit(lit: lit) => {
            when lit is {
                Stage1AstLiteral.string_lit(fragments: frags) => {
                    let mutable i = 0
                    while i < frags.length() {
                        when frags[i] is {
                            Stage1AstStrFrag.str_lit(text: _t) => { }
                            Stage1AstStrFrag.str_interp(expr: sub) => {
                                stage1_lower_const_refs_expr(info, acc, sub)
                            }
                        }
                        i += 1
                    }
                }
                _ => { }
            }
        }
        Stage1AstExprDesc.e_unit => { }
        Stage1AstExprDesc.e_self => { }
        Stage1AstExprDesc.e_unary(op: _op, operand: a) => {
            stage1_lower_const_refs_expr(info, acc, a)
        }
        Stage1AstExprDesc.e_is(value: a, ty: _ty) => {
            stage1_lower_const_refs_expr(info, acc, a)
        }
        Stage1AstExprDesc.e_as(value: a, ty: _ty) => {
            stage1_lower_const_refs_expr(info, acc, a)
        }
        Stage1AstExprDesc.e_binary(op: _op, left: a, right: b) => {
            stage1_lower_const_refs_expr(info, acc, a)
            stage1_lower_const_refs_expr(info, acc, b)
        }
        Stage1AstExprDesc.e_range(start: a, stop: b, inclusive: _inc) => {
            stage1_lower_const_refs_expr(info, acc, a)
            stage1_lower_const_refs_expr(info, acc, b)
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            let mutable skip_callee = false
            when callee.desc is {
                Stage1AstExprDesc.e_var(name: _n) => { skip_callee = true }
                _ => { }
            }
            if not skip_callee then {
                stage1_lower_const_refs_expr(info, acc, callee)
            }
            let mutable i = 0
            while i < args.length() {
                stage1_lower_const_refs_expr(info, acc, args[i].arg_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: _n, args: args) => {
            stage1_lower_const_refs_expr(info, acc, recv)
            let mutable i = 0
            while i < args.length() {
                stage1_lower_const_refs_expr(info, acc, args[i].arg_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: _n) => {
            stage1_lower_const_refs_expr(info, acc, recv)
        }
        Stage1AstExprDesc.e_index(target: target, index: index) => {
            stage1_lower_const_refs_expr(info, acc, target)
            stage1_lower_const_refs_expr(info, acc, index)
        }
        Stage1AstExprDesc.e_slice(target: target, start_kind: start_kind, stop_kind: stop_kind) => {
            stage1_lower_const_refs_expr(info, acc, target)
            when start_kind is {
                Stage1AstSliceStart.slice_start_omitted => { }
                Stage1AstSliceStart.slice_start_from(value: x) => {
                    stage1_lower_const_refs_expr(info, acc, x)
                }
            }
            when stop_kind is {
                Stage1AstSliceStop.slice_stop_omitted => { }
                Stage1AstSliceStop.slice_stop_until(value: x) => {
                    stage1_lower_const_refs_expr(info, acc, x)
                }
                Stage1AstSliceStop.slice_stop_through(value: x) => {
                    stage1_lower_const_refs_expr(info, acc, x)
                }
            }
        }
        Stage1AstExprDesc.e_list(items: items) => {
            let mutable i = 0
            while i < items.length() {
                stage1_lower_const_refs_expr(info, acc, items[i])
                i += 1
            }
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                stage1_lower_const_refs_expr(info, acc, items[i])
                i += 1
            }
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable i = 0
            while i < entries.length() {
                stage1_lower_const_refs_expr(info, acc, entries[i].map_key)
                stage1_lower_const_refs_expr(info, acc, entries[i].map_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_anon_func(value: _fd) => { }
        Stage1AstExprDesc.e_channel_new(elem: _ty, direction: _dir) => { }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            let mutable i = 0
            while i < ia.ia_outputs.length() {
                stage1_lower_const_refs_expr(info, acc, ia.ia_outputs[i].ao_expr)
                i += 1
            }
            i = 0
            while i < ia.ia_inputs.length() {
                stage1_lower_const_refs_expr(info, acc, ia.ia_inputs[i].ao_expr)
                i += 1
            }
        }
    }
}

function stage1_lower_lower_constants(info: Stage1LowerInfo) -> (integer, [Stage1XirInstr]) {
    let mutable empty_params: [string] = []
    let mutable ctx = stage1_lower_make_ctx(
        info, Option.none, Option.none, false, false, "$init", empty_params)
    let mutable defined: {string: boolean} = {}
    let mutable i = 0
    while i < info.constant_order.length() {
        let entry = info.constant_order[i]
        when maps.get(info.constant_modules, entry.co_name) is {
            Option.some(value: mname) => {
                ctx.imports = stage1_lower_imports_for_module(info, Option.some(value: mname))
            }
            Option.none => { ctx.imports = info.imports }
        }
        let mutable refs: [(string, Stage1AstPos)] = []
        stage1_lower_const_refs_expr(info, refs, entry.co_expr)
        let mutable ri = 0
        while ri < refs.length() {
            let (rname, _rpos) = refs[ri]
            if rname == entry.co_name then {
                stage1_lower_fail(entry.co_pos,
                    "constant `" + entry.co_name + "` cannot refer to itself")
            } else if not maps.contains_key(defined, rname) then {
                stage1_lower_fail(entry.co_pos,
                    "constant `" + entry.co_name + "` refers to `" + rname
                    + "` before it is defined; move `" + rname + "` before `" + entry.co_name + "`")
            }
            ri += 1
        }
        let slot = stage1_lower_lower_expr(ctx, entry.co_expr)
        stage1_lower_emit(ctx, Stage1XirInstr.i_set_global(payload: Stage1XirSetGlobal(
            name: entry.co_name, src: slot)))
        maps.set(defined, entry.co_name, true)
        i += 1
    }
    let mutable init_slots = ctx.nslots
    if init_slots < 1 then {
        init_slots = 1
    }
    return (init_slots, ctx.code)
}

// ---------------------------------------------------------------- slot kind inference

function stage1_lower_inferred_basic(name: string) -> Stage1LowerInferred {
    return Stage1LowerInferred.iknown(ty: Stage1AstTyp.basic(name: name))
}

function stage1_lower_inferred_equal(a: Stage1LowerInferred, b: Stage1LowerInferred) -> boolean {
    when a is {
        Stage1LowerInferred.ibottom => {
            when b is {
                Stage1LowerInferred.ibottom => { return true }
                _ => { return false }
            }
        }
        Stage1LowerInferred.itop => {
            when b is {
                Stage1LowerInferred.itop => { return true }
                _ => { return false }
            }
        }
        Stage1LowerInferred.iknown(ty: x) => {
            when b is {
                Stage1LowerInferred.iknown(ty: y) => { return stage1_lower_typ_equal(x, y) }
                _ => { return false }
            }
        }
    }
    return false
}

function stage1_lower_inferred_is_bottom(v: Stage1LowerInferred) -> boolean {
    when v is {
        Stage1LowerInferred.ibottom => { return true }
        _ => { return false }
    }
    return false
}

function stage1_lower_copy_inferred(items: [Stage1LowerInferred]) -> [Stage1LowerInferred] {
    let mutable out: [Stage1LowerInferred] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_lower_join_elem_type(a: Stage1AstTyp, b: Stage1AstTyp) -> Stage1AstTyp {
    if stage1_lower_typ_is_infer(a) then {
        return b
    }
    if stage1_lower_typ_is_infer(b) then {
        return a
    }
    if stage1_lower_typ_equal(a, b) then {
        return a
    }
    return Stage1AstTyp.infer
}

function stage1_lower_join_known_type(a: Stage1AstTyp, b: Stage1AstTyp) -> Option<Stage1AstTyp> {
    if stage1_lower_typ_equal(a, b) then {
        return Option.some(value: a)
    }
    when a is {
        Stage1AstTyp.list_of(elem: x) => {
            when b is {
                Stage1AstTyp.list_of(elem: y) => {
                    return Option.some(value: Stage1AstTyp.list_of(
                        elem: stage1_lower_join_elem_type(x, y)))
                }
                _ => { }
            }
        }
        Stage1AstTyp.array_of(elem: x, length: nx) => {
            when b is {
                Stage1AstTyp.array_of(elem: y, length: ny) => {
                    if nx == ny then {
                        return Option.some(value: Stage1AstTyp.array_of(
                            elem: stage1_lower_join_elem_type(x, y), length: nx))
                    }
                }
                _ => { }
            }
        }
        Stage1AstTyp.map_of(key: k1, value: v1) => {
            when b is {
                Stage1AstTyp.map_of(key: k2, value: v2) => {
                    return Option.some(value: Stage1AstTyp.map_of(
                        key: stage1_lower_join_elem_type(k1, k2),
                        value: stage1_lower_join_elem_type(v1, v2)))
                }
                _ => { }
            }
        }
        Stage1AstTyp.tuple_of(items: xs) => {
            when b is {
                Stage1AstTyp.tuple_of(items: ys) => {
                    if xs.length() == ys.length() then {
                        let mutable ts: [Stage1AstTyp] = []
                        let mutable i = 0
                        while i < xs.length() {
                            ts.push(stage1_lower_join_elem_type(xs[i], ys[i]))
                            i += 1
                        }
                        return Option.some(value: Stage1AstTyp.tuple_of(items: ts))
                    }
                }
                _ => { }
            }
        }
        _ => { }
    }
    return Option.none
}

function stage1_lower_join_inferred(a: Stage1LowerInferred, b: Stage1LowerInferred) -> Stage1LowerInferred {
    when a is {
        Stage1LowerInferred.ibottom => { return b }
        Stage1LowerInferred.itop => { return Stage1LowerInferred.itop }
        Stage1LowerInferred.iknown(ty: x) => {
            when b is {
                Stage1LowerInferred.ibottom => { return a }
                Stage1LowerInferred.itop => { return Stage1LowerInferred.itop }
                Stage1LowerInferred.iknown(ty: y) => {
                    when stage1_lower_join_known_type(x, y) is {
                        Option.some(value: z) => { return Stage1LowerInferred.iknown(ty: z) }
                        Option.none => { return Stage1LowerInferred.itop }
                    }
                }
            }
        }
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_inferred_get(types: [Stage1LowerInferred], n: integer, slot: integer) -> Stage1LowerInferred {
    if slot >= 0 and slot < n then {
        return types[slot]
    }
    return Stage1LowerInferred.ibottom
}

function stage1_lower_inferred_add(mutable next: [Stage1LowerInferred], n: integer, slot: integer, inf: Stage1LowerInferred) {
    if slot >= 0 and slot < n then {
        next[slot] = stage1_lower_join_inferred(next[slot], inf)
    }
}

function stage1_lower_binary_result(op: string, ta: Stage1LowerInferred, tb: Stage1LowerInferred) -> Stage1LowerInferred {
    if (op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">"
        or op == ">=" or op == "in" or op == "and" or op == "or") then {
        return stage1_lower_inferred_basic("boolean")
    }
    if op == "+" or op == "-" or op == "*" or op == "/" or op == "%" then {
        if stage1_lower_inferred_is_bottom(ta) or stage1_lower_inferred_is_bottom(tb) then {
            return Stage1LowerInferred.ibottom
        }
        let mutable x = ""
        let mutable y = ""
        let mutable both_basic = true
        when ta is {
            Stage1LowerInferred.iknown(ty: t1) => {
                when t1 is {
                    Stage1AstTyp.basic(name: n1) => { x = n1 }
                    _ => { both_basic = false }
                }
            }
            _ => { both_basic = false }
        }
        when tb is {
            Stage1LowerInferred.iknown(ty: t2) => {
                when t2 is {
                    Stage1AstTyp.basic(name: n2) => { y = n2 }
                    _ => { both_basic = false }
                }
            }
            _ => { both_basic = false }
        }
        if both_basic and x == y and (x == "integer" or x == "float" or (op == "+" and x == "string")) then {
            return Stage1LowerInferred.iknown(ty: Stage1AstTyp.basic(name: x))
        }
        return Stage1LowerInferred.itop
    }
    if op == "&" or op == "|" or op == "^" or op == "<<" or op == ">>" then {
        return stage1_lower_inferred_basic("integer")
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_index_result(obj: Stage1LowerInferred) -> Stage1LowerInferred {
    when obj is {
        Stage1LowerInferred.ibottom => { return Stage1LowerInferred.ibottom }
        Stage1LowerInferred.itop => { return Stage1LowerInferred.itop }
        Stage1LowerInferred.iknown(ty: t) => {
            when t is {
                Stage1AstTyp.list_of(elem: e) => {
                    if stage1_lower_typ_is_infer(e) then {
                        return Stage1LowerInferred.itop
                    }
                    return Stage1LowerInferred.iknown(ty: e)
                }
                Stage1AstTyp.array_of(elem: e, length: _l) => {
                    if stage1_lower_typ_is_infer(e) then {
                        return Stage1LowerInferred.itop
                    }
                    return Stage1LowerInferred.iknown(ty: e)
                }
                Stage1AstTyp.map_of(key: _k, value: v) => {
                    if stage1_lower_typ_is_infer(v) then {
                        return Stage1LowerInferred.itop
                    }
                    return Stage1LowerInferred.iknown(ty: v)
                }
                Stage1AstTyp.basic(name: bn) => {
                    if bn == "string" then {
                        return stage1_lower_inferred_basic("character")
                    }
                    return Stage1LowerInferred.itop
                }
                _ => { return Stage1LowerInferred.itop }
            }
        }
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_inferred_type_of_test(info: Stage1LowerInfo, tt: Stage1XirTypetest) -> Stage1LowerInferred {
    when tt is {
        Stage1XirTypetest.tt_integer => { return stage1_lower_inferred_basic("integer") }
        Stage1XirTypetest.tt_float => { return stage1_lower_inferred_basic("float") }
        Stage1XirTypetest.tt_boolean => { return stage1_lower_inferred_basic("boolean") }
        Stage1XirTypetest.tt_character => { return stage1_lower_inferred_basic("character") }
        Stage1XirTypetest.tt_string => { return stage1_lower_inferred_basic("string") }
        Stage1XirTypetest.tt_unit => { return stage1_lower_inferred_basic("unit") }
        Stage1XirTypetest.tt_none => { return stage1_lower_inferred_basic("none") }
        Stage1XirTypetest.tt_list => {
            return Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: Stage1AstTyp.infer))
        }
        Stage1XirTypetest.tt_map => {
            return Stage1LowerInferred.iknown(ty: Stage1AstTyp.map_of(
                key: Stage1AstTyp.infer, value: Stage1AstTyp.infer))
        }
        Stage1XirTypetest.tt_record(id: tid) => {
            when stage1_lower_record_by_id(info, tid) is {
                Option.some(value: re) => {
                    return Stage1LowerInferred.iknown(ty: Stage1AstTyp.named(name: re.re_name, args: []))
                }
                Option.none => { return Stage1LowerInferred.itop }
            }
        }
        Stage1XirTypetest.tt_choice(id: cid) => {
            when stage1_lower_choice_name_by_id(info, cid) is {
                Option.some(value: cname) => {
                    return Stage1LowerInferred.iknown(ty: Stage1AstTyp.named(name: cname, args: []))
                }
                Option.none => { return Stage1LowerInferred.itop }
            }
        }
        Stage1XirTypetest.tt_tuple => { return Stage1LowerInferred.itop }
        Stage1XirTypetest.tt_any => { return Stage1LowerInferred.itop }
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_list_constraint(
    mutable next: [Stage1LowerInferred],
    n: integer,
    types: [Stage1LowerInferred],
    container: integer,
    value_type: Stage1LowerInferred) {
    let cv = stage1_lower_inferred_get(types, n, container)
    let mutable is_list = false
    when cv is {
        Stage1LowerInferred.iknown(ty: ct) => {
            when ct is {
                Stage1AstTyp.list_of(elem: _e) => { is_list = true }
                _ => { }
            }
        }
        _ => { }
    }
    if is_list then {
        when value_type is {
            Stage1LowerInferred.iknown(ty: vt) => {
                stage1_lower_inferred_add(next, n, container,
                    Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: vt)))
            }
            Stage1LowerInferred.itop => {
                stage1_lower_inferred_add(next, n, container,
                    Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: Stage1AstTyp.infer)))
            }
            Stage1LowerInferred.ibottom => { }
        }
    }
}

function stage1_lower_inferred_builtin_result(
    name: string,
    types: [Stage1LowerInferred],
    n: integer,
    slots: [integer]) -> Stage1LowerInferred {
    if name == "argument_integer" or name == "parse_integer" or name == "length" or name == "strings.length" then {
        return stage1_lower_inferred_basic("integer")
    }
    if (name == "argument_string" or name == "format_fixed" or name == "strings.fixed"
        or name == "strings.pad_left" or name == "strings.join" or name == "read_stdin_all"
        or name == "_runtime_format_scientific" or name == "_runtime_format_fixed") then {
        return stage1_lower_inferred_basic("string")
    }
    if (name == "sqrt" or name == "clock_seconds" or name == "_runtime_math_floor"
        or name == "_runtime_math_ceil" or name == "_runtime_math_round"
        or name == "_runtime_math_trunc" or name == "_runtime_math_pow"
        or name == "_runtime_math_exp" or name == "_runtime_math_log"
        or name == "_runtime_math_log10" or name == "_runtime_math_sin"
        or name == "_runtime_math_cos" or name == "_runtime_math_tan"
        or name == "_runtime_math_asin" or name == "_runtime_math_acos"
        or name == "_runtime_math_atan" or name == "_runtime_math_atan2"
        or name == "_runtime_math_hypot") then {
        return stage1_lower_inferred_basic("float")
    }
    if (name == "_runtime_math_is_nan" or name == "_runtime_math_is_finite"
        or name == "_runtime_math_is_infinite") then {
        return stage1_lower_inferred_basic("boolean")
    }
    if (name == "_runtime_math_wrapping_add" or name == "_runtime_math_wrapping_sub"
        or name == "_runtime_math_wrapping_mul" or name == "_runtime_math_wrapping_negate"
        or name == "_runtime_bytes_length" or name == "_runtime_bytes_get") then {
        return stage1_lower_inferred_basic("integer")
    }
    if (name == "_runtime_bytes_set" or name == "_runtime_bytes_clear"
        or name == "_runtime_bytes_append_byte" or name == "_runtime_bytes_append_bytes"
        or name == "_runtime_bytes_append_string") then {
        return stage1_lower_inferred_basic("unit")
    }
    if name == "print" or name == "write_string" or name == "exit_program" or name == "_runtime_fail" then {
        return stage1_lower_inferred_basic("unit")
    }
    if name == "abs" then {
        if slots.length() > 0 then {
            return stage1_lower_inferred_get(types, n, slots[0])
        }
        return Stage1LowerInferred.itop
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_inferred_method_result(name: string) -> Stage1LowerInferred {
    if name == "length" then {
        return stage1_lower_inferred_basic("integer")
    }
    if name == "to_string" then {
        return stage1_lower_inferred_basic("string")
    }
    if name == "contains" then {
        return stage1_lower_inferred_basic("boolean")
    }
    if (name == "push" or name == "clear" or name == "append" or name == "append_string"
        or name == "append_integer" or name == "append_char" or name == "append_byte") then {
        return stage1_lower_inferred_basic("unit")
    }
    if name == "keys" or name == "values" then {
        return Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: Stage1AstTyp.infer))
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_infer_slot_kinds(
    info: Stage1LowerInfo,
    declared: {integer: Stage1AstTyp},
    nslots: integer,
    body: [Stage1XirInstr]) -> [Stage1XirScalarKind] {
    let mutable n = nslots
    if n < 1 then {
        n = 1
    }
    let mutable seed: [Stage1LowerInferred] = []
    let mutable si = 0
    while si < n {
        seed.push(Stage1LowerInferred.ibottom)
        si += 1
    }
    let keys = maps.keys(declared)
    let mutable ki = 0
    while ki < keys.length() {
        let slot = keys[ki]
        when maps.get(declared, slot) is {
            Option.some(value: ty) => {
                if slot >= 0 and slot < n and not stage1_lower_typ_is_infer(ty) then {
                    seed[slot] = stage1_lower_join_inferred(seed[slot],
                        Stage1LowerInferred.iknown(ty: ty))
                }
            }
            Option.none => { }
        }
        ki += 1
    }
    let mutable types = stage1_lower_copy_inferred(seed)
    let mutable result = stage1_lower_copy_inferred(seed)
    let mutable iter = 0
    let mutable keep_running = true
    while keep_running {
        let mutable next = stage1_lower_copy_inferred(seed)
        let mutable bi = 0
        while bi < body.length() {
            let instr = body[bi]
            when instr is {
                Stage1XirInstr.i_const_int(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("integer"))
                }
                Stage1XirInstr.i_const_char(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("character"))
                }
                Stage1XirInstr.i_const_float_bits(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("float"))
                }
                Stage1XirInstr.i_const_bool(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("boolean"))
                }
                Stage1XirInstr.i_const_string(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("string"))
                }
                Stage1XirInstr.i_const_unit(dst: d) => {
                    stage1_lower_inferred_add(next, n, d, stage1_lower_inferred_basic("unit"))
                }
                Stage1XirInstr.i_const_none(dst: d) => {
                    stage1_lower_inferred_add(next, n, d, stage1_lower_inferred_basic("none"))
                }
                Stage1XirInstr.i_move(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_inferred_get(types, n, p.src))
                }
                Stage1XirInstr.i_unary(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    if p.op == "not" then {
                        res = stage1_lower_inferred_basic("boolean")
                    } else if p.op == "-" or p.op == "+" then {
                        res = stage1_lower_inferred_get(types, n, p.src)
                    } else if p.op == "~" then {
                        res = stage1_lower_inferred_basic("integer")
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_binary(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_binary_result(p.op,
                            stage1_lower_inferred_get(types, n, p.left),
                            stage1_lower_inferred_get(types, n, p.right)))
                }
                Stage1XirInstr.i_make_range(payload: _p) => {
                    stage1_lower_inferred_add(next, n, _p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_make_list(payload: p) => {
                    let mutable elem = Stage1AstTyp.infer
                    let mutable xi = 0
                    while xi < p.items.length() {
                        when stage1_lower_inferred_get(types, n, p.items[xi]) is {
                            Stage1LowerInferred.ibottom => { }
                            Stage1LowerInferred.iknown(ty: t) => {
                                elem = stage1_lower_join_elem_type(elem, t)
                            }
                            Stage1LowerInferred.itop => { elem = Stage1AstTyp.infer }
                        }
                        xi += 1
                    }
                    stage1_lower_inferred_add(next, n, p.dst,
                        Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: elem)))
                }
                Stage1XirInstr.i_make_map(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        Stage1LowerInferred.iknown(ty: Stage1AstTyp.map_of(
                            key: Stage1AstTyp.infer, value: Stage1AstTyp.infer)))
                }
                Stage1XirInstr.i_make_tuple(payload: p) => {
                    let mutable ts: [Stage1AstTyp] = []
                    let mutable xi = 0
                    while xi < p.items.length() {
                        when stage1_lower_inferred_get(types, n, p.items[xi]) is {
                            Stage1LowerInferred.iknown(ty: t) => { ts.push(t) }
                            Stage1LowerInferred.ibottom => { ts.push(Stage1AstTyp.infer) }
                            Stage1LowerInferred.itop => { ts.push(Stage1AstTyp.infer) }
                        }
                        xi += 1
                    }
                    stage1_lower_inferred_add(next, n, p.dst,
                        Stage1LowerInferred.iknown(ty: Stage1AstTyp.tuple_of(items: ts)))
                }
                Stage1XirInstr.i_index_get(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_index_result(stage1_lower_inferred_get(types, n, p.obj)))
                }
                Stage1XirInstr.i_typed_index_get(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_index_result(stage1_lower_inferred_get(types, n, p.obj)))
                }
                Stage1XirInstr.i_index_set(payload: p) => {
                    stage1_lower_list_constraint(next, n, types, p.obj,
                        stage1_lower_inferred_get(types, n, p.value))
                }
                Stage1XirInstr.i_typed_index_set(payload: p) => {
                    stage1_lower_list_constraint(next, n, types, p.obj,
                        stage1_lower_inferred_get(types, n, p.value))
                }
                Stage1XirInstr.i_typed_string_get(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_inferred_get(types, n, p.obj) is {
                        Stage1LowerInferred.ibottom => { res = Stage1LowerInferred.ibottom }
                        Stage1LowerInferred.iknown(ty: t) => {
                            if stage1_lower_typ_is_basic(t, "string") then {
                                res = stage1_lower_inferred_basic("character")
                            } else {
                                res = Stage1LowerInferred.itop
                            }
                        }
                        Stage1LowerInferred.itop => { res = Stage1LowerInferred.itop }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_typed_list_length(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("integer"))
                }
                Stage1XirInstr.i_typed_builder_clear(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("unit"))
                }
                Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("unit"))
                }
                Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("string"))
                }
                Stage1XirInstr.i_slice_get(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_inferred_get(types, n, p.obj) is {
                        Stage1LowerInferred.ibottom => { res = Stage1LowerInferred.ibottom }
                        Stage1LowerInferred.iknown(ty: t) => {
                            when t is {
                                Stage1AstTyp.basic(name: bn) => {
                                    if bn == "string" then {
                                        res = stage1_lower_inferred_basic("string")
                                    } else {
                                        res = Stage1LowerInferred.itop
                                    }
                                }
                                Stage1AstTyp.list_of(elem: e) => {
                                    res = Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: e))
                                }
                                Stage1AstTyp.array_of(elem: e, length: _l) => {
                                    res = Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: e))
                                }
                                _ => { res = Stage1LowerInferred.itop }
                            }
                        }
                        Stage1LowerInferred.itop => { res = Stage1LowerInferred.itop }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_field_get(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_member_get(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_field_set(payload: _p) => { }
                Stage1XirInstr.i_member_set(payload: _p) => { }
                Stage1XirInstr.i_typed_field_set(payload: _p) => { }
                Stage1XirInstr.i_typed_field_get(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_record_field_type_by_id(info, p.record_id, p.index) is {
                        Option.some(value: t) => {
                            if not stage1_lower_typ_is_infer(t) then {
                                res = Stage1LowerInferred.iknown(ty: t)
                            }
                        }
                        Option.none => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_record_new(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_record_by_id(info, p.record_id) is {
                        Option.some(value: re) => {
                            res = Stage1LowerInferred.iknown(ty: Stage1AstTyp.named(name: re.re_name, args: []))
                        }
                        Option.none => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_choice_new(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_choice_name_by_id(info, p.choice_id) is {
                        Option.some(value: cname) => {
                            res = Stage1LowerInferred.iknown(ty: Stage1AstTyp.named(name: cname, args: []))
                        }
                        Option.none => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_choice_test(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("boolean"))
                }
                Stage1XirInstr.i_is_type(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("boolean"))
                }
                Stage1XirInstr.i_tuple_get(payload: p) => {
                    let objv = stage1_lower_inferred_get(types, n, p.obj)
                    let mutable res = Stage1LowerInferred.itop
                    when objv is {
                        Stage1LowerInferred.ibottom => { res = Stage1LowerInferred.ibottom }
                        Stage1LowerInferred.itop => { res = Stage1LowerInferred.itop }
                        Stage1LowerInferred.iknown(ty: t) => {
                            when t is {
                                Stage1AstTyp.tuple_of(items: ts) => {
                                    if p.index >= 0 and p.index < ts.length() then {
                                        let et = ts[p.index]
                                        if not stage1_lower_typ_is_infer(et) then {
                                            res = Stage1LowerInferred.iknown(ty: et)
                                        } else {
                                            res = Stage1LowerInferred.itop
                                        }
                                    } else {
                                        res = Stage1LowerInferred.itop
                                    }
                                }
                                _ => { res = Stage1LowerInferred.itop }
                            }
                        }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_call(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when maps.get(info.funcs, p.name) is {
                        Option.some(value: fd) => {
                            res = stage1_lower_inferred_basic("unit")
                            when fd.fret is {
                                Option.some(value: t) => {
                                    if not stage1_lower_typ_is_infer(t) then {
                                        res = Stage1LowerInferred.iknown(ty: t)
                                    }
                                }
                                Option.none => { }
                            }
                        }
                        Option.none => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_call_closure(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_inferred_get(types, n, p.fn) is {
                        Stage1LowerInferred.iknown(ty: t) => {
                            when t is {
                                Stage1AstTyp.func_of(args: _a, ret: r) => {
                                    if not stage1_lower_typ_is_infer(r) then {
                                        res = Stage1LowerInferred.iknown(ty: r)
                                    }
                                }
                                _ => { }
                            }
                        }
                        _ => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_builtin(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_inferred_builtin_result(p.name, types, n, p.args))
                }
                Stage1XirInstr.i_inline_asm(payload: _p) => { }
                Stage1XirInstr.i_method_call(payload: p) => {
                    if p.name == "push" and p.args.length() == 1 then {
                        stage1_lower_list_constraint(next, n, types, p.receiver,
                            stage1_lower_inferred_get(types, n, p.args[0]))
                    }
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_inferred_method_result(p.name))
                }
                Stage1XirInstr.i_as_type(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_inferred_type_of_test(info, p.ty))
                }
                Stage1XirInstr.i_to_string_value(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("string"))
                }
                Stage1XirInstr.i_concat_string(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("string"))
                }
                Stage1XirInstr.i_get_global(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when maps.get(info.constants, p.name) is {
                        Option.some(value: entry) => {
                            when entry.co_type is {
                                Option.some(value: t) => {
                                    if not stage1_lower_typ_is_infer(t) then {
                                        res = Stage1LowerInferred.iknown(ty: t)
                                    }
                                }
                                Option.none => { }
                            }
                        }
                        Option.none => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_box_new(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_box_get(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_channel_new(dst: d) => {
                    stage1_lower_inferred_add(next, n, d, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_channel_send(payload: _p) => { }
                Stage1XirInstr.i_channel_receive(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_get_thrown(dst: d) => {
                    stage1_lower_inferred_add(next, n, d, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_iter_new(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_iter_step(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("boolean"))
                    stage1_lower_inferred_add(next, n, p.key, Stage1LowerInferred.itop)
                    stage1_lower_inferred_add(next, n, p.value, Stage1LowerInferred.itop)
                }
                _ => { }
            }
            bi += 1
        }
        let mutable same = true
        let mutable ci = 0
        while ci < n {
            if not stage1_lower_inferred_equal(next[ci], types[ci]) then {
                same = false
            }
            ci += 1
        }
        if same or iter >= 500 then {
            result = next
            keep_running = false
        } else {
            types = stage1_lower_copy_inferred(next)
            iter += 1
        }
    }
    let mutable kinds: [Stage1XirScalarKind] = []
    let mutable oi = 0
    while oi < result.length() {
        when result[oi] is {
            Stage1LowerInferred.iknown(ty: t) => {
                kinds.push(stage1_lower_scalar_kind_of_typ(t))
            }
            Stage1LowerInferred.ibottom => { kinds.push(Stage1XirScalarKind.sk_unknown) }
            Stage1LowerInferred.itop => { kinds.push(Stage1XirScalarKind.sk_unknown) }
        }
        oi += 1
    }
    return kinds
}

// ---------------------------------------------------------------- function and program lowering

function stage1_lower_drop_strings(items: [string], count: integer) -> [string] {
    let mutable out: [string] = []
    let mutable start = 0
    if count > 0 then {
        start = count
    }
    let mutable i = start
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_lower_lower_function(
    info: Stage1LowerInfo,
    self_record: Option<Stage1LowerRecordEntry>,
    capture_count: integer,
    capture_boxed: [boolean],
    fd: Stage1AstFuncDecl) -> Stage1XirFunc {
    let imports = stage1_lower_imports_for_module(info, fd.fmodule)
    let mutable nparams: [Stage1AstParam] = []
    let mutable ni = 0
    while ni < fd.fparams.length() {
        let p = fd.fparams[ni]
        let nty = stage1_lower_normalize_qualified_type(
            info, imports, fd.fmodule, fd.fpos, p.ptype)
        nparams.push(Stage1AstParam(
            pname: p.pname,
            ptype: nty,
            pdefault: p.pdefault,
            pmutable: p.pmutable,
            pself: p.pself,
            ppos: p.ppos))
        ni += 1
    }
    let mutable nret: Option<Stage1AstTyp> = Option.none
    when fd.fret is {
        Option.some(value: t) => {
            nret = Option.some(value: stage1_lower_normalize_qualified_type(
                info, imports, fd.fmodule, fd.fpos, t))
        }
        Option.none => { }
    }
    let nfd = Stage1AstFuncDecl(
        fname: fd.fname,
        ftype_params: fd.ftype_params,
        fparams: nparams,
        fret: nret,
        fbody: fd.fbody,
        fmethod: fd.fmethod,
        fexport: fd.fexport,
        fnaked: fd.fnaked,
        fpos: fd.fpos,
        fmodule: fd.fmodule)
    let box_mutable_locals =
        stage1_lower_block_has_anon(nfd.fbody) or stage1_lower_block_has_concurrently(nfd.fbody)
    let mutable ctx = stage1_lower_make_ctx(
        info, nfd.fmodule, nret, box_mutable_locals, nfd.fnaked,
        nfd.fname, nfd.ftype_params)
    if nfd.fnaked then {
        if nfd.fbody.length() == 0 then {
            stage1_lower_fail(nfd.fpos, "a naked function needs at least one asm statement")
        }
        let mutable si = 0
        while si < nfd.fbody.length() {
            let st = nfd.fbody[si]
            let mutable is_asm = false
            when st.desc is {
                Stage1AstStmtDesc.s_expr(value: e) => {
                    when e.desc is {
                        Stage1AstExprDesc.e_inline_asm(value: ia) => {
                            is_asm = true
                            if ia.ia_outputs.length() != 0 or ia.ia_inputs.length() != 0 or ia.ia_clobbers.length() != 0 then {
                                stage1_lower_fail(st.pos,
                                    "asm in a naked function cannot have operands or clobbers")
                            }
                        }
                        _ => { }
                    }
                }
                _ => { }
            }
            if not is_asm then {
                stage1_lower_fail(st.pos,
                    "a naked function body may contain only asm statements")
            }
            si += 1
        }
    }
    let mutable param_slots: [integer] = []
    let mutable index = 0
    while index < nfd.fparams.length() {
        let p = nfd.fparams[index]
        let slot = stage1_lower_new_slot(ctx)
        let mutable pname = p.pname
        if p.pself then {
            pname = "self"
        }
        let mutable is_boxed_capture = false
        if index < capture_count and index < capture_boxed.length() then {
            if capture_boxed[index] then {
                is_boxed_capture = true
            }
        }
        if is_boxed_capture then {
            stage1_lower_declare_slot(ctx, p.ppos, pname, slot, p.pmutable, true)
        } else if p.pmutable and box_mutable_locals then {
            let box_slot = stage1_lower_new_slot(ctx)
            stage1_lower_declare_slot(ctx, p.ppos, pname, box_slot, p.pmutable, true)
            stage1_lower_emit(ctx, Stage1XirInstr.i_box_new(payload: Stage1XirBoxNew(
                dst: box_slot, init: slot)))
        } else {
            stage1_lower_declare_slot(ctx, p.ppos, pname, slot, p.pmutable, false)
            let mutable ptype = p.ptype
            if p.pself then {
                when self_record is {
                    Option.some(value: re) => {
                        ptype = Stage1AstTyp.named(name: re.re_name, args: [])
                    }
                    Option.none => { }
                }
            }
            if not stage1_lower_typ_is_infer(ptype) then {
                maps.set(ctx.slot_types, slot, ptype)
                maps.set(ctx.slot_declared, slot, ptype)
            }
        }
        param_slots.push(slot)
        index += 1
    }
    if stage1_lower_block_has_concurrently(nfd.fbody) then {
        let g = stage1_lower_new_slot(ctx)
        let mutable empty_args: [integer] = []
        stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
            dst: g, name: "_runtime_task_group_new", args: empty_args)))
        ctx.task_group = Option.some(value: g)
    }
    stage1_lower_lower_block(ctx, nfd.fbody)
    stage1_lower_emit_join_tasks_raw(ctx)
    when ctx.task_group is {
        Option.some(value: _g) => { stage1_lower_emit_check_throw(ctx) }
        Option.none => { }
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_return(value: Option.none))
    when ctx.rethrow_label is {
        Option.some(value: l) => {
            stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: l))
            stage1_lower_emit_join_tasks_raw(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_rethrow)
        }
        Option.none => { }
    }
    let xbody = ctx.code
    let mutable slot_count = ctx.nslots
    if slot_count < 1 then {
        slot_count = 1
    }
    let kinds = stage1_lower_infer_slot_kinds(info, ctx.slot_declared, slot_count, xbody)
    let mutable ret_kind = Stage1XirScalarKind.sk_unknown
    when nret is {
        Option.some(value: ty) => { ret_kind = stage1_lower_scalar_kind_of_typ(ty) }
        Option.none => { }
    }
    let mutable all_names: [string] = []
    let mutable pi = 0
    while pi < nfd.fparams.length() {
        let p = nfd.fparams[pi]
        if p.pself then {
            all_names.push("self")
        } else {
            all_names.push(p.pname)
        }
        pi += 1
    }
    let xparam_names = stage1_lower_drop_strings(all_names, capture_count)
    return Stage1XirFunc(
        xname: nfd.fname,
        xparams: param_slots,
        xnslots: slot_count,
        xbody: xbody,
        xpos: nfd.fpos,
        xslot_kinds: kinds,
        xret_kind: ret_kind,
        xcapture_count: capture_count,
        xparam_names: xparam_names,
        xnaked: nfd.fnaked)
}

function stage1_lower_lower_program(program: Stage1AstProgram) -> Stage1XirProgram {
    let mutable info = stage1_lower_collect_info(program)
    stage1_lower_infer_constant_types(info)
    let mutable fd_list: [Stage1AstFuncDecl] = []
    let mutable di = 0
    while di < program.declarations.length() {
        when program.declarations[di] is {
            Stage1AstDecl.d_function(value: fd) => { fd_list.push(fd) }
            _ => { }
        }
        di += 1
    }
    let mutable no_boxed: [boolean] = []
    let mutable method_functions: [Stage1XirFunc] = []
    di = 0
    while di < program.declarations.length() {
        when program.declarations[di] is {
            Stage1AstDecl.d_record(value: rd) => {
                let mutable re_opt: Option<Stage1LowerRecordEntry> = Option.none
                when maps.get(info.records, rd.rec_name) is {
                    Option.some(value: re) => { re_opt = Option.some(value: re) }
                    Option.none => { }
                }
                let mutable mi = 0
                while mi < rd.rec_methods.length() {
                    let m = rd.rec_methods[mi]
                    let m2 = stage1_lower_func_with_name(m, rd.rec_name + "#" + m.fname)
                    let f = stage1_lower_lower_function(info, re_opt, 0, no_boxed, m2)
                    method_functions.push(f)
                    mi += 1
                }
            }
            _ => { }
        }
        di += 1
    }
    let mutable top_functions: [Stage1XirFunc] = []
    let mutable fi = 0
    while fi < fd_list.length() {
        let f = stage1_lower_lower_function(info, Option.none, 0, no_boxed, fd_list[fi])
        top_functions.push(f)
        fi += 1
    }
    let mutable functions: [Stage1XirFunc] = []
    fi = 0
    while fi < top_functions.length() {
        functions.push(top_functions[fi])
        fi += 1
    }
    fi = 0
    while fi < method_functions.length() {
        functions.push(method_functions[fi])
        fi += 1
    }
    let mutable extra_idx = 0
    while extra_idx < info.extra_functions.length() {
        let ex = info.extra_functions[extra_idx]
        extra_idx += 1
        let f = stage1_lower_lower_function(
            info, Option.none, ex.ex_capture_count, ex.ex_capture_boxed, ex.ex_fd)
        functions.push(f)
    }
    if not maps.contains_key(info.funcs, "main") then {
        stage1_lower_fail_at(1, 1, "the program needs a `main` function")
    }
    when maps.get(info.funcs, "main") is {
        Option.some(value: main_fd) => {
            if main_fd.fparams.length() != 0 then {
                stage1_lower_fail(main_fd.fpos,
                    "`main` must not take parameters; use `argument_integer` to read command-line arguments")
            }
        }
        Option.none => { }
    }
    let (init_slots, init_body) = stage1_lower_lower_constants(info)
    let mutable globals: [string] = []
    let mutable global_kinds: [Stage1XirScalarKind] = []
    let mutable gi = 0
    while gi < info.constant_order.length() {
        let entry = info.constant_order[gi]
        globals.push(entry.co_name)
        let mutable kind = Stage1XirScalarKind.sk_unknown
        when entry.co_type is {
            Option.some(value: t) => { kind = stage1_lower_scalar_kind_of_typ(t) }
            Option.none => { }
        }
        global_kinds.push(kind)
        gi += 1
    }
    let mutable global_asm: [string] = []
    let mutable gai = 0
    while gai < program.declarations.length() {
        when program.declarations[gai] is {
            Stage1AstDecl.d_global_asm(template: template, pos: _pos) => {
                global_asm.push(template)
            }
            _ => { }
        }
        gai += 1
    }
    return Stage1XirProgram(
        functions: functions,
        globals: globals,
        global_kinds: global_kinds,
        init_slots: init_slots,
        init_body: init_body,
        records: info.records_meta,
        choices: info.choices_meta,
        global_asm: global_asm,
        main_name: "main")
}

function stage1_lower_lower_program_result(program: Stage1AstProgram) -> Result<Stage1XirProgram, Stage1LowerError> {
    try {
        let result = stage1_lower_lower_program(program)
        return Result.ok(value: result)
    } catch err: Stage1LowerError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1LowerError(message: "unreachable", line: 0, column: 0))
}

// ---- end bundled copy of src/stage1_lower.x ----

// ---- begin selftest body (tests/lower_selftest_body.x) ----
// X stage1 self-hosting compiler: lowering selftest body (template)
//
// Assertions for the flat bundle compiled into tests/lower_selftest.x by
// tools/lower_generate_selftest.py.  The body has no module declaration and
// no imports; it relies on the bundle banner importing strings and testing,
// and on the flat stage1_parser_ / stage1_lower_ / stage1_xir_ names.
//
// Positive expectations were captured from the OCaml compiler with
//   ./compiler/_build/default/bin/x.exe xir <source>
// and are compared byte-for-byte with stage1_xir_dump_program output:
//   * the eight import-free lower_codegen positive fixtures
//     (mutability, records, closure_shared, finally_paths, when_choice,
//     defaults_named, generics, slices_builder);
//   * language / parser positive programs covering closures, typed catch,
//     channels/concurrently/wait for any, loops and labeled control flow,
//     exports/aliases/newtypes, maps/`in`/`any`, and local constants.
// The ninth lower_codegen positive (module_constants) imports stdlib modules
// and is compared against the loaded-stdlib `x xir` output by the separate
// module-mode harness documented in the README.
//
// Negative checks assert the exact Stage1LowerError line, column and message
// (or the parser diagnostic for missing `then`), and inspect the emitted
// XIR for the two runtime-error fixtures.
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lower_selftest.x

function lower_selftest_parse_ok(label: string, source: string) -> Stage1AstProgram {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => { return program }
        Result.error(problem: e) => {
            testing.fail(label + ": expected parse to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
    return Stage1AstProgram(
        module_name: Option.none,
        declarations: [],
        module_imports: [],
        constant_modules: [],
        decl_exports: [],
        module_exports: [],
        module_symbols: [])
}

function lower_selftest_expect_xir(label: string, source: string, expected: string) {
    let program = lower_selftest_parse_ok(label, source)
    when stage1_lower_lower_program_result(program) is {
        Result.ok(value: program_xir) => {
            let actual = stage1_xir_dump_program(program_xir)
            if actual != expected then {
                testing.fail(label + ": lowered XIR differs from OCaml `x xir` output\n--- expected ---\n"
                    + expected + "--- actual ---\n" + actual)
            }
        }
        Result.error(problem: e) => {
            testing.fail(label + ": expected lowering to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
}

function lower_selftest_expect_xir_contains(label: string, source: string, needle: string) {
    let program = lower_selftest_parse_ok(label, source)
    when stage1_lower_lower_program_result(program) is {
        Result.ok(value: program_xir) => {
            let actual = stage1_xir_dump_program(program_xir)
            testing.is_true(strings.contains(actual, needle),
                label + ": expected lowered XIR to contain: " + needle)
        }
        Result.error(problem: e) => {
            testing.fail(label + ": expected lowering to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
}

function lower_selftest_expect_error(
    label: string,
    source: string,
    expected_line: integer,
    expected_column: integer,
    expected_message: string
) {
    let program = lower_selftest_parse_ok(label, source)
    when stage1_lower_lower_program_result(program) is {
        Result.ok(value: _) => {
            testing.fail(label + ": expected lowering to fail but it succeeded")
        }
        Result.error(problem: e) => {
            testing.equal(e.line, expected_line, label + ": error line")
            testing.equal(e.column, expected_column, label + ": error column")
            testing.equal(e.message, expected_message, label + ": error message")
        }
    }
}

function lower_selftest_expect_parse_error(
    label: string,
    source: string,
    expected_line: integer,
    expected_column: integer,
    expected_message: string
) {
    when stage1_parser_parse(source) is {
        Result.ok(value: _) => {
            testing.fail(label + ": expected parsing to fail but it succeeded")
        }
        Result.error(problem: e) => {
            testing.equal(e.line, expected_line, label + ": parse error line")
            testing.equal(e.column, expected_column, label + ": parse error column")
            testing.equal(e.message, expected_message, label + ": parse error message")
        }
    }
}

// ---------------------------------------------------------------- positive fixtures

function test_lower_codegen_fixtures() {
    lower_selftest_expect_xir("mutability", `function main() {
    let mutable x = 10
    x = x + 5
    x += 2
    x -= 1
    x *= 2
    x /= 3
    x %= 7
    print(string(x))
    let immutable = 42
    print(string(immutable))
    let mutable flag = false
    flag = true
    print(string(flag))
    let a = 0
    if true then {
        let a = 5
        print(string(a))
    }
    print(string(a))
    let mutable bits = 6
    bits &= 3
    print(string(bits))
    bits |= 8
    bits ^= 1
    bits <<= 2
    bits >>= 1
    print(string(bits))
    let (t0, t1) = (3, 4)
    print(string(t0) + "," + string(t1))
    print(string(7 is integer) + "," + string(7 is string))
    print(string(3 as string) == "3")
}
`, `constant initialization:
function main(slots=89, params=[]):
  t0 = int 10
  t1 = t0
  t2 = int 5
  t3 = t1 + t2
  t1 = t3
  t4 = t1
  t5 = int 2
  t6 = t4 + t5
  t1 = t6
  t7 = t1
  t8 = int 1
  t9 = t7 - t8
  t1 = t9
  t10 = t1
  t11 = int 2
  t12 = t10 * t11
  t1 = t12
  t13 = t1
  t14 = int 3
  t15 = t13 / t14
  t1 = t15
  t16 = t1
  t17 = int 7
  t18 = t16 % t17
  t1 = t18
  t19 = string(t1)
  t20 = builtin print(t19)
  t21 = int 42
  t22 = t21
  t23 = string(t22)
  t24 = builtin print(t23)
  t25 = false
  t26 = t25
  t27 = true
  t26 = t27
  t28 = string(t26)
  t29 = builtin print(t28)
  t30 = int 0
  t31 = t30
  t32 = true
  if not t32 jump L0
  t33 = int 5
  t34 = t33
  t35 = string(t34)
  t36 = builtin print(t35)
L0:
  t37 = string(t31)
  t38 = builtin print(t37)
  t39 = int 6
  t40 = t39
  t41 = t40
  t42 = int 3
  t43 = t41 & t42
  t40 = t43
  t44 = string(t40)
  t45 = builtin print(t44)
  t46 = t40
  t47 = int 8
  t48 = t46 | t47
  t40 = t48
  t49 = t40
  t50 = int 1
  t51 = t49 ^ t50
  t40 = t51
  t52 = t40
  t53 = int 2
  t54 = t52 << t53
  t40 = t54
  t55 = t40
  t56 = int 1
  t57 = t55 >> t56
  t40 = t57
  t58 = string(t40)
  t59 = builtin print(t58)
  t60 = int 3
  t61 = int 4
  t62 = (t60, t61)
  t63 = t62.0
  t64 = t63
  t65 = t62.1
  t66 = t65
  t67 = string(t64)
  t68 = string ","
  t69 = t67 + t68
  t70 = string(t66)
  t71 = t69 + t70
  t72 = builtin print(t71)
  t73 = int 7
  t74 = t73 is integer
  t75 = string(t74)
  t76 = string ","
  t77 = t75 + t76
  t78 = int 7
  t79 = t78 is string
  t80 = string(t79)
  t81 = t77 + t80
  t82 = builtin print(t81)
  t83 = int 3
  t84 = t83 as string
  t85 = string(t84)
  t86 = string "3"
  t87 = t85 == t86
  t88 = builtin print(t87)
  return
`)
    lower_selftest_expect_xir("records", `record Point {
    x: integer,
    y: integer,
    function shift(mutable self, dx: integer, dy: integer) {
        self.x += dx
        self.y += dy
    }
    function sum(self) -> integer {
        return self.x + self.y
    }
}
record Segment {
    start: Point,
    end: Point,
}
function main() {
    let mutable p = Point(x: 1, y: 2)
    p.x += 3
    p.y = p.x + p.y
    print(string(p.x) + "," + string(p.y))
    p.shift(dx: 4, dy: 6)
    print(string(p.x) + "," + string(p.y) + "," + string(p.sum()))
    let seg = Segment(start: Point(x: 1, y: 1), end: Point(x: 4, y: 5))
    print(string(seg.end.x - seg.start.x) + "," + string(seg.end.y - seg.start.y))
    let copy = Point(y: 10, x: 20)
    print(string(copy.x) + "," + string(copy.y))
    let mutable points = [Point(x: 1, y: 2), Point(x: 3, y: 4)]
    points[1].x = 30
    print(string(points[1].x))
}
`, `record Point #0
record Segment #1
constant initialization:
function main(slots=86, params=[]):
  t0 = int 1
  t1 = int 2
  t2 = record#0(t0, t1)
  t3 = t2
  t4 = typed_field(t3, x, record#0, 0)
  t5 = int 3
  t6 = t4 + t5
  typed_field(t3, x, record#0, 0) = t6
  t7 = typed_field(t3, x, record#0, 0)
  t8 = typed_field(t3, y, record#0, 1)
  t9 = t7 + t8
  typed_field(t3, y, record#0, 1) = t9
  t10 = typed_field(t3, x, record#0, 0)
  t11 = string(t10)
  t12 = string ","
  t13 = t11 + t12
  t14 = typed_field(t3, y, record#0, 1)
  t15 = string(t14)
  t16 = t13 + t15
  t17 = builtin print(t16)
  t18 = int 4
  t19 = int 6
  t20 = call Point#shift(t3, t18, t19)
  if throw jump L0
  t21 = typed_field(t3, x, record#0, 0)
  t22 = string(t21)
  t23 = string ","
  t24 = t22 + t23
  t25 = typed_field(t3, y, record#0, 1)
  t26 = string(t25)
  t27 = t24 + t26
  t28 = string ","
  t29 = t27 + t28
  t30 = call Point#sum(t3)
  if throw jump L0
  t31 = string(t30)
  t32 = t29 + t31
  t33 = builtin print(t32)
  t34 = int 1
  t35 = int 1
  t36 = record#0(t34, t35)
  t37 = int 4
  t38 = int 5
  t39 = record#0(t37, t38)
  t40 = record#1(t36, t39)
  t41 = t40
  t42 = typed_field(t41, end, record#1, 1)
  t43 = typed_field(t42, x, record#0, 0)
  t44 = typed_field(t41, start, record#1, 0)
  t45 = typed_field(t44, x, record#0, 0)
  t46 = t43 - t45
  t47 = string(t46)
  t48 = string ","
  t49 = t47 + t48
  t50 = typed_field(t41, end, record#1, 1)
  t51 = typed_field(t50, y, record#0, 1)
  t52 = typed_field(t41, start, record#1, 0)
  t53 = typed_field(t52, y, record#0, 1)
  t54 = t51 - t53
  t55 = string(t54)
  t56 = t49 + t55
  t57 = builtin print(t56)
  t58 = int 10
  t59 = int 20
  t60 = record#0(t59, t58)
  t61 = t60
  t62 = typed_field(t61, x, record#0, 0)
  t63 = string(t62)
  t64 = string ","
  t65 = t63 + t64
  t66 = typed_field(t61, y, record#0, 1)
  t67 = string(t66)
  t68 = t65 + t67
  t69 = builtin print(t68)
  t70 = int 1
  t71 = int 2
  t72 = record#0(t70, t71)
  t73 = int 3
  t74 = int 4
  t75 = record#0(t73, t74)
  t76 = [t72, t75]
  t77 = t76
  t78 = int 1
  t79 = list[t77] t78
  t80 = int 30
  typed_field(t79, x, record#0, 0) = t80
  t81 = int 1
  t82 = list[t77] t81
  t83 = typed_field(t82, x, record#0, 0)
  t84 = string(t83)
  t85 = builtin print(t84)
  return
L0:
  rethrow
function Point#shift(slots=7, params=[t0, t1, t2]):
  t3 = typed_field(t0, x, record#0, 0)
  t4 = t3 + t1
  typed_field(t0, x, record#0, 0) = t4
  t5 = typed_field(t0, y, record#0, 1)
  t6 = t5 + t2
  typed_field(t0, y, record#0, 1) = t6
  return
function Point#sum(slots=5, params=[t0]):
  t1 = typed_field(t0, x, record#0, 0)
  t2 = typed_field(t0, y, record#0, 1)
  t3 = t1 + t2
  t4 = t3
  return t4
  return
`)
    lower_selftest_expect_xir("closure_shared", `function make_pair() -> (function() -> integer, function(integer)) {
    let mutable n = 10
    let get = function () -> integer { return n }
    let add = function (d: integer) { n += d }
    return (get, add)
}
function make_counter(start: integer) -> function() -> integer {
    let mutable n = start
    return function () -> integer {
        n += 1
        return n
    }
}
function apply(f: function(integer) -> integer, x: integer) -> integer {
    return f(x)
}
function main() {
    let (get, add) = make_pair()
    add(5)
    print("shared=" + string(get()))
    add(-2)
    print("shared2=" + string(get()))
    let c1 = make_counter(5)
    let c2 = make_counter(0)
    print(string(c1()) + "," + string(c1()) + "," + string(c2()))
    let double = function (x: integer) -> integer { return x * 2 }
    print(string(apply(double, 21)))
    let mutable outer = 1
    let bump = function () { outer += 10 }
    bump()
    bump()
    print("outer=" + string(outer))
}
`, `constant initialization:
function make_pair(slots=8, params=[]):
  t0 = int 10
  t1 = box(t0)
  t2 = closure $anon_0[t1]
  t3 = t2
  t4 = closure $anon_1[t1]
  t5 = t4
  t6 = (t3, t5)
  t7 = t6
  return t7
  return
function make_counter(slots=4, params=[t0]):
  t1 = box(t0)
  t2 = closure $anon_2[t1]
  t3 = t2
  return t3
  return
function apply(slots=4, params=[t0, t1]):
  t2 = call_closure t0(t1)
  if throw jump L0
  t3 = t2
  return t3
  return
L0:
  rethrow
function main(slots=56, params=[]):
  t0 = call make_pair()
  if throw jump L0
  t1 = t0.0
  t2 = t1
  t3 = t0.1
  t4 = t3
  t5 = int 5
  t6 = call_closure t4(t5)
  if throw jump L0
  t7 = string "shared="
  t8 = call_closure t2()
  if throw jump L0
  t9 = string(t8)
  t10 = t7 + t9
  t11 = builtin print(t10)
  t12 = int 2
  t13 = - t12
  t14 = call_closure t4(t13)
  if throw jump L0
  t15 = string "shared2="
  t16 = call_closure t2()
  if throw jump L0
  t17 = string(t16)
  t18 = t15 + t17
  t19 = builtin print(t18)
  t20 = int 5
  t21 = call make_counter(t20)
  if throw jump L0
  t22 = t21
  t23 = int 0
  t24 = call make_counter(t23)
  if throw jump L0
  t25 = t24
  t26 = call_closure t22()
  if throw jump L0
  t27 = string(t26)
  t28 = string ","
  t29 = t27 + t28
  t30 = call_closure t22()
  if throw jump L0
  t31 = string(t30)
  t32 = t29 + t31
  t33 = string ","
  t34 = t32 + t33
  t35 = call_closure t25()
  if throw jump L0
  t36 = string(t35)
  t37 = t34 + t36
  t38 = builtin print(t37)
  t39 = closure $anon_3[]
  t40 = t39
  t41 = int 21
  t42 = call apply(t40, t41)
  if throw jump L0
  t43 = string(t42)
  t44 = builtin print(t43)
  t45 = int 1
  t46 = box(t45)
  t47 = closure $anon_4[t46]
  t48 = t47
  t49 = call_closure t48()
  if throw jump L0
  t50 = call_closure t48()
  if throw jump L0
  t51 = string "outer="
  t52 = box_get(t46)
  t53 = string(t52)
  t54 = t51 + t53
  t55 = builtin print(t54)
  return
L0:
  rethrow
function $anon_0(slots=3, params=[t0]):
  t1 = box_get(t0)
  t2 = t1
  return t2
  return
function $anon_1(slots=4, params=[t0, t1]):
  t2 = box_get(t0)
  t3 = t2 + t1
  box_set(t0, t3)
  return
function $anon_2(slots=6, params=[t0]):
  t1 = box_get(t0)
  t2 = int 1
  t3 = t1 + t2
  box_set(t0, t3)
  t4 = box_get(t0)
  t5 = t4
  return t5
  return
function $anon_3(slots=4, params=[t0]):
  t1 = int 2
  t2 = t0 * t1
  t3 = t2
  return t3
  return
function $anon_4(slots=4, params=[t0]):
  t1 = box_get(t0)
  t2 = int 10
  t3 = t1 + t2
  box_set(t0, t3)
  return
`)
    lower_selftest_expect_xir("finally_paths", `function order_return() -> integer {
    let mutable x = 0
    try {
        x = 1
        return x
    } catch e {
        x = 50
        return x
    } finally {
        x = 99
        print("fin-return=" + string(x))
    }
}
function order_break() -> integer {
    let mutable i = 0
    while i < 4 {
        i += 1
        try {
            if i == 2 then { print("break-path"); break }
            if i == 1 then { continue }
            print("body-" + string(i))
        } finally {
            print("fin-loop-" + string(i))
        }
    }
    return i
}
function order_throw() -> string {
    try {
        try {
            throw "boom"
        } finally {
            print("inner-finally")
        }
    } catch e: string {
        print("caught:" + e)
        return "handled:" + e
    } finally {
        print("outer-finally")
    }
}
function typed_catch(which: integer) -> string {
    try {
        if which == 0 then {
            throw "text"
        } else {
            throw 123
        }
    } catch value: string {
        return "string:" + value
    } catch value: integer {
        return "int:" + string(value)
    }
    return "none"
}
function main() {
    print("ret=" + string(order_return()))
    print("brk=" + string(order_break()))
    print("thr=" + order_throw())
    print(typed_catch(0))
    print(typed_catch(1))
}
`, `constant initialization:
function order_return(slots=29, params=[]):
  t0 = int 0
  t1 = t0
  t2 = int 1
  t1 = t2
  t3 = t1
  t4 = int 99
  t1 = t4
  t5 = string "fin-return="
  t6 = string(t1)
  t7 = t5 + t6
  t8 = builtin print(t7)
  return t3
  jump L1
L0:
  t9 = get_thrown
  clear_throw
  t10 = t9
  t11 = int 50
  t1 = t11
  t12 = t1
  t13 = int 99
  t1 = t13
  t14 = string "fin-return="
  t15 = string(t1)
  t16 = t14 + t15
  t17 = builtin print(t16)
  return t12
  jump L1
  jump L4
L1:
  t18 = int 99
  t1 = t18
  t19 = string "fin-return="
  t20 = string(t1)
  t21 = t19 + t20
  t22 = builtin print(t21)
  jump L2
L4:
  t23 = get_thrown
  clear_throw
  t24 = int 99
  t1 = t24
  t25 = string "fin-return="
  t26 = string(t1)
  t27 = t25 + t26
  t28 = builtin print(t27)
  set_throw t23
  rethrow
L2:
  return
function order_break(slots=36, params=[]):
  t0 = int 0
  t1 = t0
L0:
  t2 = int 4
  t3 = t1 < t2
  if not t3 jump L1
  t4 = t1
  t5 = int 1
  t6 = t4 + t5
  t1 = t6
  t7 = int 2
  t8 = t1 == t7
  if not t8 jump L6
  t9 = string "break-path"
  t10 = builtin print(t9)
  t11 = string "fin-loop-"
  t12 = string(t1)
  t13 = t11 + t12
  t14 = builtin print(t13)
  jump L1
L6:
  t15 = int 1
  t16 = t1 == t15
  if not t16 jump L8
  t17 = string "fin-loop-"
  t18 = string(t1)
  t19 = t17 + t18
  t20 = builtin print(t19)
  jump L0
L8:
  t21 = string "body-"
  t22 = string(t1)
  t23 = t21 + t22
  t24 = builtin print(t23)
  jump L3
L2:
  t25 = get_thrown
  jump L10
L3:
  t26 = string "fin-loop-"
  t27 = string(t1)
  t28 = t26 + t27
  t29 = builtin print(t28)
  jump L4
L10:
  t30 = get_thrown
  clear_throw
  t31 = string "fin-loop-"
  t32 = string(t1)
  t33 = t31 + t32
  t34 = builtin print(t33)
  set_throw t30
  rethrow
L4:
  jump L0
L1:
  t35 = t1
  return t35
  return
function order_throw(slots=23, params=[]):
  t0 = string "boom"
  set_throw t0
  jump L4
  jump L5
L4:
  t1 = get_thrown
  jump L8
L5:
  t2 = string "inner-finally"
  t3 = builtin print(t2)
  jump L6
L8:
  t4 = get_thrown
  clear_throw
  t5 = string "inner-finally"
  t6 = builtin print(t5)
  set_throw t4
  jump L0
L6:
  jump L1
L0:
  t7 = get_thrown
  t8 = t7 is string
  if not t8 jump L10
  clear_throw
  t9 = t7
  t10 = string "caught:"
  t11 = t10 + t9
  t12 = builtin print(t11)
  t13 = string "handled:"
  t14 = t13 + t9
  t15 = t14
  t16 = string "outer-finally"
  t17 = builtin print(t16)
  return t15
  jump L1
L10:
  jump L9
L1:
  t18 = string "outer-finally"
  t19 = builtin print(t18)
  jump L2
L9:
  t20 = get_thrown
  clear_throw
  t21 = string "outer-finally"
  t22 = builtin print(t21)
  set_throw t20
  rethrow
L2:
  return
function typed_catch(slots=19, params=[t0]):
  t1 = int 0
  t2 = t0 == t1
  if not t2 jump L3
  t3 = string "text"
  set_throw t3
  jump L0
  jump L4
L3:
  t4 = int 123
  set_throw t4
  jump L0
L4:
  jump L1
L0:
  t5 = get_thrown
  t6 = t5 is string
  if not t6 jump L5
  clear_throw
  t7 = t5
  t8 = string "string:"
  t9 = t8 + t7
  t10 = t9
  return t10
  jump L1
L5:
  t11 = t5 is integer
  if not t11 jump L6
  clear_throw
  t12 = t5
  t13 = string "int:"
  t14 = string(t12)
  t15 = t13 + t14
  t16 = t15
  return t16
  jump L1
L6:
  rethrow
L1:
  t17 = string "none"
  t18 = t17
  return t18
  return
function main(slots=20, params=[]):
  t0 = string "ret="
  t1 = call order_return()
  if throw jump L0
  t2 = string(t1)
  t3 = t0 + t2
  t4 = builtin print(t3)
  t5 = string "brk="
  t6 = call order_break()
  if throw jump L0
  t7 = string(t6)
  t8 = t5 + t7
  t9 = builtin print(t8)
  t10 = string "thr="
  t11 = call order_throw()
  if throw jump L0
  t12 = t10 + t11
  t13 = builtin print(t12)
  t14 = int 0
  t15 = call typed_catch(t14)
  if throw jump L0
  t16 = builtin print(t15)
  t17 = int 1
  t18 = call typed_catch(t17)
  if throw jump L0
  t19 = builtin print(t18)
  return
L0:
  rethrow
`)
    lower_selftest_expect_xir("when_choice", `choice Shape {
    circle(radius: integer),
    rect(width: integer, height: integer),
    point,
    tagged(label: string, value: integer),
}
function describe(s: Shape) -> string {
    when s is {
        Shape.circle(radius: r) if r > 10 => { return "big-circle:" + string(r) }
        Shape.circle(radius: r) => { return "circle:" + string(r) }
        Shape.rect(height: h, width: w) if w == h => { return "square:" + string(w * h) }
        Shape.rect(width: w, height: h) => { return "rect:" + string(w * h) }
        Shape.tagged(label: name, value: v) if v > 0 => { return name + ":" + string(v) }
        Shape.tagged(label: name, value: v) => { return name + "!" + string(v) }
        Shape.point => { return "point" }
    }
    return "none"
}
function grade(n: integer) -> string {
    when n is {
        0, 1 => { return "low" }
        x if x > 90 => { return "high" }
        n if n > 50 => { return "mid" }
        _ => { return "other" }
    }
    return "?"
}
function main() {
    print(describe(Shape.circle(radius: 4)))
    print(describe(Shape.circle(radius: 12)))
    print(describe(Shape.rect(width: 3, height: 5)))
    print(describe(Shape.rect(width: 4, height: 4)))
    print(describe(Shape.tagged(label: "k", value: 7)))
    print(describe(Shape.tagged(label: "k", value: -1)))
    print(describe(Shape.point))
    print(grade(0))
    print(grade(1))
    print(grade(95))
    print(grade(60))
    print(grade(20))
}
`, "choice Shape #0\n  variant circle #0\n  variant rect #1\n  variant point #2\n  variant tagged #3\nconstant initialization:\nfunction describe(slots=65, params=[t0]):\n  t2 = choice?#0.0(t0)\n  if not t2 jump L3\n  t3 = field(t0, 0)\n  t1 = t3\nL9:\n  t4 = int 10\n  t5 = t1 > t4\n  if not t5 jump L3\n  t6 = string \"big-circle:\"\n  t7 = string(t1)\n  t8 = t6 + t7\n  t9 = t8\n  return t9\n  jump L0\nL3:\n  t11 = choice?#0.0(t0)\n  if not t11 jump L4\n  t12 = field(t0, 0)\n  t10 = t12\nL10:\n  t13 = string \"circle:\"\n  t14 = string(t10)\n  t15 = t13 + t14\n  t16 = t15\n  return t16\n  jump L0\nL4:\n  t19 = choice?#0.1(t0)\n  if not t19 jump L5\n  t20 = field(t0, 1)\n  t17 = t20\n  t21 = field(t0, 0)\n  t18 = t21\nL11:\n  t22 = t18 == t17\n  if not t22 jump L5\n  t23 = string \"square:\"\n  t24 = t18 * t17\n  t25 = string(t24)\n  t26 = t23 + t25\n  t27 = t26\n  return t27\n  jump L0\nL5:\n  t30 = choice?#0.1(t0)\n  if not t30 jump L6\n  t31 = field(t0, 0)\n  t28 = t31\n  t32 = field(t0, 1)\n  t29 = t32\nL12:\n  t33 = string \"rect:\"\n  t34 = t28 * t29\n  t35 = string(t34)\n  t36 = t33 + t35\n  t37 = t36\n  return t37\n  jump L0\nL6:\n  t40 = choice?#0.3(t0)\n  if not t40 jump L7\n  t41 = field(t0, 0)\n  t38 = t41\n  t42 = field(t0, 1)\n  t39 = t42\nL13:\n  t43 = int 0\n  t44 = t39 > t43\n  if not t44 jump L7\n  t45 = string \":\"\n  t46 = t38 + t45\n  t47 = string(t39)\n  t48 = t46 + t47\n  t49 = t48\n  return t49\n  jump L0\nL7:\n  t52 = choice?#0.3(t0)\n  if not t52 jump L8\n  t53 = field(t0, 0)\n  t50 = t53\n  t54 = field(t0, 1)\n  t51 = t54\nL14:\n  t55 = string \"!\"\n  t56 = t50 + t55\n  t57 = string(t51)\n  t58 = t56 + t57\n  t59 = t58\n  return t59\n  jump L0\nL8:\n  t60 = choice?#0.2(t0)\n  if not t60 jump L1\nL15:\n  t61 = string \"point\"\n  t62 = t61\n  return t62\n  jump L0\nL1:\n  fail \"no matching branch in `when`\"\nL0:\n  t63 = string \"none\"\n  t64 = t63\n  return t64\n  return\nfunction grade(slots=21, params=[t0]):\n  t1 = int 0\n  t2 = t0 == t1\n  if not t2 jump L7\n  jump L6\nL7:\n  t3 = int 1\n  t4 = t0 == t3\n  if not t4 jump L3\nL6:\n  t5 = string \"low\"\n  t6 = t5\n  return t6\n  jump L0\nL3:\n  t7 = t0\nL8:\n  t8 = int 90\n  t9 = t7 > t8\n  if not t9 jump L4\n  t10 = string \"high\"\n  t11 = t10\n  return t11\n  jump L0\nL4:\n  t12 = t0\nL9:\n  t13 = int 50\n  t14 = t12 > t13\n  if not t14 jump L5\n  t15 = string \"mid\"\n  t16 = t15\n  return t16\n  jump L0\nL5:\nL10:\n  t17 = string \"other\"\n  t18 = t17\n  return t18\n  jump L0\nL1:\n  fail \"no matching branch in `when`\"\nL0:\n  t19 = string \"?\"\n  t20 = t19\n  return t20\n  return\nfunction main(slots=47, params=[]):\n  t0 = int 4\n  t1 = choice#0.0(t0)\n  t2 = call describe(t1)\n  if throw jump L0\n  t3 = builtin print(t2)\n  t4 = int 12\n  t5 = choice#0.0(t4)\n  t6 = call describe(t5)\n  if throw jump L0\n  t7 = builtin print(t6)\n  t8 = int 3\n  t9 = int 5\n  t10 = choice#0.1(t8, t9)\n  t11 = call describe(t10)\n  if throw jump L0\n  t12 = builtin print(t11)\n  t13 = int 4\n  t14 = int 4\n  t15 = choice#0.1(t13, t14)\n  t16 = call describe(t15)\n  if throw jump L0\n  t17 = builtin print(t16)\n  t18 = string \"k\"\n  t19 = int 7\n  t20 = choice#0.3(t18, t19)\n  t21 = call describe(t20)\n  if throw jump L0\n  t22 = builtin print(t21)\n  t23 = string \"k\"\n  t24 = int 1\n  t25 = - t24\n  t26 = choice#0.3(t23, t25)\n  t27 = call describe(t26)\n  if throw jump L0\n  t28 = builtin print(t27)\n  t29 = choice#0.2()\n  t30 = call describe(t29)\n  if throw jump L0\n  t31 = builtin print(t30)\n  t32 = int 0\n  t33 = call grade(t32)\n  if throw jump L0\n  t34 = builtin print(t33)\n  t35 = int 1\n  t36 = call grade(t35)\n  if throw jump L0\n  t37 = builtin print(t36)\n  t38 = int 95\n  t39 = call grade(t38)\n  if throw jump L0\n  t40 = builtin print(t39)\n  t41 = int 60\n  t42 = call grade(t41)\n  if throw jump L0\n  t43 = builtin print(t42)\n  t44 = int 20\n  t45 = call grade(t44)\n  if throw jump L0\n  t46 = builtin print(t45)\n  return\nL0:\n  rethrow\n")
    lower_selftest_expect_xir("defaults_named", `function trace(tag: string, v: integer = 1) -> integer {
    print(tag + "=" + string(v))
    return v
}
function defaults(a: integer = trace("d-a", 10), b: integer = trace("d-b", a + 1), c: integer = trace("d-c", b + 1)) -> integer {
    return a * 100 + b * 10 + c
}
function combine(a: integer, b: integer = 5, c: integer = 7) -> integer {
    return a * 100 + b * 10 + c
}
function main() {
    print("call1: " + string(defaults()))
    print("call2: " + string(defaults(2)))
    print("call3: " + string(defaults(c: 9)))
    print("combine: " + string(combine(1, c: 3)))
    print("combine2: " + string(combine(b: 2, a: 4)))
    print("combine3: " + string(combine(1, 2, 3)))
}
`, `constant initialization:
function trace(slots=8, params=[t0, t1]):
  t2 = string "="
  t3 = t0 + t2
  t4 = string(t1)
  t5 = t3 + t4
  t6 = builtin print(t5)
  t7 = t1
  return t7
  return
function defaults(slots=10, params=[t0, t1, t2]):
  t3 = int 100
  t4 = t0 * t3
  t5 = int 10
  t6 = t1 * t5
  t7 = t4 + t6
  t8 = t7 + t2
  t9 = t8
  return t9
  return
function combine(slots=10, params=[t0, t1, t2]):
  t3 = int 100
  t4 = t0 * t3
  t5 = int 10
  t6 = t1 * t5
  t7 = t4 + t6
  t8 = t7 + t2
  t9 = t8
  return t9
  return
function main(slots=67, params=[]):
  t0 = string "call1: "
  t1 = string "d-a"
  t2 = int 10
  t3 = call trace(t1, t2)
  if throw jump L0
  t4 = string "d-b"
  t5 = int 1
  t6 = t3 + t5
  t7 = call trace(t4, t6)
  if throw jump L0
  t8 = string "d-c"
  t9 = int 1
  t10 = t7 + t9
  t11 = call trace(t8, t10)
  if throw jump L0
  t12 = call defaults(t3, t7, t11)
  if throw jump L0
  t13 = string(t12)
  t14 = t0 + t13
  t15 = builtin print(t14)
  t16 = string "call2: "
  t17 = int 2
  t18 = string "d-b"
  t19 = int 1
  t20 = t17 + t19
  t21 = call trace(t18, t20)
  if throw jump L0
  t22 = string "d-c"
  t23 = int 1
  t24 = t21 + t23
  t25 = call trace(t22, t24)
  if throw jump L0
  t26 = call defaults(t17, t21, t25)
  if throw jump L0
  t27 = string(t26)
  t28 = t16 + t27
  t29 = builtin print(t28)
  t30 = string "call3: "
  t31 = int 9
  t32 = string "d-a"
  t33 = int 10
  t34 = call trace(t32, t33)
  if throw jump L0
  t35 = string "d-b"
  t36 = int 1
  t37 = t34 + t36
  t38 = call trace(t35, t37)
  if throw jump L0
  t39 = call defaults(t34, t38, t31)
  if throw jump L0
  t40 = string(t39)
  t41 = t30 + t40
  t42 = builtin print(t41)
  t43 = string "combine: "
  t44 = int 1
  t45 = int 3
  t46 = int 5
  t47 = call combine(t44, t46, t45)
  if throw jump L0
  t48 = string(t47)
  t49 = t43 + t48
  t50 = builtin print(t49)
  t51 = string "combine2: "
  t52 = int 2
  t53 = int 4
  t54 = int 7
  t55 = call combine(t53, t52, t54)
  if throw jump L0
  t56 = string(t55)
  t57 = t51 + t56
  t58 = builtin print(t57)
  t59 = string "combine3: "
  t60 = int 1
  t61 = int 2
  t62 = int 3
  t63 = call combine(t60, t61, t62)
  if throw jump L0
  t64 = string(t63)
  t65 = t59 + t64
  t66 = builtin print(t65)
  return
L0:
  rethrow
`)
    lower_selftest_expect_xir("generics", `function identity<T>(v: T) -> T {
    return v
}
function pair_second<A, B>(first: A, second: B) -> B {
    return second
}
function call_twice<T>(f: function(T) -> T, v: T) -> T {
    return f(f(v))
}
function first<T>(items: [T]) -> T {
    return items[0]
}
record Pair<A, B> {
    first: A,
    second: B,
}
choice Box<T> {
    some(value: T),
    none,
}
function unwrap_or<T>(box: Box<T>, fallback: T) -> T {
    when box is {
        Box.some(value: v) => { return v }
        Box.none => { return fallback }
    }
    return fallback
}
function main() {
    print(string(identity(42)))
    print(identity("hello"))
    print(string(pair_second(1, "two")))
    print(string(pair_second("a", 3)))
    print(string(call_twice(identity, 5)))
    print(string(first([9, 8, 7])))
    print(first(["a", "b"]))
    let p = Pair(first: 1, second: "x")
    print(string(p.first) + p.second)
    print(string(unwrap_or(Box.some(value: 5), 0)))
    print(string(unwrap_or(Box.none, 7)))
}
`, "record Pair #0\nchoice Box #1\n  variant some #0\n  variant none #1\nconstant initialization:\nfunction identity(slots=2, params=[t0]):\n  t1 = t0\n  return t1\n  return\nfunction pair_second(slots=3, params=[t0, t1]):\n  t2 = t1\n  return t2\n  return\nfunction call_twice(slots=5, params=[t0, t1]):\n  t2 = call_closure t0(t1)\n  if throw jump L0\n  t3 = call_closure t0(t2)\n  if throw jump L0\n  t4 = t3\n  return t4\n  return\nL0:\n  rethrow\nfunction first(slots=4, params=[t0]):\n  t1 = int 0\n  t2 = list[t0] t1\n  t3 = t2\n  return t3\n  return\nfunction unwrap_or(slots=9, params=[t0, t1]):\n  t3 = choice?#1.0(t0)\n  if not t3 jump L3\n  t4 = field(t0, 0)\n  t2 = t4\nL4:\n  t5 = t2\n  return t5\n  jump L0\nL3:\n  t6 = choice?#1.1(t0)\n  if not t6 jump L1\nL5:\n  t7 = t1\n  return t7\n  jump L0\nL1:\n  fail \"no matching branch in `when`\"\nL0:\n  t8 = t1\n  return t8\n  return\nfunction main(slots=54, params=[]):\n  t0 = int 42\n  t1 = call identity(t0)\n  if throw jump L0\n  t2 = string(t1)\n  t3 = builtin print(t2)\n  t4 = string \"hello\"\n  t5 = call identity(t4)\n  if throw jump L0\n  t6 = builtin print(t5)\n  t7 = int 1\n  t8 = string \"two\"\n  t9 = call pair_second(t7, t8)\n  if throw jump L0\n  t10 = string(t9)\n  t11 = builtin print(t10)\n  t12 = string \"a\"\n  t13 = int 3\n  t14 = call pair_second(t12, t13)\n  if throw jump L0\n  t15 = string(t14)\n  t16 = builtin print(t15)\n  t17 = closure identity[]\n  t18 = int 5\n  t19 = call call_twice(t17, t18)\n  if throw jump L0\n  t20 = string(t19)\n  t21 = builtin print(t20)\n  t22 = int 9\n  t23 = int 8\n  t24 = int 7\n  t25 = [t22, t23, t24]\n  t26 = call first(t25)\n  if throw jump L0\n  t27 = string(t26)\n  t28 = builtin print(t27)\n  t29 = string \"a\"\n  t30 = string \"b\"\n  t31 = [t29, t30]\n  t32 = call first(t31)\n  if throw jump L0\n  t33 = builtin print(t32)\n  t34 = int 1\n  t35 = string \"x\"\n  t36 = record#0(t34, t35)\n  t37 = t36\n  t38 = typed_field(t37, first, record#0, 0)\n  t39 = string(t38)\n  t40 = typed_field(t37, second, record#0, 1)\n  t41 = t39 + t40\n  t42 = builtin print(t41)\n  t43 = int 5\n  t44 = choice#1.0(t43)\n  t45 = int 0\n  t46 = call unwrap_or(t44, t45)\n  if throw jump L0\n  t47 = string(t46)\n  t48 = builtin print(t47)\n  t49 = choice#1.1()\n  t50 = int 7\n  t51 = call unwrap_or(t49, t50)\n  if throw jump L0\n  t52 = string(t51)\n  t53 = builtin print(t52)\n  return\nL0:\n  rethrow\n")
    lower_selftest_expect_xir("slices_builder", `function main() {
    let s = "hello world"
    print(s[:])
    print(s[0])
    print(s[from 2 until 5])
    print(s[from 6 through 8])
    print(s[until 3])
    print(s[through 2])
    let u = "héllo wörld"
    print(u[from 1 until 3])
    print(string(u.length()))
    let mutable nums = [10, 20, 30, 40]
    print(string(nums[1]))
    nums[1] = 99
    nums[0] += 5
    print(string(nums[0]) + "," + string(nums[1]))
    let slice = nums[from 1 until 3]
    print(string(slice.length()))
    let mutable sb = new_string_builder()
    sb.append("x=")
    sb.append_integer(42)
    sb.append_char('!')
    sb.append_byte(65)
    sb.append("|")
    sb.append(7)
    print(sb.to_string())
    sb.clear()
    sb.append("ok")
    print(sb.to_string())
    print(format_fixed(3.141592653589793, 4))
}
`, `constant initialization:
function main(slots=88, params=[]):
  t0 = string "hello world"
  t1 = t0
  t2 = t1[]
  t3 = builtin print(t2)
  t4 = int 0
  t5 = string[t1] t4
  t6 = builtin print(t5)
  t7 = int 2
  t8 = int 5
  t9 = t1[from t7 until t8]
  t10 = builtin print(t9)
  t11 = int 6
  t12 = int 8
  t13 = t1[from t11 through t12]
  t14 = builtin print(t13)
  t15 = int 3
  t16 = t1[until t15]
  t17 = builtin print(t16)
  t18 = int 2
  t19 = t1[through t18]
  t20 = builtin print(t19)
  t21 = string "h\195\169llo w\195\182rld"
  t22 = t21
  t23 = int 1
  t24 = int 3
  t25 = t22[from t23 until t24]
  t26 = builtin print(t25)
  t27 = t22.length()
  t28 = string(t27)
  t29 = builtin print(t28)
  t30 = int 10
  t31 = int 20
  t32 = int 30
  t33 = int 40
  t34 = [t30, t31, t32, t33]
  t35 = t34
  t36 = int 1
  t37 = list[t35] t36
  t38 = string(t37)
  t39 = builtin print(t38)
  t40 = int 1
  t41 = int 99
  list[t35][t40] = t41
  t42 = int 0
  t43 = list[t35] t42
  t44 = int 5
  t45 = t43 + t44
  list[t35][t42] = t45
  t46 = int 0
  t47 = list[t35] t46
  t48 = string(t47)
  t49 = string ","
  t50 = t48 + t49
  t51 = int 1
  t52 = list[t35] t51
  t53 = string(t52)
  t54 = t50 + t53
  t55 = builtin print(t54)
  t56 = int 1
  t57 = int 3
  t58 = t35[from t56 until t57]
  t59 = t58
  t60 = list_length t59
  t61 = string(t60)
  t62 = builtin print(t61)
  t63 = builtin new_string_builder()
  if throw jump L0
  t64 = t63
  t65 = string "x="
  t66 = t64.append(t65)
  t67 = int 42
  t68 = t64.append_integer(t67)
  t69 = char 33
  t70 = builder_append_char t64 t69
  t71 = int 65
  t72 = t64.append_byte(t71)
  t73 = string "|"
  t74 = t64.append(t73)
  t75 = int 7
  t76 = t64.append(t75)
  t77 = builder_to_string t64
  t78 = builtin print(t77)
  t79 = builder_clear t64
  t80 = string "ok"
  t81 = t64.append(t80)
  t82 = builder_to_string t64
  t83 = builtin print(t82)
  t84 = float 0x400921fb54442d18
  t85 = int 4
  t86 = builtin format_fixed(t84, t85)
  if throw jump L0
  t87 = builtin print(t86)
  return
L0:
  rethrow
`)
}

function test_language_fixtures() {
    lower_selftest_expect_xir("closures_test", `function add(a: integer, b: integer) -> integer {
    return a + b
}

function apply(f: function(integer) -> integer, x: integer) -> integer {
    return f(x)
}

function make_adder(base: integer) -> function(integer) -> integer {
    return function (x: integer) -> integer {
        return x + base
    }
}

function make_counter(start: integer) -> function() -> integer {
    let mutable n = start
    return function () -> integer {
        n += 1
        return n
    }
}

function make_shared_counter(start: integer) -> (function() -> integer, function() -> integer) {
    let mutable n = start
    let increment = function () -> integer {
        n += 1
        return n
    }
    let read = function () -> integer {
        return n
    }
    return (increment, read)
}

function call_catching(f: function(integer) -> integer) -> string {
    try {
        return string(f(0))
    } catch problem: string {
        return "caught " + problem
    }
}

function fail_with(_unused: integer) -> integer {
    throw "lambda failure"
}

function main() {
    print(add(3, 4))
    let double = function (x: integer) -> integer {
        return x * 2
    }
    print(double(21))
    print(double(x: 5))
    print(apply(double, 4))
    let add5 = make_adder(5)
    print(add5(10))
    let f: function(integer, integer) -> integer = add
    print(f(3, 4))
    print(f(b: 10, a: 2))
    let mutable base = 10
    let read_base = function () -> integer {
        return base
    }
    base = 20
    print(read_base())
    let counter = make_counter(5)
    print(counter())
    print(counter())
    let (increment, read) = make_shared_counter(7)
    print(increment())
    print(read())
    print(call_catching(fail_with))
}
`, `constant initialization:
function add(slots=4, params=[t0, t1]):
  t2 = t0 + t1
  t3 = t2
  return t3
  return
function apply(slots=4, params=[t0, t1]):
  t2 = call_closure t0(t1)
  if throw jump L0
  t3 = t2
  return t3
  return
L0:
  rethrow
function make_adder(slots=3, params=[t0]):
  t1 = closure $anon_0[t0]
  t2 = t1
  return t2
  return
function make_counter(slots=4, params=[t0]):
  t1 = box(t0)
  t2 = closure $anon_1[t1]
  t3 = t2
  return t3
  return
function make_shared_counter(slots=8, params=[t0]):
  t1 = box(t0)
  t2 = closure $anon_2[t1]
  t3 = t2
  t4 = closure $anon_3[t1]
  t5 = t4
  t6 = (t3, t5)
  t7 = t6
  return t7
  return
function call_catching(slots=11, params=[t0]):
  t1 = int 0
  t2 = call_closure t0(t1)
  if throw jump L0
  t3 = string(t2)
  t4 = t3
  return t4
  jump L1
L0:
  t5 = get_thrown
  t6 = t5 is string
  if not t6 jump L3
  clear_throw
  t7 = t5
  t8 = string "caught "
  t9 = t8 + t7
  t10 = t9
  return t10
  jump L1
L3:
  rethrow
L1:
  return
function fail_with(slots=2, params=[t0]):
  t1 = string "lambda failure"
  throw t1
  return
function main(slots=58, params=[]):
  t0 = int 3
  t1 = int 4
  t2 = call add(t0, t1)
  if throw jump L0
  t3 = builtin print(t2)
  t4 = closure $anon_4[]
  t5 = t4
  t6 = int 21
  t7 = call_closure t5(t6)
  if throw jump L0
  t8 = builtin print(t7)
  t9 = int 5
  t10 = call_closure t5(x: t9)
  if throw jump L0
  t11 = builtin print(t10)
  t12 = int 4
  t13 = call apply(t5, t12)
  if throw jump L0
  t14 = builtin print(t13)
  t15 = int 5
  t16 = call make_adder(t15)
  if throw jump L0
  t17 = t16
  t18 = int 10
  t19 = call_closure t17(t18)
  if throw jump L0
  t20 = builtin print(t19)
  t21 = closure add[]
  t22 = t21
  t23 = int 3
  t24 = int 4
  t25 = call_closure t22(t23, t24)
  if throw jump L0
  t26 = builtin print(t25)
  t27 = int 10
  t28 = int 2
  t29 = call_closure t22(b: t27, a: t28)
  if throw jump L0
  t30 = builtin print(t29)
  t31 = int 10
  t32 = box(t31)
  t33 = closure $anon_5[t32]
  t34 = t33
  t35 = int 20
  box_set(t32, t35)
  t36 = call_closure t34()
  if throw jump L0
  t37 = builtin print(t36)
  t38 = int 5
  t39 = call make_counter(t38)
  if throw jump L0
  t40 = t39
  t41 = call_closure t40()
  if throw jump L0
  t42 = builtin print(t41)
  t43 = call_closure t40()
  if throw jump L0
  t44 = builtin print(t43)
  t45 = int 7
  t46 = call make_shared_counter(t45)
  if throw jump L0
  t47 = t46.0
  t48 = t47
  t49 = t46.1
  t50 = t49
  t51 = call_closure t48()
  if throw jump L0
  t52 = builtin print(t51)
  t53 = call_closure t50()
  if throw jump L0
  t54 = builtin print(t53)
  t55 = closure fail_with[]
  t56 = call call_catching(t55)
  if throw jump L0
  t57 = builtin print(t56)
  return
L0:
  rethrow
function $anon_0(slots=4, params=[t0, t1]):
  t2 = t1 + t0
  t3 = t2
  return t3
  return
function $anon_1(slots=6, params=[t0]):
  t1 = box_get(t0)
  t2 = int 1
  t3 = t1 + t2
  box_set(t0, t3)
  t4 = box_get(t0)
  t5 = t4
  return t5
  return
function $anon_2(slots=6, params=[t0]):
  t1 = box_get(t0)
  t2 = int 1
  t3 = t1 + t2
  box_set(t0, t3)
  t4 = box_get(t0)
  t5 = t4
  return t5
  return
function $anon_3(slots=3, params=[t0]):
  t1 = box_get(t0)
  t2 = t1
  return t2
  return
function $anon_4(slots=4, params=[t0]):
  t1 = int 2
  t2 = t0 * t1
  t3 = t2
  return t3
  return
function $anon_5(slots=3, params=[t0]):
  t1 = box_get(t0)
  t2 = t1
  return t2
  return
`)
    lower_selftest_expect_xir("exceptions_test", `function may_fail(flag: boolean) -> integer {
    if flag then {
        throw "boom"
    }
    return 7
}

function catch_typed(which: integer) -> string {
    try {
        if which == 0 then {
            throw "text"
        } else {
            throw 123
        }
    } catch value: string {
        return "string:" + value
    } catch value: integer {
        return "int:" + string(value)
    }
    return "none"
}

function catch_any() -> string {
    try {
        throw "plain"
    } catch problem {
        return "any:" + problem
    }
}

function finally_paths(flag: boolean) -> integer {
    let mutable x = 0
    try {
        x = 1
        if flag then {
            throw "bad"
        }
        x = 2
    } catch problem: string {
        x = 3
        print("caught " + problem)
    } finally {
        x += 10
        print("finally " + string(x))
    }
    return x
}

function return_with_finally() -> integer {
    let mutable x = 1
    try {
        x = 2
        return x
    } finally {
        x = 99
        print("return finally " + string(x))
    }
}

function loop_with_finally() {
    let mutable i = 0
    while i < 3 {
        try {
            i += 1
            if i == 1 then {
                continue
            }
            if i == 3 then {
                break
            }
            print("body " + string(i))
        } finally {
            print("loop finally " + string(i))
        }
    }
}

function nested_throw(which: integer) -> string {
    try {
        try {
            if which == 0 then {
                throw "inner"
            }
            throw 42
        } catch problem: string {
            throw "wrapped " + problem
        } finally {
            print("inner finally")
        }
    } catch problem: string {
        return "outer " + problem
    } catch value: integer {
        return "outer int " + string(value)
    } finally {
        print("outer finally")
    }
    return "unreachable"
}

function closure_throw() -> string {
    let f = function () -> integer {
        throw "from closure"
    }
    try {
        return string(f())
    } catch problem: string {
        return "caught " + problem
    }
}

function main() {
    print(may_fail(false))
    print(catch_typed(0))
    print(catch_typed(1))
    print(catch_any())
    print(finally_paths(false))
    print(finally_paths(true))
    print(return_with_finally())
    loop_with_finally()
    print(nested_throw(0))
    print(nested_throw(1))
    print(closure_throw())
}
`, `constant initialization:
function may_fail(slots=4, params=[t0]):
  if not t0 jump L0
  t1 = string "boom"
  throw t1
L0:
  t2 = int 7
  t3 = t2
  return t3
  return
function catch_typed(slots=19, params=[t0]):
  t1 = int 0
  t2 = t0 == t1
  if not t2 jump L3
  t3 = string "text"
  set_throw t3
  jump L0
  jump L4
L3:
  t4 = int 123
  set_throw t4
  jump L0
L4:
  jump L1
L0:
  t5 = get_thrown
  t6 = t5 is string
  if not t6 jump L5
  clear_throw
  t7 = t5
  t8 = string "string:"
  t9 = t8 + t7
  t10 = t9
  return t10
  jump L1
L5:
  t11 = t5 is integer
  if not t11 jump L6
  clear_throw
  t12 = t5
  t13 = string "int:"
  t14 = string(t12)
  t15 = t13 + t14
  t16 = t15
  return t16
  jump L1
L6:
  rethrow
L1:
  t17 = string "none"
  t18 = t17
  return t18
  return
function catch_any(slots=6, params=[]):
  t0 = string "plain"
  set_throw t0
  jump L0
  jump L1
L0:
  t1 = get_thrown
  clear_throw
  t2 = t1
  t3 = string "any:"
  t4 = t3 + t2
  t5 = t4
  return t5
  jump L1
  rethrow
L1:
  return
function finally_paths(slots=29, params=[t0]):
  t1 = int 0
  t2 = t1
  t3 = int 1
  t2 = t3
  if not t0 jump L4
  t4 = string "bad"
  set_throw t4
  jump L0
L4:
  t5 = int 2
  t2 = t5
  jump L1
L0:
  t6 = get_thrown
  t7 = t6 is string
  if not t7 jump L7
  clear_throw
  t8 = t6
  t9 = int 3
  t2 = t9
  t10 = string "caught "
  t11 = t10 + t8
  t12 = builtin print(t11)
  jump L1
L7:
  jump L6
L1:
  t13 = t2
  t14 = int 10
  t15 = t13 + t14
  t2 = t15
  t16 = string "finally "
  t17 = string(t2)
  t18 = t16 + t17
  t19 = builtin print(t18)
  jump L2
L6:
  t20 = get_thrown
  clear_throw
  t21 = t2
  t22 = int 10
  t23 = t21 + t22
  t2 = t23
  t24 = string "finally "
  t25 = string(t2)
  t26 = t24 + t25
  t27 = builtin print(t26)
  set_throw t20
  rethrow
L2:
  t28 = t2
  return t28
  return
function return_with_finally(slots=21, params=[]):
  t0 = int 1
  t1 = t0
  t2 = int 2
  t1 = t2
  t3 = t1
  t4 = int 99
  t1 = t4
  t5 = string "return finally "
  t6 = string(t1)
  t7 = t5 + t6
  t8 = builtin print(t7)
  return t3
  jump L1
L0:
  t9 = get_thrown
  jump L4
L1:
  t10 = int 99
  t1 = t10
  t11 = string "return finally "
  t12 = string(t1)
  t13 = t11 + t12
  t14 = builtin print(t13)
  jump L2
L4:
  t15 = get_thrown
  clear_throw
  t16 = int 99
  t1 = t16
  t17 = string "return finally "
  t18 = string(t1)
  t19 = t17 + t18
  t20 = builtin print(t19)
  set_throw t15
  rethrow
L2:
  return
function loop_with_finally(slots=33, params=[]):
  t0 = int 0
  t1 = t0
L0:
  t2 = int 3
  t3 = t1 < t2
  if not t3 jump L1
  t4 = t1
  t5 = int 1
  t6 = t4 + t5
  t1 = t6
  t7 = int 1
  t8 = t1 == t7
  if not t8 jump L6
  t9 = string "loop finally "
  t10 = string(t1)
  t11 = t9 + t10
  t12 = builtin print(t11)
  jump L0
L6:
  t13 = int 3
  t14 = t1 == t13
  if not t14 jump L8
  t15 = string "loop finally "
  t16 = string(t1)
  t17 = t15 + t16
  t18 = builtin print(t17)
  jump L1
L8:
  t19 = string "body "
  t20 = string(t1)
  t21 = t19 + t20
  t22 = builtin print(t21)
  jump L3
L2:
  t23 = get_thrown
  jump L10
L3:
  t24 = string "loop finally "
  t25 = string(t1)
  t26 = t24 + t25
  t27 = builtin print(t26)
  jump L4
L10:
  t28 = get_thrown
  clear_throw
  t29 = string "loop finally "
  t30 = string(t1)
  t31 = t29 + t30
  t32 = builtin print(t31)
  set_throw t28
  rethrow
L4:
  jump L0
L1:
  return
function nested_throw(slots=38, params=[t0]):
  t1 = int 0
  t2 = t0 == t1
  if not t2 jump L8
  t3 = string "inner"
  set_throw t3
  jump L4
L8:
  t4 = int 42
  set_throw t4
  jump L4
  jump L5
L4:
  t5 = get_thrown
  t6 = t5 is string
  if not t6 jump L11
  clear_throw
  t7 = t5
  t8 = string "wrapped "
  t9 = t8 + t7
  set_throw t9
  jump L10
  jump L5
L11:
  jump L10
L5:
  t10 = string "inner finally"
  t11 = builtin print(t10)
  jump L6
L10:
  t12 = get_thrown
  clear_throw
  t13 = string "inner finally"
  t14 = builtin print(t13)
  set_throw t12
  jump L0
L6:
  jump L1
L0:
  t15 = get_thrown
  t16 = t15 is string
  if not t16 jump L13
  clear_throw
  t17 = t15
  t18 = string "outer "
  t19 = t18 + t17
  t20 = t19
  t21 = string "outer finally"
  t22 = builtin print(t21)
  return t20
  jump L1
L13:
  t23 = t15 is integer
  if not t23 jump L14
  clear_throw
  t24 = t15
  t25 = string "outer int "
  t26 = string(t24)
  t27 = t25 + t26
  t28 = t27
  t29 = string "outer finally"
  t30 = builtin print(t29)
  return t28
  jump L1
L14:
  jump L12
L1:
  t31 = string "outer finally"
  t32 = builtin print(t31)
  jump L2
L12:
  t33 = get_thrown
  clear_throw
  t34 = string "outer finally"
  t35 = builtin print(t34)
  set_throw t33
  rethrow
L2:
  t36 = string "unreachable"
  t37 = t36
  return t37
  return
function closure_throw(slots=11, params=[]):
  t0 = closure $anon_0[]
  t1 = t0
  t2 = call_closure t1()
  if throw jump L0
  t3 = string(t2)
  t4 = t3
  return t4
  jump L1
L0:
  t5 = get_thrown
  t6 = t5 is string
  if not t6 jump L3
  clear_throw
  t7 = t5
  t8 = string "caught "
  t9 = t8 + t7
  t10 = t9
  return t10
  jump L1
L3:
  rethrow
L1:
  return
function main(slots=28, params=[]):
  t0 = false
  t1 = call may_fail(t0)
  if throw jump L0
  t2 = builtin print(t1)
  t3 = int 0
  t4 = call catch_typed(t3)
  if throw jump L0
  t5 = builtin print(t4)
  t6 = int 1
  t7 = call catch_typed(t6)
  if throw jump L0
  t8 = builtin print(t7)
  t9 = call catch_any()
  if throw jump L0
  t10 = builtin print(t9)
  t11 = false
  t12 = call finally_paths(t11)
  if throw jump L0
  t13 = builtin print(t12)
  t14 = true
  t15 = call finally_paths(t14)
  if throw jump L0
  t16 = builtin print(t15)
  t17 = call return_with_finally()
  if throw jump L0
  t18 = builtin print(t17)
  t19 = call loop_with_finally()
  if throw jump L0
  t20 = int 0
  t21 = call nested_throw(t20)
  if throw jump L0
  t22 = builtin print(t21)
  t23 = int 1
  t24 = call nested_throw(t23)
  if throw jump L0
  t25 = builtin print(t24)
  t26 = call closure_throw()
  if throw jump L0
  t27 = builtin print(t26)
  return
L0:
  rethrow
function $anon_0(slots=1, params=[]):
  t0 = string "from closure"
  throw t0
  return
`)
    lower_selftest_expect_xir("concurrency_test", `function double_worker(input: Channel<integer>, output: Channel<integer>) {
    let value = input.receive()
    output.send(value * 2)
}

function shared_counter() -> integer {
    let mutable total = 0
    let inner = Channel<integer>()
    let done = Channel<integer>()
    concurrently {
        concurrently {
            total = total + 1
            total = total + 2
            inner.send(0)
        }
        inner.receive()
        done.send(total)
    }
    let result = done.receive()
    return result
}

function task_error() -> string {
    try {
        task_failure()
    } catch problem: string {
        return "caught " + problem
    }
    return "unreachable"
}

function task_failure() -> integer {
    concurrently {
        throw "task failed"
    }
    return 1
}

function main() {
    let input = Channel<integer>()
    let output = Channel<integer>()
    concurrently {
        double_worker(input, output)
    }
    input.send(21)
    print(output.receive())

    let text_channel = Channel<string>()
    concurrently {
        text_channel.send("hello")
    }
    wait for any {
        let text = text_channel.receive() => { print(text) }
    }

    let handshake = Channel<integer>()
    concurrently {
        let value = handshake.receive()
        print(value + 1)
    }
    wait for any {
        handshake.send(41) => { print("sent") }
    }

    let left = Channel<integer>()
    let right = Channel<integer>()
    concurrently { left.send(3) }
    concurrently { right.send(4) }
    let mutable sum = 0
    let mutable picks = 0
    while picks < 2 {
        wait for any {
            let x = left.receive() => { sum += x; picks += 1 }
            let y = right.receive() => { sum += y; picks += 1 }
        }
    }
    print(sum)

    print(shared_counter())
    print(task_error())
}
`, `constant initialization:
function double_worker(slots=7, params=[t0, t1]):
  t2 = channel_receive(t0)
  t3 = t2
  t4 = int 2
  t5 = t3 * t4
  channel_send(t1, t5)
  t6 = ()
  return
function shared_counter(slots=15, params=[]):
  t0 = builtin _runtime_task_group_new()
  t1 = int 0
  t2 = box(t1)
  t3 = channel_new()
  t4 = t3
  t5 = channel_new()
  t6 = t5
  t7 = closure $anon_0[t2, t4, t6]
  t8 = builtin _runtime_task_spawn(t0, t7)
  t9 = channel_receive(t6)
  t10 = t9
  t11 = t10
  t12 = builtin _runtime_task_join_all(t0)
  if throw jump L0
  return t11
  t13 = builtin _runtime_task_join_all(t0)
  if throw jump L0
  return
L0:
  t14 = builtin _runtime_task_join_all(t0)
  rethrow
function task_error(slots=9, params=[]):
  t0 = call task_failure()
  if throw jump L0
  jump L1
L0:
  t1 = get_thrown
  t2 = t1 is string
  if not t2 jump L3
  clear_throw
  t3 = t1
  t4 = string "caught "
  t5 = t4 + t3
  t6 = t5
  return t6
  jump L1
L3:
  rethrow
L1:
  t7 = string "unreachable"
  t8 = t7
  return t8
  return
function task_failure(slots=8, params=[]):
  t0 = builtin _runtime_task_group_new()
  t1 = closure $anon_1[]
  t2 = builtin _runtime_task_spawn(t0, t1)
  t3 = int 1
  t4 = t3
  t5 = builtin _runtime_task_join_all(t0)
  if throw jump L0
  return t4
  t6 = builtin _runtime_task_join_all(t0)
  if throw jump L0
  return
L0:
  t7 = builtin _runtime_task_join_all(t0)
  rethrow
function main(slots=77, params=[]):
  t0 = builtin _runtime_task_group_new()
  t1 = channel_new()
  t2 = t1
  t3 = channel_new()
  t4 = t3
  t5 = closure $anon_2[t2, t4]
  t6 = builtin _runtime_task_spawn(t0, t5)
  t7 = int 21
  channel_send(t2, t7)
  t8 = ()
  t9 = channel_receive(t4)
  t10 = builtin print(t9)
  t11 = channel_new()
  t12 = t11
  t13 = closure $anon_3[t12]
  t14 = builtin _runtime_task_spawn(t0, t13)
  t16 = builtin _runtime_channel_add_receive_offer(t12)
L0:
  t17 = builtin _runtime_channel_can_receive(t12)
  if t17 jump L3
  t18 = builtin _runtime_wait_channel_change()
  jump L0
L3:
  t19 = builtin _runtime_channel_remove_receive_offer(t12)
  t15 = channel_receive(t12)
  t20 = t15
  t21 = builtin print(t20)
  jump L1
L2:
  fail "wait for any pattern did not match"
L1:
  t22 = channel_new()
  t23 = t22
  t24 = closure $anon_4[t23]
  t25 = builtin _runtime_task_spawn(t0, t24)
  t26 = int 41
L4:
  t27 = builtin _runtime_channel_can_send(t23)
  if t27 jump L7
  t28 = builtin _runtime_wait_channel_change()
  jump L4
L7:
  channel_send(t23, t26)
  t29 = string "sent"
  t30 = builtin print(t29)
  jump L5
L6:
  fail "wait for any pattern did not match"
L5:
  t31 = channel_new()
  t32 = t31
  t33 = channel_new()
  t34 = t33
  t35 = closure $anon_5[t32]
  t36 = builtin _runtime_task_spawn(t0, t35)
  t37 = closure $anon_6[t34]
  t38 = builtin _runtime_task_spawn(t0, t37)
  t39 = int 0
  t40 = box(t39)
  t41 = int 0
  t42 = box(t41)
L8:
  t43 = box_get(t42)
  t44 = int 2
  t45 = t43 < t44
  if not t45 jump L9
  t48 = builtin _runtime_channel_add_receive_offer(t32)
  t49 = builtin _runtime_channel_add_receive_offer(t34)
L10:
  t50 = builtin _runtime_channel_can_receive(t32)
  if t50 jump L13
  t51 = builtin _runtime_channel_can_receive(t34)
  if t51 jump L14
  t52 = builtin _runtime_wait_channel_change()
  jump L10
L13:
  t53 = builtin _runtime_channel_remove_receive_offer(t32)
  t54 = builtin _runtime_channel_remove_receive_offer(t34)
  t46 = channel_receive(t32)
  t55 = t46
  t56 = box_get(t40)
  t57 = t56 + t55
  box_set(t40, t57)
  t58 = box_get(t42)
  t59 = int 1
  t60 = t58 + t59
  box_set(t42, t60)
  jump L11
L14:
  t61 = builtin _runtime_channel_remove_receive_offer(t32)
  t62 = builtin _runtime_channel_remove_receive_offer(t34)
  t47 = channel_receive(t34)
  t63 = t47
  t64 = box_get(t40)
  t65 = t64 + t63
  box_set(t40, t65)
  t66 = box_get(t42)
  t67 = int 1
  t68 = t66 + t67
  box_set(t42, t68)
  jump L11
L12:
  fail "wait for any pattern did not match"
L11:
  jump L8
L9:
  t69 = box_get(t40)
  t70 = builtin print(t69)
  t71 = call shared_counter()
  if throw jump L15
  t72 = builtin print(t71)
  t73 = call task_error()
  if throw jump L15
  t74 = builtin print(t73)
  t75 = builtin _runtime_task_join_all(t0)
  if throw jump L15
  return
L15:
  t76 = builtin _runtime_task_join_all(t0)
  rethrow
function $anon_0(slots=11, params=[t0, t1, t2]):
  t3 = builtin _runtime_task_group_new()
  t4 = closure $anon_7[t0, t1]
  t5 = builtin _runtime_task_spawn(t3, t4)
  t6 = channel_receive(t1)
  t7 = box_get(t0)
  channel_send(t2, t7)
  t8 = ()
  t9 = builtin _runtime_task_join_all(t3)
  if throw jump L0
  return
L0:
  t10 = builtin _runtime_task_join_all(t3)
  rethrow
function $anon_1(slots=1, params=[]):
  t0 = string "task failed"
  throw t0
  return
function $anon_2(slots=3, params=[t0, t1]):
  t2 = call double_worker(t0, t1)
  if throw jump L0
  return
L0:
  rethrow
function $anon_3(slots=3, params=[t0]):
  t1 = string "hello"
  channel_send(t0, t1)
  t2 = ()
  return
function $anon_4(slots=6, params=[t0]):
  t1 = channel_receive(t0)
  t2 = t1
  t3 = int 1
  t4 = t2 + t3
  t5 = builtin print(t4)
  return
function $anon_5(slots=3, params=[t0]):
  t1 = int 3
  channel_send(t0, t1)
  t2 = ()
  return
function $anon_6(slots=3, params=[t0]):
  t1 = int 4
  channel_send(t0, t1)
  t2 = ()
  return
function $anon_7(slots=10, params=[t0, t1]):
  t2 = box_get(t0)
  t3 = int 1
  t4 = t2 + t3
  box_set(t0, t4)
  t5 = box_get(t0)
  t6 = int 2
  t7 = t5 + t6
  box_set(t0, t7)
  t8 = int 0
  channel_send(t1, t8)
  t9 = ()
  return
`)
    lower_selftest_expect_xir("syntax_control_flow", `function may_fail(fail: boolean) -> integer {
    if fail then {
        throw "boom"
    }
    return 7
}

function main() {
    let mutable i = 0
    let mutable total = 0
    while i < 4 {
        i += 1
        if i == 2 then { continue }
        total += i
    }
    print(total)

    let mutable count = 0
    loop {
        count += 1
        if count >= 3 then { break }
    }
    print(count)

    let mutable labeled = 0
    outer: for x in 0 until 4 {
        for y in 0 until 4 {
            if y == 2 then { continue outer }
            if x == 3 then { break outer }
            labeled += 1
        }
    }
    print(labeled)

    try {
        print(may_fail(true))
    } catch e: string {
        print("caught:{e}")
    } finally {
        print("finally")
    }
    print(may_fail(false))
}
`, `constant initialization:
function may_fail(slots=4, params=[t0]):
  if not t0 jump L0
  t1 = string "boom"
  throw t1
L0:
  t2 = int 7
  t3 = t2
  return t3
  return
function main(slots=62, params=[]):
  t0 = int 0
  t1 = t0
  t2 = int 0
  t3 = t2
L0:
  t4 = int 4
  t5 = t1 < t4
  if not t5 jump L1
  t6 = t1
  t7 = int 1
  t8 = t6 + t7
  t1 = t8
  t9 = int 2
  t10 = t1 == t9
  if not t10 jump L2
  jump L0
L2:
  t11 = t3
  t12 = t11 + t1
  t3 = t12
  jump L0
L1:
  t13 = builtin print(t3)
  t14 = int 0
  t15 = t14
L4:
  t16 = t15
  t17 = int 1
  t18 = t16 + t17
  t15 = t18
  t19 = int 3
  t20 = t15 >= t19
  if not t20 jump L6
  jump L5
L6:
  jump L4
L5:
  t21 = builtin print(t15)
  t22 = int 0
  t23 = t22
  t24 = int 0
  t25 = int 4
  t26 = t24
L8:
  t27 = t26 < t25
  if not t27 jump L10
  t28 = int 0
  t29 = int 4
  t30 = t28
L11:
  t31 = t30 < t29
  if not t31 jump L13
  t32 = int 2
  t33 = t30 == t32
  if not t33 jump L14
  jump L9
L14:
  t34 = int 3
  t35 = t26 == t34
  if not t35 jump L16
  jump L10
L16:
  t36 = t23
  t37 = int 1
  t38 = t36 + t37
  t23 = t38
L12:
  t39 = int 1
  t40 = t30 + t39
  t30 = t40
  jump L11
L13:
L9:
  t41 = int 1
  t42 = t26 + t41
  t26 = t42
  jump L8
L10:
  t43 = builtin print(t23)
  t44 = true
  t45 = call may_fail(t44)
  if throw jump L18
  t46 = builtin print(t45)
  jump L19
L18:
  t47 = get_thrown
  t48 = t47 is string
  if not t48 jump L23
  clear_throw
  t49 = t47
  t50 = string "caught:"
  t51 = string(t49)
  t52 = concat t50 t51
  t53 = builtin print(t52)
  jump L19
L23:
  jump L22
L19:
  t54 = string "finally"
  t55 = builtin print(t54)
  jump L20
L22:
  t56 = get_thrown
  clear_throw
  t57 = string "finally"
  t58 = builtin print(t57)
  set_throw t56
  rethrow
L20:
  t59 = false
  t60 = call may_fail(t59)
  if throw jump L24
  t61 = builtin print(t60)
  return
L24:
  rethrow
`)
    lower_selftest_expect_xir("syntax_declarations", `module demo

export alias Number = integer
export newtype Score = integer
export constant ZERO = 0

export record Point {
    x: integer,
    y: integer,
    function sum(self) -> integer {
        return self.x + self.y
    }
}

export record Box<T> {
    name: string,
    value: T,
    function describe(self) -> string {
        return "{self.name}={self.value}"
    }
}

export choice Color {
    red,
    green,
    blue(brightness: integer),
}

export interface Printable {
    function show(self) -> string
    function name(self) -> string
}

function main() {
    let p: Point = Point(x: 1, y: 2)
    let p2 = Point(3, 4)
    let b = Box(value: 3, name: "v")
    let score: Score = 9
    print(p.x + p.y)
    print(p.sum())
    print(p2.sum())
    print(b.describe())
    print(Color.red)
    print(Color.green)
    print(Color.blue(brightness: 7))
    print(ZERO)
    let n: Number = 5
    print(n + score)
}
`, `record Point #0
record Box #1
choice Color #2
  variant red #0
  variant green #1
  variant blue #2
constant initialization:
  t0 = int 0
  global ZERO = t0
function main(slots=37, params=[]):
  t0 = int 1
  t1 = int 2
  t2 = record#0(t0, t1)
  t3 = t2
  t4 = int 3
  t5 = int 4
  t6 = record#0(t4, t5)
  t7 = t6
  t8 = int 3
  t9 = string "v"
  t10 = record#1(t9, t8)
  t11 = t10
  t12 = int 9
  t13 = t12
  t14 = typed_field(t3, x, record#0, 0)
  t15 = typed_field(t3, y, record#0, 1)
  t16 = t14 + t15
  t17 = builtin print(t16)
  t18 = call Point#sum(t3)
  if throw jump L0
  t19 = builtin print(t18)
  t20 = call Point#sum(t7)
  if throw jump L0
  t21 = builtin print(t20)
  t22 = call Box#describe(t11)
  if throw jump L0
  t23 = builtin print(t22)
  t24 = choice#2.0()
  t25 = builtin print(t24)
  t26 = choice#2.1()
  t27 = builtin print(t26)
  t28 = int 7
  t29 = choice#2.2(t28)
  t30 = builtin print(t29)
  t31 = global ZERO
  t32 = builtin print(t31)
  t33 = int 5
  t34 = t33
  t35 = t34 + t13
  t36 = builtin print(t35)
  return
L0:
  rethrow
function Point#sum(slots=5, params=[t0]):
  t1 = typed_field(t0, x, record#0, 0)
  t2 = typed_field(t0, y, record#0, 1)
  t3 = t1 + t2
  t4 = t3
  return t4
  return
function Box#describe(slots=9, params=[t0]):
  t1 = typed_field(t0, name, record#1, 0)
  t2 = string(t1)
  t3 = string "="
  t4 = typed_field(t0, value, record#1, 1)
  t5 = string(t4)
  t6 = concat t2 t3
  t7 = concat t6 t5
  t8 = t7
  return t8
  return
`)
    lower_selftest_expect_xir("syntax_types", `alias IntList = [integer]
alias Dict = {string: integer}
alias Callback = function(integer, string) -> boolean
alias Union = integer | string

record Entry {
    values: IntList,
}

function main() {
    let xs: IntList = [1, 2, 3]
    let d: Dict = {"a": 1, "b": 2}
    print(xs[from 0 until 2])
    print(d["a"] + d["b"])
    let x: any = 5
    if x is integer then {
        let y = x as integer
        print(y + 1)
    }
    print(3 in [1, 2, 3])
    print("b" in {"a": 1, "b": 2})
    let fn: Callback = function (n: integer, s: string) -> boolean { return n > 0 and s == "ok" }
    print(fn(2, "ok"))
    let e = Entry(values: xs)
    print(e.values[1])
}
`, `record Entry #0
constant initialization:
function main(slots=56, params=[]):
  t0 = int 1
  t1 = int 2
  t2 = int 3
  t3 = [t0, t1, t2]
  t4 = t3
  t5 = string "a"
  t6 = int 1
  t7 = string "b"
  t8 = int 2
  t9 = {t5: t6, t7: t8}
  t10 = t9
  t11 = int 0
  t12 = int 2
  t13 = t4[from t11 until t12]
  t14 = builtin print(t13)
  t15 = string "a"
  t16 = t10[t15]
  t17 = string "b"
  t18 = t10[t17]
  t19 = t16 + t18
  t20 = builtin print(t19)
  t21 = int 5
  t22 = t21
  t23 = t22 is integer
  if not t23 jump L0
  t24 = t22 as integer
  t25 = t24
  t26 = int 1
  t27 = t25 + t26
  t28 = builtin print(t27)
L0:
  t29 = int 3
  t30 = int 1
  t31 = int 2
  t32 = int 3
  t33 = [t30, t31, t32]
  t34 = t29 in t33
  t35 = builtin print(t34)
  t36 = string "b"
  t37 = string "a"
  t38 = int 1
  t39 = string "b"
  t40 = int 2
  t41 = {t37: t38, t39: t40}
  t42 = t36 in t41
  t43 = builtin print(t42)
  t44 = closure $anon_0[]
  t45 = t44
  t46 = int 2
  t47 = string "ok"
  t48 = call_closure t45(t46, t47)
  if throw jump L2
  t49 = builtin print(t48)
  t50 = record#0(t4)
  t51 = t50
  t52 = typed_field(t51, values, record#0, 0)
  t53 = int 1
  t54 = t52[t53]
  t55 = builtin print(t54)
  return
L2:
  rethrow
function $anon_0(slots=8, params=[t0, t1]):
  t2 = false
  t3 = int 0
  t4 = t0 > t3
  if not t4 jump L0
  t5 = string "ok"
  t6 = t1 == t5
  t2 = t6
L0:
  t7 = t2
  return t7
  return
`)
    lower_selftest_expect_xir("synth_constants", `constant A = 3
constant B = A + 4
constant F = 1.5
function main() {
    let x = ~A
    print(string(x) + "," + string(B) + "," + string(F))
}
`, `constant initialization:
  t0 = int 3
  global A = t0
  t1 = global A
  t2 = int 4
  t3 = t1 + t2
  global B = t3
  t4 = float 0x3ff8000000000000
  global F = t4
function main(slots=15, params=[]):
  t0 = global A
  t1 = ~ t0
  t2 = t1
  t3 = string(t2)
  t4 = string ","
  t5 = t3 + t4
  t6 = global B
  t7 = string(t6)
  t8 = t5 + t7
  t9 = string ","
  t10 = t8 + t9
  t11 = global F
  t12 = string(t11)
  t13 = t10 + t12
  t14 = builtin print(t13)
  return
`)
}

function test_asm_support() {
    lower_selftest_expect_xir("inline_and_global_asm", `asm(".globl asm_fixture_value\n.data\nasm_fixture_value:\n.quad 7\n")

function add_asm(mutable x: integer) -> integer {
    asm("addq $3, %0", outputs: [["+r", x]])
    return x
}

naked function asm_ret() -> integer {
    naked_asm("movl $9, %eax\nret")
}

function main() {
    let mutable total = 1
    asm("addq %1, %0", outputs: [["+r", total]], inputs: [["r", 5]], clobbers: ["cc"])
    print(string(total + add_asm(2) + asm_ret()))
}
`, `constant initialization:
function add_asm(slots=3, params=[t0]):
  t1 = asm "addq $3, %0" outs[+r t0] ins[] clobbers[]
  t2 = t0
  return t2
  return
function asm_ret(slots=1, params=[]):
  t0 = asm "movl $9, %eax\nret" outs[] ins[] clobbers[]
  return
function main(slots=11, params=[]):
  t0 = int 1
  t1 = t0
  t2 = int 5
  t3 = asm "addq %1, %0" outs[+r t1] ins[r t2] clobbers[cc]
  t4 = int 2
  t5 = call add_asm(t4)
  if throw jump L0
  t6 = t1 + t5
  t7 = call asm_ret()
  if throw jump L0
  t8 = t6 + t7
  t9 = string(t8)
  t10 = builtin print(t9)
  return
L0:
  rethrow
`)
    let global_prog = lower_selftest_parse_ok("global_asm_field", `asm("nop")
asm("hlt")
function main() {}
`)
    when stage1_lower_lower_program_result(global_prog) is {
        Result.ok(value: program_xir) => {
            testing.equal(program_xir.global_asm.length(), 2, "global asm count")
            testing.equal(program_xir.global_asm[0], "nop", "global asm 0")
            testing.equal(program_xir.global_asm[1], "hlt", "global asm 1")
        }
        Result.error(problem: e) => {
            testing.fail("global asm field: expected lowering to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }

    lower_selftest_expect_error("asm_naked_outside", `function main() { naked_asm("nop") }
`, 1, 19, "`naked_asm` can only be used inside a `naked function`")
    lower_selftest_expect_error("asm_operands_in_naked", `naked function f() { naked_asm("nop", clobbers: ["memory"]) }
`, 1, 22, "asm in a naked function cannot have operands or clobbers")
    lower_selftest_expect_error("asm_non_asm_naked", `naked function f() { print(1) }
`, 1, 22, "a naked function body may contain only asm statements")
    lower_selftest_expect_error("asm_empty_naked", `naked function f() {}
`, 1, 7, "a naked function needs at least one asm statement")
    lower_selftest_expect_error("asm_bad_output_constraint", `function main() { let mutable x = 0
    asm("nop", outputs: [["r", x]]) }
`, 2, 26, "an asm output constraint must start with `=` or `+`")
    lower_selftest_expect_error("asm_empty_output_constraint", `function main() { let mutable x = 0
    asm("nop", outputs: [["", x]]) }
`, 2, 26, "an asm output constraint cannot be empty")
    lower_selftest_expect_error("asm_immutable_output", `function main() { let x = 0
    asm("nop", outputs: [["=r", x]]) }
`, 2, 26, "inline asm output `x` must be declared with `let mutable`")
    lower_selftest_expect_error("asm_unknown_output", `function main() { let mutable x = 0
    asm("nop", outputs: [["=r", missing]]) }
`, 2, 26, "unknown inline asm output variable `missing`")
    lower_selftest_expect_error("asm_nonvar_output", `function main() { let mutable x = 0
    asm("nop", outputs: [["=r", 1]]) }
`, 2, 26, "an inline asm output must be a mutable variable")
    lower_selftest_expect_error("asm_empty_input_constraint", `function main() { let mutable x = 0
    asm("nop", inputs: [["", x]]) }
`, 2, 25, "an asm input constraint cannot be empty")
    lower_selftest_expect_error("asm_bad_input_type", `function main() { let mutable x = 0
    asm("nop", inputs: [["r", "str"]]) }
`, 2, 25, "an inline asm operand must be an integer, float, boolean, or character")
    lower_selftest_expect_error("asm_empty_clobber", `function main() { let mutable x = 0
    asm("nop", clobbers: ["  "]) }
`, 2, 5, "an asm clobber cannot be empty")
    lower_selftest_expect_error("asm_boxed_output", `function main() { let mutable x = 0
    let f = function () { x += 1; return x }
    asm("nop", outputs: [["=r", x]]) }
`, 3, 26, "inline asm output cannot target a captured mutable variable")
}

// ---------------------------------------------------------------- negative diagnostics

function test_negative_diagnostics() {
    lower_selftest_expect_error("assign_let", `function main() {
    let x = 1
    x = 2
}
`, 3, 5, "cannot assign to `x` because it is not declared with `let mutable`")
    lower_selftest_expect_error("unknown_name", `function main() {
    print(does_not_exist)
}
`, 2, 11, "unknown name `does_not_exist`")
    lower_selftest_expect_error("arity_missing", `function add(a: integer, b: integer) -> integer { return a + b }
function main() {
    print(add(1))
}
`, 3, 11, "missing argument `b` for function `add`")
    lower_selftest_expect_error("too_many_args", `function f(a: integer) -> integer { return a }
function main() { f(1, 2) }
`, 2, 24, "too many arguments for function `f`")
    lower_selftest_expect_error("dup_local", `function main() {
    let x = 1
    let x = 2
    print(x)
}
`, 3, 5, "`x` is already declared in this block; choose a new name or use an inner block to shadow it")
    lower_selftest_expect_error("dup_decl", `function foo() {}
function foo() {}
`, 2, 1, "`foo` is declared more than once in this module")
    lower_selftest_expect_error("bad_as", `function main() {
    let x = 1 as NoSuchType
    print(x)
}
`, 2, 13, "unknown type `NoSuchType`")
    lower_selftest_expect_error("bad_as_union", `function main() { let x = 1 as integer | string }
`, 1, 27, "`as` needs a single target type, not a union")
    lower_selftest_expect_error("const_assign", `constant K = 5
function main() { K = 6 }
`, 2, 19, "cannot assign to constant `K`")
    lower_selftest_expect_error("wrong_type", `function f(a: integer) -> integer { return a }
function main() { f("x") }
`, 2, 21, "argument `a` of function `f` expects `integer` but got `string`; use `as integer` for an explicit conversion")
    lower_selftest_expect_error("bad_variant", `choice C { a, b }
function main() { let c = C.a; when c is { C.c => {} } }
`, 2, 44, "choice `C` has no variant named `c`")
    lower_selftest_expect_error("dup_field_init", `record P { x: integer }
function main() { let p = P(x: 1, x: 2) }
`, 2, 38, "the argument for `x` of record `P` is given more than once")
    lower_selftest_expect_error("dup_record_field", `record P { x: integer, x: integer }
function main() {}
`, 1, 24, "field `x` appears twice in record `P`")
    lower_selftest_expect_error("dup_variant_field", `choice C { a(x: integer, x: integer) }
function main() {}
`, 1, 26, "field `x` appears twice in variant `C.a`")
    lower_selftest_expect_error("missing_field_init", `record P { x: integer, y: integer }
function main() { let p = P(x: 1) }
`, 2, 27, "missing argument `y` for record `P`")
    lower_selftest_expect_error("immutable_self", `record P {
    x: integer,
    function change(self) { self.x = 2 }
}
function main() {}
`, 3, 29, "this method was not declared with `mutable self`, so it cannot change `self`")
    lower_selftest_expect_error("mutating_method", `record P {
    x: integer,
    function set(self) { self.x = 2 }
}
function main() { let p = P(x: 1); p.set() }
`, 3, 26, "this method was not declared with `mutable self`, so it cannot change `self`")
    lower_selftest_expect_error("variant_pos_extra", `choice C { a }
function main() { let c = C.a; when c is { C.a(x: 1) => {} } }
`, 2, 44, "variant `C.a` has no field named `x`")
    lower_selftest_expect_error("pattern_dup", `function main() { let t = (1, 2); when t is { (x, x) => {} } }
`, 1, 47, "name `x` is bound twice in a pattern")
    lower_selftest_expect_error("bad_module_type", `function main() { let x: no_such_mod.Thing = 1 }
`, 1, 19, "unknown module `no_such_mod` in type `no_such_mod.Thing`")
    lower_selftest_expect_error("call_unknown", `function main() { no_such_fn() }
`, 1, 19, "unknown function or type `no_such_fn`")
    lower_selftest_expect_parse_error("missing_then", `function main() {
    if true { print("x") }
}
`, 2, 13,
        "expected keyword `then` here, but found `{{`")
}

function test_runtime_diagnostics() {
    let throw_source = `function main() {
    throw "oops"
}
`
    lower_selftest_expect_xir_contains("unhandled_throw", throw_source, "  throw t0\n")
    let when_source = `choice C { a, b }
function main() {
    let c = C.a
    when c is {
        C.b => { print("b") }
    }
    print("after")
}
`
    lower_selftest_expect_xir_contains("when_no_match", when_source,
        "fail \"no matching branch in `when`\"")
}

function main() {
    test_lower_codegen_fixtures()
    test_language_fixtures()
    test_asm_support()
    print("ok asm support")
    test_negative_diagnostics()
    test_runtime_diagnostics()
    print("stage1 lower selftest: all checks passed")
}
