// X stage1 self-hosting compiler: stdlib loader selftest (self-contained bundle)
//
// GENERATED FILE: do not edit directly.  Regenerate from
//   compiler/stage1/src/stage1_token.x
//   compiler/stage1/src/stage1_lexer.x
//   compiler/stage1/src/stage1_layout.x
//   compiler/stage1/src/stage1_ast.x
//   compiler/stage1/src/stage1_parser.x
//   compiler/stage1/src/stage1_stdlib_loader.x
//   compiler/stage1/tests/stdlib_loader_selftest_body.x
// with:
//   python -I compiler/stage1/tools/stdlib_loader_generate_selftest.py
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/stdlib_loader_selftest.x
//
// The bundle merges the stage1 token, lexer, layout, AST, parser and stdlib
// loader declarations into one module because the stage0 import loader only
// searches stdlib directories.

import errors
import filesystem
import floattext
import lists
import maps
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

// ---- begin selftest body (tests/stdlib_loader_selftest_body.x) ----
// X stage1 self-hosting compiler: stdlib loader selftest body (template)
//
// Assertions for the flat bundle compiled into tests/stdlib_loader_selftest.x
// by tools/stdlib_loader_generate_selftest.py.  The body has no module
// declaration and no imports; it relies on the bundle banner importing
// errors, filesystem, floattext, lists, maps, os, path, strings and testing
// and on the flat stage1_ / stage1_parser_ / stage1_stdlib_loader_ names.
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/stdlib_loader_selftest.x

function sl_join_strings(items: [string], separator: string) -> string {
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

function sl_contains_string(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function sl_parse_root(label: string, source: string) -> Stage1AstProgram {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => { return program }
        Result.error(problem: e) => {
            testing.fail(label + ": root parse failed: " + e.message)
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

function sl_load_ok(label: string, source: string) -> Stage1AstProgram {
    let program = sl_parse_root(label, source)
    when stage1_stdlib_loader_load_imports_result(program) is {
        Result.ok(value: loaded) => { return loaded }
        Result.error(problem: e) => {
            testing.fail(label + ": expected load to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
    return program
}

function sl_load_error(label: string, source: string) -> Stage1StdlibLoaderError {
    let program = sl_parse_root(label, source)
    when stage1_stdlib_loader_load_imports_result(program) is {
        Result.ok(value: _loaded) => {
            testing.fail(label + ": expected load to fail but it succeeded")
        }
        Result.error(problem: e) => { return e }
    }
    return Stage1StdlibLoaderError(message: "", line: 0, column: 0, offset: 0)
}

function sl_expect_error_contains(label: string, source: string, needle: string) -> Stage1StdlibLoaderError {
    let e = sl_load_error(label, source)
    testing.is_true(strings.contains(e.message, needle),
        label + ": error message `" + e.message + "` should contain `" + needle + "`")
    return e
}

function sl_write_file(file_path: string, content: string) {
    let parent = path.directory_name(file_path)
    when filesystem.create_directories(parent) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("create_directories failed for " + parent + ": " + e.message)
        }
    }
    when filesystem.write_text(file_path, content) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("write_text failed for " + file_path + ": " + e.message)
        }
    }
}

function sl_set_stdlib(root: string) {
    when os.set_environment("X_STDLIB", root) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("set_environment X_STDLIB failed: " + e.message)
        }
    }
}

function sl_restore_env(previous: Option<string>) {
    when previous is {
        Option.some(value: old_value) => {
            os.set_environment("X_STDLIB", old_value)
        }
        Option.none => {
            os.remove_environment("X_STDLIB")
        }
    }
}

function sl_decl_tag(decl: Stage1AstDecl) -> string {
    when decl is {
        Stage1AstDecl.d_module(name: n, pos: _p) => { return "module:" + n }
        Stage1AstDecl.d_import(path: p, alias_name: _a, pos: _p) => { return "import:" + p }
        Stage1AstDecl.d_function(value: fd) => { return "function:" + fd.fname }
        Stage1AstDecl.d_record(value: rd) => { return "record:" + rd.rec_name }
        Stage1AstDecl.d_choice(value: cd) => { return "choice:" + cd.choice_name }
        Stage1AstDecl.d_interface(value: idf) => { return "interface:" + idf.iface_name }
        Stage1AstDecl.d_newtype(name: n, type_params: _tp, ty: _ty, pos: _p) => { return "newtype:" + n }
        Stage1AstDecl.d_alias(name: n, type_params: _tp, ty: _ty, pos: _p) => { return "alias:" + n }
        Stage1AstDecl.d_constant(name: n, ty: _ty, value: _v, pos: _p) => { return "constant:" + n }
        Stage1AstDecl.d_global_asm(template: _t, pos: _p) => { return "global_asm" }
    }
    return "?"
}

function sl_decl_tags_text(program: Stage1AstProgram) -> string {
    let mutable tags: [string] = []
    let mutable i = 0
    while i < program.declarations.length() {
        tags.push(sl_decl_tag(program.declarations[i]))
        i += 1
    }
    return sl_join_strings(tags, ",")
}

function sl_has_decl_tag(program: Stage1AstProgram, tag: string) -> boolean {
    let mutable i = 0
    while i < program.declarations.length() {
        if sl_decl_tag(program.declarations[i]) == tag then {
            return true
        }
        i += 1
    }
    return false
}

function sl_func_module_name(fd: Stage1AstFuncDecl) -> string {
    when fd.fmodule is {
        Option.some(value: m) => { return m }
        Option.none => { return "none" }
    }
    return "none"
}

function sl_find_function(program: Stage1AstProgram, name: string) -> Option<Stage1AstFuncDecl> {
    let mutable i = 0
    while i < program.declarations.length() {
        when program.declarations[i] is {
            Stage1AstDecl.d_function(value: fd) => {
                if fd.fname == name then {
                    return Option.some(value: fd)
                }
            }
            _ => { }
        }
        i += 1
    }
    return Option.none
}

function sl_find_record(program: Stage1AstProgram, name: string) -> Option<Stage1AstRecordDecl> {
    let mutable i = 0
    while i < program.declarations.length() {
        when program.declarations[i] is {
            Stage1AstDecl.d_record(value: rd) => {
                if rd.rec_name == name then {
                    return Option.some(value: rd)
                }
            }
            _ => { }
        }
        i += 1
    }
    return Option.none
}

function sl_expect_func_module(label: string, program: Stage1AstProgram, fname: string, expected: string) {
    when sl_find_function(program, fname) is {
        Option.some(value: fd) => {
            testing.equal(sl_func_module_name(fd), expected, label + ": fmodule of " + fname)
        }
        Option.none => {
            testing.fail(label + ": missing function " + fname)
        }
    }
}

function sl_expect_record_method_module(label: string, program: Stage1AstProgram, rec_name: string, method_name: string, expected: string) {
    when sl_find_record(program, rec_name) is {
        Option.some(value: rd) => {
            let mutable found = false
            let mutable i = 0
            while i < rd.rec_methods.length() {
                if rd.rec_methods[i].fname == method_name then {
                    found = true
                    testing.equal(sl_func_module_name(rd.rec_methods[i]), expected,
                        label + ": fmodule of method " + rec_name + "." + method_name)
                }
                i += 1
            }
            testing.is_true(found, label + ": missing method " + rec_name + "." + method_name)
        }
        Option.none => {
            testing.fail(label + ": missing record " + rec_name)
        }
    }
}

function sl_root_imports_text(program: Stage1AstProgram) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < program.declarations.length() {
        when program.declarations[i] is {
            Stage1AstDecl.d_import(path: p, alias_name: alias_opt, pos: _pos) => {
                let mutable text = p
                when alias_opt is {
                    Option.some(value: a) => { text = p + " as " + a }
                    Option.none => { }
                }
                parts.push(text)
            }
            _ => { }
        }
        i += 1
    }
    return sl_join_strings(parts, ",")
}

function sl_pairs_text(pairs: [(string, string)]) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < pairs.length() {
        let (left, right) = pairs[i]
        parts.push(left + "->" + right)
        i += 1
    }
    return sl_join_strings(parts, ",")
}

function sl_module_imports_for(program: Stage1AstProgram, name: string) -> Option<[(string, string)]> {
    let mutable i = 0
    while i < program.module_imports.length() {
        let (mname, imports) = program.module_imports[i]
        if mname == name then {
            return Option.some(value: imports)
        }
        i += 1
    }
    return Option.none
}

function sl_module_symbols_for(program: Stage1AstProgram, name: string) -> Option<[string]> {
    let mutable i = 0
    while i < program.module_symbols.length() {
        let (mname, symbols) = program.module_symbols[i]
        if mname == name then {
            return Option.some(value: symbols)
        }
        i += 1
    }
    return Option.none
}

function sl_module_exports_for(program: Stage1AstProgram, name: string) -> Option<[string]> {
    let mutable i = 0
    while i < program.module_exports.length() {
        let (mname, exports) = program.module_exports[i]
        if mname == name then {
            return Option.some(value: exports)
        }
        i += 1
    }
    return Option.none
}

function sl_module_imports_text(program: Stage1AstProgram) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < program.module_imports.length() {
        let (mname, imports) = program.module_imports[i]
        parts.push(mname + ":" + sl_pairs_text(imports))
        i += 1
    }
    return sl_join_strings(parts, ";")
}

function sl_module_symbols_text(program: Stage1AstProgram) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < program.module_symbols.length() {
        let (mname, symbols) = program.module_symbols[i]
        parts.push(mname + ":" + sl_join_strings(symbols, ","))
        i += 1
    }
    return sl_join_strings(parts, ";")
}

function sl_module_exports_text(program: Stage1AstProgram) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < program.module_exports.length() {
        let (mname, exports) = program.module_exports[i]
        parts.push(mname + ":" + sl_join_strings(exports, ","))
        i += 1
    }
    return sl_join_strings(parts, ";")
}

function sl_constant_modules_text(program: Stage1AstProgram) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < program.constant_modules.length() {
        let (cname, mname) = program.constant_modules[i]
        parts.push(cname + "=" + mname)
        i += 1
    }
    return sl_join_strings(parts, ",")
}

function sl_expect_symbols_contains(label: string, program: Stage1AstProgram, module_name: string, symbol: string) {
    when sl_module_symbols_for(program, module_name) is {
        Option.some(value: symbols) => {
            testing.is_true(sl_contains_string(symbols, symbol),
                label + ": module_symbols for " + module_name + " should contain " + symbol)
        }
        Option.none => {
            testing.fail(label + ": missing module_symbols for " + module_name)
        }
    }
}

// ---------------------------------------------------------------- fixture tree

function sl_setup_fixture(root: string) {
    sl_write_file(path.join([root, "flatmod.x"]), `module flatmod
export function flat_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "core", "layered.x"]), `module layered
export function layered_value() -> integer {
    return 2
}
`)
    sl_write_file(path.join([root, "core", "text", "nested_a.x"]), `module nested_a
export function nested_a_value() -> integer {
    return 41
}
`)
    sl_write_file(path.join([root, "core", "text", "sub", "nested_b.x"]), `module nested_b
import nested_a
export function nested_b_value() -> integer {
    return nested_a.value() + 1
}
`)
    sl_write_file(path.join([root, "platform", "sys", "deep", "platmod.x"]), `module platmod
export function platmod_value() -> integer {
    return 7
}
`)
    sl_write_file(path.join([root, "ext", "net", "http", "httpx.x"]), `module httpx
export function httpx_value() -> integer {
    return 9
}
`)
    sl_write_file(path.join([root, "core", "dupmod.x"]), `module dupmod
export function dupmod_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "ext", "other", "dupmod.x"]), `module dupmod
export function dupmod_value() -> integer {
    return 2
}
`)
    sl_write_file(path.join([root, "core", "cyc_a.x"]), `module cyc_a
import cyc_b
export function cyc_a_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "core", "cyc_b.x"]), `module cyc_b
import cyc_a
export function cyc_b_value() -> integer {
    return 2
}
`)
    sl_write_file(path.join([root, "core", "selfcyc.x"]), `module selfcyc
import selfcyc
export function selfcyc_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "core", "alpha.x"]), `module alpha
export function alpha_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "ext", "alpha.x"]), `module alpha
export function alpha_value() -> integer {
    return 2
}
`)
    sl_write_file(path.join([root, "core", "wrongname.x"]), `module othername
export function wrong_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "core", "aliasdup.x"]), `module aliasdup
import flatmod as f
import layered as f
export function aliasdup_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "core", "meta_a.x"]), `module meta_a
export function meta_a_fn() -> integer {
    return 1
}
export record MetaRec {
    value: integer,
    function meta_method(self) -> integer {
        return self.value
    }
}
export choice MetaChoice {
    meta_some(value: integer),
    meta_none,
}
export interface MetaIface {
    function meta_iface_fn(self) -> integer
}
export newtype MetaNew = integer
export alias MetaAlias = integer
export constant META_LIMIT: integer = 5
constant META_HIDDEN = 6
`)
    sl_write_file(path.join([root, "core", "meta_b.x"]), `module meta_b
import meta_a
export function meta_b_fn() -> integer {
    return meta_a.meta_a_fn()
}
`)
    sl_write_file(path.join([root, "core", "noexp.x"]), `module noexp
function noexp_fn() -> integer {
    return 3
}
`)
    sl_write_file(path.join([root, "core", "aliasmod.x"]), `module aliasmod
import flatmod as fm
function aliasmod_fn() -> integer {
    return fm.flat_value()
}
`)
    sl_write_file(path.join([root, "core", "badparse.x"]), `module badparse
function broken() {
    let x =
}
`)
    sl_write_file(path.join([root, "core", "nomod.x"]), `function nomod_fn() -> integer {
    return 4
}
`)
}

// ---------------------------------------------------------------- tests

function test_no_imports() {
    let program = sl_load_ok("no-imports",
        `function main() {
}
`)
    testing.equal(sl_decl_tags_text(program), "function:main",
        "no-imports: declarations unchanged")
    testing.equal(sl_module_imports_text(program), "",
        "no-imports: module_imports unchanged")
    testing.equal(sl_module_symbols_text(program), "",
        "no-imports: module_symbols unchanged")
    testing.equal(sl_module_exports_text(program), "",
        "no-imports: module_exports unchanged")
    testing.equal(sl_constant_modules_text(program), "",
        "no-imports: constant_modules unchanged")
}

function test_simple_and_nested_imports() {
    let program = sl_load_ok("simple/nested",
        `import nested_b
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:nested_a_value,function:nested_b_value,import:nested_b,function:main",
        "simple/nested: declaration order")
    sl_expect_func_module("simple/nested", program, "nested_a_value", "nested_a")
    sl_expect_func_module("simple/nested", program, "nested_b_value", "nested_b")
    sl_expect_func_module("simple/nested", program, "main", "none")
    testing.equal(sl_root_imports_text(program), "nested_b as nested_b",
        "simple/nested: root import rewrite")
    testing.equal(sl_module_imports_text(program), "nested_b:nested_a->nested_a",
        "simple/nested: module_imports")
    testing.equal(sl_module_symbols_text(program),
        "nested_a:nested_a_value;nested_b:nested_b_value",
        "simple/nested: module_symbols")
    testing.equal(sl_module_exports_text(program),
        "nested_a:nested_a_value;nested_b:nested_b_value",
        "simple/nested: module_exports")
    testing.equal(sl_constant_modules_text(program), "",
        "simple/nested: constant_modules")
}

function test_legacy_flat_and_layer() {
    let program = sl_load_ok("legacy",
        `import flatmod
import layered
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:flat_value,function:layered_value,import:flatmod,import:layered,function:main",
        "legacy: declaration order")
    sl_expect_func_module("legacy", program, "flat_value", "flatmod")
    sl_expect_func_module("legacy", program, "layered_value", "layered")
    testing.equal(sl_root_imports_text(program), "flatmod as flatmod,layered as layered",
        "legacy: root import rewrite")
    testing.equal(sl_module_imports_text(program), "", "legacy: module_imports")
    testing.equal(sl_module_symbols_text(program),
        "flatmod:flat_value;layered:layered_value",
        "legacy: module_symbols")
    testing.equal(sl_module_exports_text(program),
        "flatmod:flat_value;layered:layered_value",
        "legacy: module_exports")
}

function test_hierarchical_imports() {
    let p1 = sl_load_ok("hier/layer-qualified",
        `import core.text.nested_a
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p1), "function:nested_a_value,import:nested_a,function:main",
        "hier/layer-qualified: declarations")
    testing.equal(sl_root_imports_text(p1), "nested_a as nested_a",
        "hier/layer-qualified: root import rewrite")
    sl_expect_func_module("hier/layer-qualified", p1, "nested_a_value", "nested_a")

    let p2 = sl_load_ok("hier/relative",
        `import net.http.httpx
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p2), "function:httpx_value,import:httpx,function:main",
        "hier/relative: declarations")
    testing.equal(sl_root_imports_text(p2), "httpx as httpx",
        "hier/relative: root import rewrite")
    sl_expect_func_module("hier/relative", p2, "httpx_value", "httpx")

    let p3 = sl_load_ok("hier/quoted",
        `import "ext/net/http/httpx"
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p3), "function:httpx_value,import:httpx,function:main",
        "hier/quoted: declarations")
    testing.equal(sl_root_imports_text(p3), "httpx as httpx",
        "hier/quoted: root import rewrite")

    let p4 = sl_load_ok("hier/platform-qualified",
        `import platform.sys.deep.platmod
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p4), "function:platmod_value,import:platmod,function:main",
        "hier/platform-qualified: declarations")
    sl_expect_func_module("hier/platform-qualified", p4, "platmod_value", "platmod")

    let p5 = sl_load_ok("hier/relative-suffix",
        `import sys.deep.platmod
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p5), "function:platmod_value,import:platmod,function:main",
        "hier/relative-suffix: declarations")

    let p6 = sl_load_ok("hier/qualified-disambiguates",
        `import core.dupmod
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p6), "function:dupmod_value,import:dupmod,function:main",
        "hier/qualified-disambiguates: declarations")
    sl_expect_func_module("hier/qualified-disambiguates", p6, "dupmod_value", "dupmod")
}

function test_duplicate_basename() {
    let e = sl_expect_error_contains("duplicate",
        `import dupmod
function main() {
}
`, "ambiguous module `dupmod`: duplicate module basename found in ")
    testing.is_true(strings.contains(e.message, "core"), "duplicate: message should mention core path")
    testing.is_true(strings.contains(e.message, "ext"), "duplicate: message should mention ext path")
    testing.equal(e.line, 1, "duplicate: error line")
}

function test_unknown_module() {
    let e1 = sl_expect_error_contains("unknown",
        `import does_not_exist_xyz
function main() {
}
`, "unknown module `does_not_exist_xyz`")
    testing.equal(e1.line, 1, "unknown: error line")
    sl_expect_error_contains("unknown/malformed",
        `import "bad..name"
function main() {
}
`, "unknown module `bad..name`")
    sl_expect_error_contains("unknown/digit",
        `import "9bad"
function main() {
}
`, "unknown module `9bad`")
}

function test_circular_imports() {
    let e1 = sl_expect_error_contains("circular",
        `import cyc_a
function main() {
}
`, "circular import involving module `cyc_a`")
    testing.equal(e1.line, 2, "circular: error line inside cyc_b")
    let e2 = sl_expect_error_contains("self-circular",
        `import selfcyc
function main() {
}
`, "circular import involving module `selfcyc`")
    testing.equal(e2.line, 2, "self-circular: error line inside selfcyc")
}

function test_module_name_collision() {
    let e = sl_expect_error_contains("collision",
        `import core.alpha
import ext.alpha
function main() {
}
`, "module name `alpha` collides between `core.alpha` (")
    testing.is_true(strings.contains(e.message, "and `ext.alpha` ("),
        "collision: message should mention ext.alpha")
    testing.equal(e.line, 2, "collision: error line")
}

function test_declared_name_mismatch() {
    let e = sl_expect_error_contains("declared-mismatch",
        `import wrongname
function main() {
}
`, "module `wrongname` declares itself as `othername`")
    testing.equal(e.line, 1, "declared-mismatch: error line")
}

function test_alias_duplicate() {
    let e = sl_expect_error_contains("alias-duplicate",
        `import aliasdup
function main() {
}
`, "the import name `f` is already used by another import")
    testing.equal(e.line, 3, "alias-duplicate: error line")
}

function test_parse_error_wrapping() {
    let e = sl_expect_error_contains("parse-wrap",
        `import badparse
function main() {
}
`, "in module `badparse` (")
    testing.is_true(strings.contains(e.message, "badparse.x"),
        "parse-wrap: message should include module path")
    testing.is_true(e.line > 0, "parse-wrap: error line should be positive")
}

function test_metadata_and_tagging() {
    let program = sl_load_ok("metadata",
        `import meta_b
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:meta_a_fn,record:MetaRec,choice:MetaChoice,interface:MetaIface,newtype:MetaNew,alias:MetaAlias,constant:META_LIMIT,constant:META_HIDDEN,function:meta_b_fn,import:meta_b,function:main",
        "metadata: declaration order")
    sl_expect_func_module("metadata", program, "meta_a_fn", "meta_a")
    sl_expect_func_module("metadata", program, "meta_b_fn", "meta_b")
    sl_expect_func_module("metadata", program, "main", "none")
    sl_expect_record_method_module("metadata", program, "MetaRec", "meta_method", "meta_a")
    testing.equal(sl_module_symbols_text(program),
        "meta_a:meta_a_fn,MetaRec,MetaChoice,MetaIface,MetaNew,MetaAlias,META_LIMIT,META_HIDDEN;meta_b:meta_b_fn",
        "metadata: module_symbols")
    testing.equal(sl_module_exports_text(program),
        "meta_a:meta_a_fn,MetaRec,MetaChoice,MetaIface,MetaNew,MetaAlias,META_LIMIT;meta_b:meta_b_fn",
        "metadata: module_exports")
    testing.equal(sl_constant_modules_text(program),
        "META_LIMIT=meta_a,META_HIDDEN=meta_a",
        "metadata: constant_modules")
    testing.equal(sl_module_imports_text(program), "meta_b:meta_a->meta_a",
        "metadata: module_imports")
    testing.equal(sl_root_imports_text(program), "meta_b as meta_b",
        "metadata: root import rewrite")
}

function test_no_exports_and_alias() {
    let program = sl_load_ok("no-exports/alias",
        `import noexp
import aliasmod as am
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:noexp_fn,function:flat_value,function:aliasmod_fn,import:noexp,import:aliasmod,function:main",
        "no-exports/alias: declaration order")
    sl_expect_func_module("no-exports/alias", program, "noexp_fn", "noexp")
    sl_expect_func_module("no-exports/alias", program, "flat_value", "flatmod")
    sl_expect_func_module("no-exports/alias", program, "aliasmod_fn", "aliasmod")
    testing.equal(sl_root_imports_text(program), "noexp as noexp,aliasmod as am",
        "no-exports/alias: root import rewrite")
    testing.equal(sl_module_imports_text(program), "aliasmod:fm->flatmod",
        "no-exports/alias: module_imports")
    testing.equal(sl_module_symbols_text(program),
        "noexp:noexp_fn;flatmod:flat_value;aliasmod:aliasmod_fn",
        "no-exports/alias: module_symbols")
    testing.equal(sl_module_exports_text(program), "flatmod:flat_value",
        "no-exports/alias: only modules with exports appear in module_exports")
}

function test_diamond_dependency() {
    let program = sl_load_ok("diamond",
        `import nested_b
import nested_a
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:nested_a_value,function:nested_b_value,import:nested_b,import:nested_a,function:main",
        "diamond: nested_a loaded once")
    testing.equal(sl_module_symbols_text(program),
        "nested_a:nested_a_value;nested_b:nested_b_value",
        "diamond: module_symbols once")
    testing.equal(sl_module_imports_text(program), "nested_b:nested_a->nested_a",
        "diamond: module_imports")
}

function test_module_without_header() {
    let program = sl_load_ok("no-header",
        `import nomod
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:nomod_fn,import:nomod,function:main",
        "no-header: declarations")
    sl_expect_func_module("no-header", program, "nomod_fn", "nomod")
    testing.equal(sl_module_symbols_text(program), "nomod:nomod_fn",
        "no-header: module_symbols")
    testing.equal(sl_module_exports_text(program), "",
        "no-header: module_exports")
}

function test_real_stdlib_module() {
    let mutable cwd = "."
    when os.current_directory() is {
        Result.ok(value: dir) => { cwd = dir }
        Result.error(problem: e) => { testing.fail("current_directory failed: " + e.message) }
    }
    let repo_stdlib = path.join([cwd, "stdlib"])
    testing.is_true(filesystem.is_directory(repo_stdlib),
        "real stdlib: expected " + repo_stdlib + " to exist (run from repository root)")
    sl_set_stdlib(repo_stdlib)
    let program = sl_load_ok("real/errors",
        `import errors
function main() {
}
`)
    testing.is_true(sl_has_decl_tag(program, "choice:ErrorKind"),
        "real/errors: ErrorKind choice loaded")
    testing.is_true(sl_has_decl_tag(program, "record:Error"),
        "real/errors: Error record loaded")
    testing.is_true(sl_has_decl_tag(program, "function:errors_new"),
        "real/errors: errors_new loaded")
    testing.is_true(sl_has_decl_tag(program, "function:main"),
        "real/errors: root main preserved")
    sl_expect_func_module("real/errors", program, "errors_new", "errors")
    sl_expect_func_module("real/errors", program, "errors_is_ok", "errors")
    sl_expect_symbols_contains("real/errors", program, "errors", "ErrorKind")
    sl_expect_symbols_contains("real/errors", program, "errors", "Error")
    sl_expect_symbols_contains("real/errors", program, "errors", "errors_new")
    testing.is_none(sl_module_exports_for(program, "errors"),
        "real/errors: errors has no export declarations")
    testing.is_none(sl_module_imports_for(program, "errors"),
        "real/errors: errors has no imports")
    testing.equal(sl_constant_modules_text(program), "",
        "real/errors: no constant modules")
    testing.equal(sl_root_imports_text(program), "errors as errors",
        "real/errors: root import rewrite")

    let limits_program = sl_load_ok("real/limits",
        `import limits
function main() {
}
`)
    testing.is_true(limits_program.constant_modules.length() > 50,
        "real/limits: constant_modules populated")
    let (first_const, first_mod) = limits_program.constant_modules[0]
    testing.equal(first_const, "LIMITS_INTEGER_MAX", "real/limits: first constant")
    testing.equal(first_mod, "limits", "real/limits: constant module name")
    sl_expect_symbols_contains("real/limits", limits_program, "limits", "LIMITS_INTEGER_MAX")
    testing.is_none(sl_module_exports_for(limits_program, "limits"),
        "real/limits: limits has no export declarations")

    // Blank X_STDLIB is ignored and the derived ancestor `stdlib` roots are
    // searched (the repository root is an ancestor of both the executable
    // and the current directory).
    when os.set_environment("X_STDLIB", "   ") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("set blank X_STDLIB failed: " + e.message) }
    }
    let derived_program = sl_load_ok("real/derived",
        `import errors
function main() {
}
`)
    testing.is_true(sl_has_decl_tag(derived_program, "function:errors_new"),
        "real/derived: errors loaded through ancestor stdlib search")
    sl_expect_func_module("real/derived", derived_program, "errors_new", "errors")
    os.remove_environment("X_STDLIB")
}

function main() {
    let previous = os.environment("X_STDLIB")
    let mutable base = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => { base = dir }
        Result.error(problem: e) => { testing.fail("temporary_directory failed: " + e.message) }
    }
    let root = path.join([base, "stdlib"])
    sl_setup_fixture(root)
    sl_set_stdlib(root)
    test_no_imports()
    test_simple_and_nested_imports()
    test_legacy_flat_and_layer()
    test_hierarchical_imports()
    test_duplicate_basename()
    test_unknown_module()
    test_circular_imports()
    test_module_name_collision()
    test_declared_name_mismatch()
    test_alias_duplicate()
    test_parse_error_wrapping()
    test_metadata_and_tagging()
    test_no_exports_and_alias()
    test_diamond_dependency()
    test_module_without_header()
    test_real_stdlib_module()
    sl_restore_env(previous)
    when filesystem.remove_all(base) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("cleanup failed for " + base + ": " + e.message)
        }
    }
    print("stage1 stdlib loader selftest: all checks passed")
}
