// X stage1 self-hosting compiler: XIR selftest (self-contained bundle)
//
// GENERATED FILE: do not edit directly.  Regenerate from
//   compiler/stage1/src/stage1_token.x
//   compiler/stage1/src/stage1_lexer.x
//   compiler/stage1/src/stage1_layout.x
//   compiler/stage1/src/stage1_ast.x
//   compiler/stage1/src/stage1_parser.x
//   compiler/stage1/src/stage1_xir.x
//   compiler/stage1/tests/xir_selftest_body.x
// with:
//   python -I compiler/stage1/tools/xir_generate_selftest.py
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/xir_selftest.x
//
// The bundle merges the stage1 token, lexer, layout, AST, parser and XIR
// declarations into one module because the stage0 import loader only searches
// stdlib directories.  `bytes` is imported for raw-byte string escaping.

import bytes
import errors
import floattext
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

// ---- begin selftest body (tests/xir_selftest_body.x) ----
// X stage1 self-hosting compiler: XIR selftest body (template)
//
// Assertions for the flat bundle compiled into tests/xir_selftest.x by
// tools/xir_generate_selftest.py.  The body has no module declaration and no
// imports; it relies on the bundle banner importing errors, floattext, strings,
// testing and bytes and on the flat stage1_xir_* function names.
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/xir_selftest.x

function xir_expect_instr(label: string, instr: Stage1XirInstr, expected: string) {
    testing.equal(stage1_xir_instr_text(instr), expected, label + ": instruction text mismatch")
}

function xir_expect_string(label: string, actual: string, expected: string) {
    testing.equal(actual, expected, label + ": string mismatch")
}

// ---------------------------------------------------------------- typetest text

function test_typetest_text() {
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_integer), "integer", "tt_integer")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_float), "float", "tt_float")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_boolean), "boolean", "tt_boolean")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_character), "character", "tt_character")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_string), "string", "tt_string")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_unit), "unit", "tt_unit")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_none), "none", "tt_none")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_list), "list", "tt_list")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_map), "map", "tt_map")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_record(id: 7)), "record#7", "tt_record")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_choice(id: 12)), "choice#12", "tt_choice")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_tuple), "tuple", "tt_tuple")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_any), "any", "tt_any")
}

// ---------------------------------------------------------------- string escaping

function test_string_escaping() {
    xir_expect_string("empty", stage1_xir_string_literal_text(""), `""`)
    xir_expect_string("plain", stage1_xir_string_literal_text("plain"), `"plain"`)

    // Quotes, backslashes, newline, tab, carriage return, backspace, NUL,
    // 0x01, 0x1f, 0x7f and raw byte 0xff (from \xff) all follow OCaml %S.
    let tricky = "q\"q\\b\nn\tt\rr\bb\0z\x01c\x1fd\x7fe\xfff"
    xir_expect_string("tricky", stage1_xir_string_literal_text(tricky),
        `"q\"q\\b\nn\tt\rr\bb\000z\001c\031d\127e\255f"`)

    // Non-ASCII scalars are escaped as their UTF-8 bytes in decimal.
    let unicode_text = "caf\u00e9 \U0001F600 end"
    xir_expect_string("unicode", stage1_xir_string_literal_text(unicode_text),
        `"caf\195\169 \240\159\152\128 end"`)

    // Single quotes are not escaped; backticks are literal; {{ }} decode to
    // single braces in the input string.
    let quote_text = "'single' `backtick` {{x}}"
    xir_expect_string("quote/backtick/braces", stage1_xir_string_literal_text(quote_text),
        "\"'single' `backtick` {{x}}\"")

    // Form feed, vertical tab, bell, ESC, tilde, DEL and space.
    let controls = "\f\v\a\x1b\x7e\x7f ~ "
    xir_expect_string("controls", stage1_xir_string_literal_text(controls),
        `"\012\011\007\027~\127 ~ "`)

    // string_literal_text never truncates; const_string_text truncates at 40
    // raw bytes and appends "..." inside the quotes.
    let s40 = "0123456789012345678901234567890123456789"
    let s41 = s40 + "X"
    xir_expect_string("literal full 41", stage1_xir_string_literal_text(s41),
        `"0123456789012345678901234567890123456789X"`)
    xir_expect_string("const 40", stage1_xir_const_string_text(s40),
        `"0123456789012345678901234567890123456789"`)
    xir_expect_string("const 41", stage1_xir_const_string_text(s41),
        `"0123456789012345678901234567890123456789..."`)

    // Truncation counts bytes, not scalars: 39 'a' + U+00E9 is 41 bytes and
    // cuts after the first byte (0xC3) of the two-byte UTF-8 sequence.
    let a39 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    let a38 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    let e_acute = "\u00e9"
    xir_expect_string("const 39a+e", stage1_xir_const_string_text(a39 + e_acute),
        `"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\195..."`)
    xir_expect_string("const 38a+e", stage1_xir_const_string_text(a38 + e_acute),
        `"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\195\169"`)
    xir_expect_string("const 39a+ff", stage1_xir_const_string_text(a39 + "\xff"),
        `"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\255"`)

    // Unsigned 64-bit hex formatting for %Lx.
    xir_expect_string("hex 0", stage1_xir_int64_hex_text(0), "0")
    xir_expect_string("hex 1", stage1_xir_int64_hex_text(1), "1")
    xir_expect_string("hex 1.0 bits", stage1_xir_int64_hex_text(0x3ff0000000000000), "3ff0000000000000")
    xir_expect_string("hex -1.0 bits", stage1_xir_int64_hex_text(0xbff0000000000000), "bff0000000000000")
    xir_expect_string("hex -1", stage1_xir_int64_hex_text(-1), "ffffffffffffffff")
    xir_expect_string("hex min", stage1_xir_int64_hex_text(-9223372036854775807 - 1), "8000000000000000")
    xir_expect_string("hex max", stage1_xir_int64_hex_text(9223372036854775807), "7fffffffffffffff")
}

// ---------------------------------------------------------------- slice text

function test_slice_text() {
    xir_expect_instr("slice none/none",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 2, obj: 1,
            start: Stage1XirSliceStart.start_none,
            stop: Stage1XirSliceStop.stop_none)),
        `  t2 = t1[]`)
    xir_expect_instr("slice from/until",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 9, obj: 1,
            start: Stage1XirSliceStart.start_slot(slot: 7),
            stop: Stage1XirSliceStop.stop_until(slot: 8))),
        `  t9 = t1[from t7 until t8]`)
    xir_expect_instr("slice from/through",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 13, obj: 1,
            start: Stage1XirSliceStart.start_slot(slot: 11),
            stop: Stage1XirSliceStop.stop_through(slot: 12))),
        `  t13 = t1[from t11 through t12]`)
    xir_expect_instr("slice none/until",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 16, obj: 1,
            start: Stage1XirSliceStart.start_none,
            stop: Stage1XirSliceStop.stop_until(slot: 15))),
        `  t16 = t1[until t15]`)
    xir_expect_instr("slice none/through",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 19, obj: 1,
            start: Stage1XirSliceStart.start_none,
            stop: Stage1XirSliceStop.stop_through(slot: 18))),
        `  t19 = t1[through t18]`)
    // Start without stop keeps the trailing space before `]`, matching xir.ml.
    xir_expect_instr("slice from/none",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 4, obj: 1,
            start: Stage1XirSliceStart.start_slot(slot: 3),
            stop: Stage1XirSliceStop.stop_none)),
        `  t4 = t1[from t3 ]`)
}

// ---------------------------------------------------------------- every instruction

function test_every_instruction() {
    let min_value = -9223372036854775807 - 1
    let s40 = "0123456789012345678901234567890123456789"
    let s41 = s40 + "X"

    xir_expect_instr("label", Stage1XirInstr.i_label(label: 0), `L0:`)

    xir_expect_instr("const_int",
        Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 42)),
        `  t0 = int 42`)
    xir_expect_instr("const_int min",
        Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 1, value: min_value)),
        `  t1 = int -9223372036854775808`)

    xir_expect_instr("const_float_bits",
        Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: 2, bits: 0x3ff0000000000000)),
        `  t2 = float 0x3ff0000000000000`)
    xir_expect_instr("const_float_bits negative",
        Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: 3, bits: -1)),
        `  t3 = float 0xffffffffffffffff`)
    xir_expect_instr("const_float_bits zero",
        Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: 4, bits: 0)),
        `  t4 = float 0x0`)

    xir_expect_instr("const_bool true",
        Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: 5, value: true)),
        `  t5 = true`)
    xir_expect_instr("const_bool false",
        Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: 6, value: false)),
        `  t6 = false`)

    xir_expect_instr("const_char",
        Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(dst: 7, value: 65)),
        `  t7 = char 65`)

    xir_expect_instr("const_string escape",
        Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: 8, text: "hi\n")),
        `  t8 = string "hi\n"`)
    xir_expect_instr("const_string quote/backslash",
        Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: 9, text: "a\"b\\c")),
        `  t9 = string "a\"b\\c"`)
    xir_expect_instr("const_string truncate",
        Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: 10, text: s41)),
        `  t10 = string "0123456789012345678901234567890123456789..."`)

    xir_expect_instr("const_unit", Stage1XirInstr.i_const_unit(dst: 11), `  t11 = ()`)
    xir_expect_instr("const_none", Stage1XirInstr.i_const_none(dst: 12), `  t12 = none`)

    xir_expect_instr("move",
        Stage1XirInstr.i_move(payload: Stage1XirMove(dst: 13, src: 1)),
        `  t13 = t1`)

    xir_expect_instr("unary",
        Stage1XirInstr.i_unary(payload: Stage1XirUnary(dst: 14, op: "-", src: 13)),
        `  t14 = - t13`)
    xir_expect_instr("binary",
        Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: 15, op: "+", left: 4, right: 5)),
        `  t15 = t4 + t5`)

    xir_expect_instr("make_range until",
        Stage1XirInstr.i_make_range(payload: Stage1XirMakeRange(dst: 16, start: 1, stop: 2, inclusive: false)),
        `  t16 = range t1 until t2`)
    xir_expect_instr("make_range through",
        Stage1XirInstr.i_make_range(payload: Stage1XirMakeRange(dst: 17, start: 1, stop: 2, inclusive: true)),
        `  t17 = range t1 through t2`)

    xir_expect_instr("is_type record",
        Stage1XirInstr.i_is_type(payload: Stage1XirIsType(dst: 18, src: 1, ty: Stage1XirTypetest.tt_record(id: 3))),
        `  t18 = t1 is record#3`)
    xir_expect_instr("as_type choice",
        Stage1XirInstr.i_as_type(payload: Stage1XirAsType(dst: 19, src: 1, ty: Stage1XirTypetest.tt_choice(id: 4))),
        `  t19 = t1 as choice#4`)

    xir_expect_instr("to_string_value",
        Stage1XirInstr.i_to_string_value(payload: Stage1XirToStringValue(dst: 20, src: 1)),
        `  t20 = string(t1)`)
    xir_expect_instr("concat_string",
        Stage1XirInstr.i_concat_string(payload: Stage1XirConcatString(dst: 21, left: 1, right: 2)),
        `  t21 = concat t1 t2`)

    xir_expect_instr("make_list",
        Stage1XirInstr.i_make_list(payload: Stage1XirMakeList(dst: 22, items: [1, 2, 3])),
        `  t22 = [t1, t2, t3]`)
    xir_expect_instr("make_map",
        Stage1XirInstr.i_make_map(payload: Stage1XirMakeMap(dst: 23, entries: [
            Stage1XirMapEntry(key: 1, value: 2),
            Stage1XirMapEntry(key: 3, value: 4),
        ])),
        `  t23 = {t1: t2, t3: t4}`)
    xir_expect_instr("make_tuple",
        Stage1XirInstr.i_make_tuple(payload: Stage1XirMakeTuple(dst: 24, items: [1, 2])),
        `  t24 = (t1, t2)`)

    xir_expect_instr("index_get",
        Stage1XirInstr.i_index_get(payload: Stage1XirIndexGet(dst: 25, obj: 1, index: 2)),
        `  t25 = t1[t2]`)
    xir_expect_instr("index_set",
        Stage1XirInstr.i_index_set(payload: Stage1XirIndexSet(obj: 1, index: 2, value: 3)),
        `  t1[t2] = t3`)

    xir_expect_instr("typed_index_get",
        Stage1XirInstr.i_typed_index_get(payload: Stage1XirTypedIndexGet(dst: 26, obj: 1, index: 2)),
        `  t26 = list[t1] t2`)
    xir_expect_instr("typed_index_set",
        Stage1XirInstr.i_typed_index_set(payload: Stage1XirTypedIndexSet(obj: 1, index: 2, value: 3)),
        `  list[t1][t2] = t3`)
    xir_expect_instr("typed_string_get",
        Stage1XirInstr.i_typed_string_get(payload: Stage1XirTypedStringGet(dst: 27, obj: 1, index: 2)),
        `  t27 = string[t1] t2`)
    xir_expect_instr("typed_list_length",
        Stage1XirInstr.i_typed_list_length(payload: Stage1XirTypedListLength(dst: 28, obj: 1)),
        `  t28 = list_length t1`)
    xir_expect_instr("typed_builder_clear",
        Stage1XirInstr.i_typed_builder_clear(payload: Stage1XirTypedBuilderClear(dst: 29, obj: 1)),
        `  t29 = builder_clear t1`)
    xir_expect_instr("typed_builder_append_char",
        Stage1XirInstr.i_typed_builder_append_char(payload: Stage1XirTypedBuilderAppendChar(dst: 30, obj: 1, value: 2)),
        `  t30 = builder_append_char t1 t2`)
    xir_expect_instr("typed_builder_to_string",
        Stage1XirInstr.i_typed_builder_to_string(payload: Stage1XirTypedBuilderToString(dst: 31, obj: 1)),
        `  t31 = builder_to_string t1`)

    xir_expect_instr("slice_get",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 32, obj: 1,
            start: Stage1XirSliceStart.start_slot(slot: 2),
            stop: Stage1XirSliceStop.stop_until(slot: 3))),
        `  t32 = t1[from t2 until t3]`)

    xir_expect_instr("field_get",
        Stage1XirInstr.i_field_get(payload: Stage1XirFieldGet(dst: 33, obj: 1, index: 2)),
        `  t33 = field(t1, 2)`)
    xir_expect_instr("field_set",
        Stage1XirInstr.i_field_set(payload: Stage1XirFieldSet(obj: 1, index: 2, value: 3)),
        `  field(t1, 2) = t3`)
    xir_expect_instr("typed_field_get",
        Stage1XirInstr.i_typed_field_get(payload: Stage1XirTypedFieldGet(
            dst: 34, obj: 1, name: "x", record_id: 0, index: 2)),
        `  t34 = typed_field(t1, x, record#0, 2)`)
    xir_expect_instr("typed_field_set",
        Stage1XirInstr.i_typed_field_set(payload: Stage1XirTypedFieldSet(
            obj: 1, name: "x", record_id: 0, index: 2, value: 3)),
        `  typed_field(t1, x, record#0, 2) = t3`)

    xir_expect_instr("member_get",
        Stage1XirInstr.i_member_get(payload: Stage1XirMemberGet(dst: 35, obj: 1, name: "sum")),
        `  t35 = t1.sum`)
    xir_expect_instr("member_set",
        Stage1XirInstr.i_member_set(payload: Stage1XirMemberSet(obj: 1, name: "x", value: 2)),
        `  t1.x = t2`)

    xir_expect_instr("record_new",
        Stage1XirInstr.i_record_new(payload: Stage1XirRecordNew(dst: 36, record_id: 0, fields: [1, 2])),
        `  t36 = record#0(t1, t2)`)
    xir_expect_instr("choice_new",
        Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
            dst: 37, choice_id: 1, variant_id: 2, fields: [3, 4])),
        `  t37 = choice#1.2(t3, t4)`)
    xir_expect_instr("choice_test",
        Stage1XirInstr.i_choice_test(payload: Stage1XirChoiceTest(
            dst: 38, src: 1, choice_id: 1, variant_id: 2)),
        `  t38 = choice?#1.2(t1)`)

    xir_expect_instr("tuple_get",
        Stage1XirInstr.i_tuple_get(payload: Stage1XirTupleGet(dst: 39, obj: 1, index: 2)),
        `  t39 = t1.2`)

    xir_expect_instr("call",
        Stage1XirInstr.i_call(payload: Stage1XirCall(dst: 40, name: "Point#shift", args: [1, 2])),
        `  t40 = call Point#shift(t1, t2)`)
    xir_expect_instr("call_closure",
        Stage1XirInstr.i_call_closure(payload: Stage1XirCallClosure(dst: 41, fn: 1, args: [
            Stage1XirClosureArg(arg_name: Option.none, slot: 2),
            Stage1XirClosureArg(arg_name: Option.some(value: "x"), slot: 3),
        ])),
        `  t41 = call_closure t1(t2, x: t3)`)
    xir_expect_instr("make_closure",
        Stage1XirInstr.i_make_closure(payload: Stage1XirMakeClosure(dst: 42, name: "$anon_0", captures: [1, 2])),
        `  t42 = closure $anon_0[t1, t2]`)

    xir_expect_instr("box_new",
        Stage1XirInstr.i_box_new(payload: Stage1XirBoxNew(dst: 43, init: 1)),
        `  t43 = box(t1)`)
    xir_expect_instr("box_get",
        Stage1XirInstr.i_box_get(payload: Stage1XirBoxGet(dst: 44, box: 1)),
        `  t44 = box_get(t1)`)
    xir_expect_instr("box_set",
        Stage1XirInstr.i_box_set(payload: Stage1XirBoxSet(box: 1, value: 2)),
        `  box_set(t1, t2)`)

    xir_expect_instr("channel_new", Stage1XirInstr.i_channel_new(dst: 45), `  t45 = channel_new()`)
    xir_expect_instr("channel_send",
        Stage1XirInstr.i_channel_send(payload: Stage1XirChannelSend(channel: 1, value: 2)),
        `  channel_send(t1, t2)`)
    xir_expect_instr("channel_receive",
        Stage1XirInstr.i_channel_receive(payload: Stage1XirChannelReceive(dst: 46, channel: 1)),
        `  t46 = channel_receive(t1)`)

    xir_expect_instr("builtin",
        Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(dst: 47, name: "print", args: [1])),
        `  t47 = builtin print(t1)`)

    xir_expect_instr("inline_asm",
        Stage1XirInstr.i_inline_asm(payload: Stage1XirInlineAsm(
            dst: 48,
            template: "mov $0, $1\n",
            outputs: [Stage1XirAsmOperand(operand: "=r", slot: 1)],
            inputs: [Stage1XirAsmOperand(operand: "r", slot: 2)],
            clobbers: ["cc", "memory"])),
        `  t48 = asm "mov $0, $1\n" outs[=r t1] ins[r t2] clobbers[cc, memory]`)

    xir_expect_instr("method_call",
        Stage1XirInstr.i_method_call(payload: Stage1XirMethodCall(
            dst: 49, receiver: 1, name: "sum", args: [2, 3])),
        `  t49 = t1.sum(t2, t3)`)

    xir_expect_instr("iter_new",
        Stage1XirInstr.i_iter_new(payload: Stage1XirIterNew(dst: 50, src: 1)),
        `  t50 = iterator(t1)`)
    xir_expect_instr("iter_step",
        Stage1XirInstr.i_iter_step(payload: Stage1XirIterStep(dst: 51, iter: 1, key: 2, value: 3)),
        `  t51 = iterate t1 -> t2, t3`)

    xir_expect_instr("get_global",
        Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(dst: 52, name: "LIMIT")),
        `  t52 = global LIMIT`)
    xir_expect_instr("set_global",
        Stage1XirInstr.i_set_global(payload: Stage1XirSetGlobal(name: "LIMIT", src: 1)),
        `  global LIMIT = t1`)

    xir_expect_instr("jump", Stage1XirInstr.i_jump(label: 7), `  jump L7`)
    xir_expect_instr("jump_if_false",
        Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(src: 1, label: 7)),
        `  if not t1 jump L7`)
    xir_expect_instr("jump_if_true",
        Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(src: 1, label: 7)),
        `  if t1 jump L7`)

    xir_expect_instr("return none", Stage1XirInstr.i_return(value: Option.none), `  return`)
    xir_expect_instr("return some",
        Stage1XirInstr.i_return(value: Option.some(value: 1)),
        `  return t1`)

    xir_expect_instr("throw", Stage1XirInstr.i_throw(src: 1), `  throw t1`)
    xir_expect_instr("set_throw", Stage1XirInstr.i_set_throw(src: 1), `  set_throw t1`)
    xir_expect_instr("clear_throw", Stage1XirInstr.i_clear_throw, `  clear_throw`)
    xir_expect_instr("get_thrown", Stage1XirInstr.i_get_thrown(dst: 1), `  t1 = get_thrown`)
    xir_expect_instr("jump_if_throw", Stage1XirInstr.i_jump_if_throw(label: 7), `  if throw jump L7`)
    xir_expect_instr("rethrow", Stage1XirInstr.i_rethrow, `  rethrow`)

    xir_expect_instr("fail escape",
        Stage1XirInstr.i_fail(message: "bad \"x\"\n"),
        `  fail "bad \"x\"\n"`)
    xir_expect_instr("fail when message",
        Stage1XirInstr.i_fail(message: "no matching branch in `when`"),
        "  fail \"no matching branch in `when`\"")

    xir_expect_instr("nop", Stage1XirInstr.i_nop, `  nop`)
}

// ---------------------------------------------------------------- fixture-shaped lines

function test_fixture_shapes() {
    // Lines observed in compiler/tests/lower_codegen/fixtures/positive/*.x
    // via `x.exe xir` (records, slices_builder, when_choice, closure_shared,
    // finally_paths, module_constants).
    xir_expect_instr("records record_new",
        Stage1XirInstr.i_record_new(payload: Stage1XirRecordNew(dst: 2, record_id: 0, fields: [0, 1])),
        `  t2 = record#0(t0, t1)`)
    xir_expect_instr("records typed_field_set",
        Stage1XirInstr.i_typed_field_set(payload: Stage1XirTypedFieldSet(
            obj: 3, name: "x", record_id: 0, index: 0, value: 6)),
        `  typed_field(t3, x, record#0, 0) = t6`)
    xir_expect_instr("records call",
        Stage1XirInstr.i_call(payload: Stage1XirCall(dst: 20, name: "Point#shift", args: [3, 18, 19])),
        `  t20 = call Point#shift(t3, t18, t19)`)

    xir_expect_instr("slices_builder slice none",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 2, obj: 1,
            start: Stage1XirSliceStart.start_none,
            stop: Stage1XirSliceStop.stop_none)),
        `  t2 = t1[]`)
    xir_expect_instr("slices_builder slice from/until",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 9, obj: 1,
            start: Stage1XirSliceStart.start_slot(slot: 7),
            stop: Stage1XirSliceStop.stop_until(slot: 8))),
        `  t9 = t1[from t7 until t8]`)
    xir_expect_instr("slices_builder typed_index_set",
        Stage1XirInstr.i_typed_index_set(payload: Stage1XirTypedIndexSet(obj: 35, index: 40, value: 41)),
        `  list[t35][t40] = t41`)
    xir_expect_instr("slices_builder builder_append_char",
        Stage1XirInstr.i_typed_builder_append_char(payload: Stage1XirTypedBuilderAppendChar(
            dst: 70, obj: 64, value: 69)),
        `  t70 = builder_append_char t64 t69`)
    xir_expect_instr("slices_builder typed_string_get",
        Stage1XirInstr.i_typed_string_get(payload: Stage1XirTypedStringGet(dst: 5, obj: 1, index: 4)),
        `  t5 = string[t1] t4`)
    xir_expect_instr("slices_builder list_length",
        Stage1XirInstr.i_typed_list_length(payload: Stage1XirTypedListLength(dst: 60, obj: 59)),
        `  t60 = list_length t59`)

    xir_expect_instr("when_choice choice_test",
        Stage1XirInstr.i_choice_test(payload: Stage1XirChoiceTest(dst: 2, src: 0, choice_id: 0, variant_id: 0)),
        `  t2 = choice?#0.0(t0)`)
    xir_expect_instr("when_choice choice_new",
        Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
            dst: 10, choice_id: 0, variant_id: 1, fields: [8, 9])),
        `  t10 = choice#0.1(t8, t9)`)
    xir_expect_instr("when_choice field_get",
        Stage1XirInstr.i_field_get(payload: Stage1XirFieldGet(dst: 3, obj: 0, index: 0)),
        `  t3 = field(t0, 0)`)

    xir_expect_instr("closure_shared make_closure",
        Stage1XirInstr.i_make_closure(payload: Stage1XirMakeClosure(dst: 2, name: "$anon_0", captures: [1])),
        `  t2 = closure $anon_0[t1]`)
    xir_expect_instr("closure_shared call_closure",
        Stage1XirInstr.i_call_closure(payload: Stage1XirCallClosure(dst: 6, fn: 4, args: [
            Stage1XirClosureArg(arg_name: Option.none, slot: 5),
        ])),
        `  t6 = call_closure t4(t5)`)
    xir_expect_instr("closure_shared box_set",
        Stage1XirInstr.i_box_set(payload: Stage1XirBoxSet(box: 0, value: 3)),
        `  box_set(t0, t3)`)

    xir_expect_instr("finally_paths get_thrown", Stage1XirInstr.i_get_thrown(dst: 9), `  t9 = get_thrown`)
    xir_expect_instr("finally_paths clear_throw", Stage1XirInstr.i_clear_throw, `  clear_throw`)
    xir_expect_instr("finally_paths set_throw", Stage1XirInstr.i_set_throw(src: 23), `  set_throw t23`)
    xir_expect_instr("finally_paths rethrow", Stage1XirInstr.i_rethrow, `  rethrow`)
    xir_expect_instr("finally_paths jump_if_throw", Stage1XirInstr.i_jump_if_throw(label: 0), `  if throw jump L0`)

    xir_expect_instr("module_constants set_global",
        Stage1XirInstr.i_set_global(payload: Stage1XirSetGlobal(name: "LIMITS_BITINT_MAXWIDTH", src: 137)),
        `  global LIMITS_BITINT_MAXWIDTH = t137`)
    xir_expect_instr("module_constants float",
        Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: 9, bits: 0x7fefffffffffffff)),
        `  t9 = float 0x7fefffffffffffff`)
    xir_expect_instr("module_constants string",
        Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: 5, text: "fin-return=")),
        `  t5 = string "fin-return="`)
    xir_expect_instr("module_constants builtin",
        Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(dst: 3, name: "print", args: [2])),
        `  t3 = builtin print(t2)`)
}

// ---------------------------------------------------------------- function dump

function test_dump_function() {
    let func = Stage1XirFunc(
        xname: "main",
        xparams: [0, 2],
        xnslots: 5,
        xbody: [
            Stage1XirInstr.i_label(label: 0),
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 1, value: 5)),
            Stage1XirInstr.i_return(value: Option.some(value: 1)),
        ],
        xpos: Stage1AstPos(line: 10, column: 3),
        xslot_kinds: [
            Stage1XirScalarKind.sk_unknown,
            Stage1XirScalarKind.sk_int,
            Stage1XirScalarKind.sk_float,
            Stage1XirScalarKind.sk_bool,
            Stage1XirScalarKind.sk_char,
        ],
        xret_kind: Stage1XirScalarKind.sk_int,
        xcapture_count: 2,
        xparam_names: ["a", "b"],
        xnaked: true)
    let expected = `function main(slots=5, params=[t0, t2]):
L0:
  t1 = int 5
  return t1
`
    testing.equal(stage1_xir_dump_function(func), expected, "dump function")

    let empty_func = Stage1XirFunc(
        xname: "f",
        xparams: [],
        xnslots: 0,
        xbody: [],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [],
        xret_kind: Stage1XirScalarKind.sk_unknown,
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false)
    let empty_expected = `function f(slots=0, params=[]):
`
    testing.equal(stage1_xir_dump_function(empty_func), empty_expected, "dump empty function")
}

// ---------------------------------------------------------------- program dump

function test_dump_program() {
    let main_func = Stage1XirFunc(
        xname: "main",
        xparams: [],
        xnslots: 1,
        xbody: [
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 1)),
            Stage1XirInstr.i_return(value: Option.some(value: 0)),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [Stage1XirScalarKind.sk_int],
        xret_kind: Stage1XirScalarKind.sk_unknown,
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false)
    let program = Stage1XirProgram(
        functions: [main_func],
        globals: ["LIMIT"],
        global_kinds: [Stage1XirScalarKind.sk_int],
        init_slots: 1,
        init_body: [
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 7)),
            Stage1XirInstr.i_set_global(payload: Stage1XirSetGlobal(name: "LIMIT", src: 0)),
        ],
        records: [
            Stage1XirRecordMeta(rm_name: "Point", rm_id: 0, rm_fields: ["x", "y"]),
            Stage1XirRecordMeta(rm_name: "Segment", rm_id: 1, rm_fields: ["start", "end"]),
        ],
        choices: [
            Stage1XirChoiceMeta(cm_name: "Shape", cm_id: 2, cm_variants: [
                Stage1XirVariantMeta(vm_name: "circle", vm_id: 0, vm_fields: ["r"]),
                Stage1XirVariantMeta(vm_name: "point", vm_id: 1, vm_fields: []),
            ]),
        ],
        global_asm: ["nop"],
        main_name: "main")
    let expected = `record Point #0
record Segment #1
choice Shape #2
  variant circle #0
  variant point #1
constant initialization:
  t0 = int 7
  global LIMIT = t0
function main(slots=1, params=[]):
  t0 = int 1
  return t0
`
    testing.equal(stage1_xir_dump_program(program), expected, "dump program")

    let empty_program = Stage1XirProgram(
        functions: [],
        globals: [],
        global_kinds: [],
        init_slots: 0,
        init_body: [],
        records: [],
        choices: [],
        global_asm: [],
        main_name: "main")
    let empty_expected = `constant initialization:
`
    testing.equal(stage1_xir_dump_program(empty_program), empty_expected, "dump empty program")
}

// ---------------------------------------------------------------- error helper

function test_raise_type() {
    let mutable caught = false
    try {
        stage1_xir_raise_type("boom")
    } catch e: Stage1XirError {
        caught = true
        testing.equal(e.message, "boom", "raise_type message")
    }
    testing.is_true(caught, "raise_type should throw Stage1XirError")
}

function main() {
    test_typetest_text()
    print("ok typetest text")
    test_string_escaping()
    print("ok string escaping")
    test_slice_text()
    print("ok slice text")
    test_every_instruction()
    print("ok every instruction")
    test_fixture_shapes()
    print("ok fixture shapes")
    test_dump_function()
    print("ok dump function")
    test_dump_program()
    print("ok dump program")
    test_raise_type()
    print("ok raise_type")
    print("stage1 xir selftest: all checks passed")
}
