// X stage1 self-hosting compiler: lexer selftest (self-contained bundle)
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

// ---- end bundled copy of src/stage1_lexer.x ----

// ---- begin selftest body (tests/lexer_selftest_body.x) ----
// X stage1 self-hosting compiler: lexer selftest body (template)
//
// This file holds the lexical assertions shared by:
//   - tests/lexer_selftest.x  (self-contained bundle generated by
//       python -I compiler/stage1/tools/generate_selftest.py from this body
//       plus src/stage1_token.x and src/stage1_lexer.x; runs without X_STDLIB)
//   - tests/lexer_module_smoke.x (module-import smoke with X_STDLIB)
//
// In the bundle the prefixed function names are available directly; the
// module-mode smoke imports the modules and calls them through qualified
// names.  The final smoke section reads the stage1 lexer/token source files
// through the stdlib `filesystem` module (relative to the repository root)
// and tokenizes them; if the files cannot be read the section falls back to
// an embedded source snippet and still checks the tokenizer.

function expect_ok(source: string) -> [Stage1Token] {
    when stage1_lexer_tokenize(source) is {
        Result.ok(value: tokens) => { return tokens }
        Result.error(problem: e) => {
            testing.fail("expected tokenize to succeed for `" + source + "`: " + e.message)
            let empty: [Stage1Token] = []
            return empty
        }
    }
    let empty: [Stage1Token] = []
    return empty
}

function expect_error(source: string) -> Stage1LexError {
    when stage1_lexer_tokenize(source) is {
        Result.ok(value: _) => {
            testing.fail("expected tokenize to fail for `" + source + "`")
            return Stage1LexError(message: "", line: 0, column: 0, offset: 0)
        }
        Result.error(problem: e) => { return e }
    }
    return Stage1LexError(message: "", line: 0, column: 0, offset: 0)
}

function expect_error_contains(source: string, needle: string) -> Stage1LexError {
    let e = expect_error(source)
    testing.is_true(strings.contains(e.message, needle),
        "error message `" + e.message + "` should contain `" + needle + "`")
    return e
}

function count_tag(tokens: [Stage1Token], tag: string) -> integer {
    let mutable n = 0
    let mutable i = 0
    while i < tokens.length() {
        if stage1_token_kind_tag(tokens[i].kind) == tag then {
            n += 1
        }
        i += 1
    }
    return n
}

function last_token(tokens: [Stage1Token]) -> Stage1Token {
    return tokens[tokens.length() - 1]
}

function operator_text(token: Stage1Token) -> string {
    when token.kind is {
        Stage1TokenKind.operator(text: text) => { return text }
        _ => { return "" }
    }
    return ""
}

function first_fragment_text(token: Stage1Token) -> string {
    when token.kind is {
        Stage1TokenKind.string_literal(fragments: fragments) => {
            if fragments.length() > 0 then {
                when fragments[0] is {
                    Stage1StringFragment.literal(text: text) => { return text }
                    Stage1StringFragment.interpolation(source: _, line: _, column: _, offset: _) => { return "" }
                }
            }
            return ""
        }
        _ => { return "" }
    }
    return ""
}

function string_fragment_count(token: Stage1Token) -> integer {
    when token.kind is {
        Stage1TokenKind.string_literal(fragments: fragments) => { return fragments.length() }
        _ => { return 0 }
    }
    return 0
}

function test_empty_and_eof() {
    let tokens = expect_ok("")
    testing.equal(tokens.length(), 1, "empty source has only EOF")
    let eof = tokens[0]
    testing.equal(stage1_token_kind_tag(eof.kind), "eof", "empty source ends with EOF")
    testing.equal(eof.line, 1)
    testing.equal(eof.column, 1)
    testing.equal(eof.offset, 0)
    // The Eof token sits at the end position after trailing newlines.
    let multiline = expect_ok("a\nb\n")
    testing.equal(stage1_token_kind_tag(last_token(multiline).kind), "eof")
    testing.equal(last_token(multiline).line, 3)
    testing.equal(last_token(multiline).column, 1)
    testing.equal(last_token(multiline).offset, 4)
}

function test_keywords() {
    let source = "module import export function record choice interface newtype alias constant let mutable self if then else when while loop for in break continue return type named is as where and or not true false none until through from concurrently wait any try catch finally throw asm naked naked_asm"
    let tokens = expect_ok(source)
    testing.equal(tokens.length(), 49, "48 keywords plus EOF")
    testing.equal(count_tag(tokens, "keyword"), 48, "all words are keyword tokens")
    testing.equal(count_tag(tokens, "identifier"), 0, "no keyword is an identifier")
    testing.equal(stage1_token_kind_tag(tokens[0].kind), "keyword")
    testing.equal(stage1_token_kind_tag(tokens[47].kind), "keyword")
    when tokens[0].kind is {
        Stage1TokenKind.keyword(name: name) => { testing.equal(name, "module") }
        _ => { testing.fail("first keyword must be module") }
    }
    when tokens[47].kind is {
        Stage1TokenKind.keyword(name: name) => { testing.equal(name, "naked_asm") }
        _ => { testing.fail("last keyword must be naked_asm") }
    }
    testing.equal(stage1_token_kind_tag(last_token(tokens).kind), "eof")
    // Non-keywords that contain keywords stay identifiers.
    let near = expect_ok("models else_if function1 constant_value")
    testing.equal(count_tag(near, "keyword"), 0)
    testing.equal(count_tag(near, "identifier"), 4)
}

function test_identifiers() {
    let tokens = expect_ok("abc _x __ _ _9 café 变量 α")
    testing.equal(tokens.length(), 9, "7 identifiers, 1 underscore and EOF")
    testing.equal(count_tag(tokens, "identifier"), 7, "seven identifiers")
    testing.equal(count_tag(tokens, "underscore"), 1, "lone underscore is Underscore")
    testing.equal(stage1_token_kind_tag(tokens[3].kind), "underscore")
    when tokens[4].kind is {
        Stage1TokenKind.identifier(name: name) => { testing.equal(name, "_9") }
        _ => { testing.fail("_9 must be an identifier") }
    }
    when tokens[5].kind is {
        Stage1TokenKind.identifier(name: name) => { testing.equal(name, "café") }
        _ => { testing.fail("café must be an identifier") }
    }
    when tokens[6].kind is {
        Stage1TokenKind.identifier(name: name) => { testing.equal(name, "变量") }
        _ => { testing.fail("变量 must be an identifier") }
    }
    when tokens[7].kind is {
        Stage1TokenKind.identifier(name: name) => { testing.equal(name, "α") }
        _ => { testing.fail("α must be an identifier") }
    }
    // Unicode scalars count as one scalar offset but several UTF-8 column bytes.
    let uni = expect_ok("变量 x")
    testing.equal(uni[0].line, 1)
    testing.equal(uni[0].column, 1)
    testing.equal(uni[0].offset, 0)
    testing.equal(uni[1].line, 1)
    testing.equal(uni[1].column, 8, "two 3-byte scalars plus a space advance byte column to 8")
    testing.equal(uni[1].offset, 3, "two scalars plus a space is three scalar offsets")
}

function test_numbers() {
    let tokens = expect_ok("0 42 1_000_000 0xFF_00 0b1010_0101 0o755 3.5 1.5e3 2e-3")
    testing.equal(tokens.length(), 10, "nine numbers plus EOF")
    testing.equal(count_tag(tokens, "integer_literal"), 6, "six integer literals")
    testing.equal(count_tag(tokens, "float_literal"), 3, "three float literals")
    when tokens[0].kind is {
        Stage1TokenKind.integer_literal(value: v) => { testing.equal(v, 0) }
        _ => { testing.fail("0 must be an integer literal") }
    }
    when tokens[1].kind is {
        Stage1TokenKind.integer_literal(value: v) => { testing.equal(v, 42) }
        _ => { testing.fail("42 must be an integer literal") }
    }
    when tokens[2].kind is {
        Stage1TokenKind.integer_literal(value: v) => { testing.equal(v, 1000000) }
        _ => { testing.fail("1_000_000 must be an integer literal") }
    }
    when tokens[3].kind is {
        Stage1TokenKind.integer_literal(value: v) => { testing.equal(v, 65280) }
        _ => { testing.fail("0xFF_00 must be an integer literal") }
    }
    when tokens[4].kind is {
        Stage1TokenKind.integer_literal(value: v) => { testing.equal(v, 165) }
        _ => { testing.fail("0b1010_0101 must be an integer literal") }
    }
    when tokens[5].kind is {
        Stage1TokenKind.integer_literal(value: v) => { testing.equal(v, 493) }
        _ => { testing.fail("0o755 must be an integer literal") }
    }
    when tokens[6].kind is {
        Stage1TokenKind.float_literal(value: v) => { testing.is_true(v == 3.5) }
        _ => { testing.fail("3.5 must be a float literal") }
    }
    when tokens[7].kind is {
        Stage1TokenKind.float_literal(value: v) => { testing.is_true(v == 1500.0) }
        _ => { testing.fail("1.5e3 must be a float literal") }
    }
    when tokens[8].kind is {
        Stage1TokenKind.float_literal(value: v) => { testing.is_true(v == 0.002) }
        _ => { testing.fail("2e-3 must be a float literal") }
    }
    // Overflow to infinity and underflow to zero behave like OCaml float_of_string.
    let inf_tokens = expect_ok("1e999")
    when inf_tokens[0].kind is {
        Stage1TokenKind.float_literal(value: v) => { testing.is_true(v > 1.0e308) }
        _ => { testing.fail("1e999 must be a float literal") }
    }
    let zero_tokens = expect_ok("1e-999")
    when zero_tokens[0].kind is {
        Stage1TokenKind.float_literal(value: v) => { testing.is_true(v == 0.0) }
        _ => { testing.fail("1e-999 must be a float literal") }
    }
    // Base literals wrap at 64 bits with the runtime shift/bit semantics.
    let wrapped = expect_ok("0xFFFFFFFFFFFFFFFF")
    when wrapped[0].kind is {
        Stage1TokenKind.integer_literal(value: v) => { testing.equal(v, -1) }
        _ => { testing.fail("0xFFFFFFFFFFFFFFFF must be an integer literal") }
    }
    let min_int = expect_ok("0x8000000000000000")
    when min_int[0].kind is {
        Stage1TokenKind.integer_literal(value: v) => { testing.equal(v, -9223372036854775807 - 1) }
        _ => { testing.fail("0x8000000000000000 must be an integer literal") }
    }

    let leading = expect_error_contains("0123", "leading zero")
    testing.equal(leading.line, 1)
    testing.equal(leading.column, 1)
    testing.equal(leading.offset, 0)
    expect_error_contains("1__2", "underscore in a number")
    expect_error_contains("1_", "underscore in a number")
    expect_error_contains("0x", "at least one digit after its base prefix")
    let too_big = expect_error_contains("9223372036854775808", "too large for a 64-bit integer")
    testing.equal(too_big.line, 1)
    testing.equal(too_big.column, 1)
    testing.equal(too_big.offset, 0)
    expect_error_contains("0x10000000000000000", "too large for a 64-bit integer")
    // 1. is integer 1 followed by operator `.` (stage0 treats `.` separately).
    let dot = expect_ok("1.")
    testing.equal(dot.length(), 3)
    testing.equal(stage1_token_kind_tag(dot[0].kind), "integer_literal")
    testing.equal(operator_text(dot[1]), ".")
    // A radix digit run stops at the first invalid digit; the rest is a new token.
    let split = expect_ok("0b102")
    testing.equal(split.length(), 3)
    when split[0].kind is {
        Stage1TokenKind.integer_literal(value: v) => { testing.equal(v, 2) }
        _ => { testing.fail("0b10 must be integer literal 2") }
    }
    when split[1].kind is {
        Stage1TokenKind.integer_literal(value: v) => { testing.equal(v, 2) }
        _ => { testing.fail("trailing 2 must be integer literal 2") }
    }
}

function test_strings() {
    let escaped = expect_ok("\"line\\n\\ttab\\x41\\u03B1\\U0001F600\\\"\\\\\"")
    testing.equal(escaped.length(), 2)
    testing.equal(string_fragment_count(escaped[0]), 1)
    testing.equal(first_fragment_text(escaped[0]), "line\n\ttabA\u03B1\U0001F600\"\\")
    when escaped[0].kind is {
        Stage1TokenKind.string_literal(fragments: fragments) => {
            when fragments[0] is {
                Stage1StringFragment.literal(text: text) => {
                    testing.equal(text.length(), 14, "escaped literal has 14 Unicode scalars")
                    testing.equal(text[2], 'n')
                    testing.equal(text[4], '\n')
                    testing.equal(text[5], '\t')
                    testing.equal(text[9], 'A')
                    testing.equal(text[10], '\u03B1')
                    testing.equal(text[11], '\U0001F600')
                    testing.equal(text[12], '"')
                    testing.equal(text[13], '\\')
                }
                _ => { testing.fail("first fragment must be literal") }
            }
        }
        _ => { testing.fail("string literal kind expected") }
    }
    // Doubled braces produce literal braces; single braces interpolate.
    let braces = expect_ok("\"a{{{{b}}}}c\"")
    testing.equal(braces.length(), 2)
    testing.equal(string_fragment_count(braces[0]), 1, "literal braces stay one literal fragment")
    testing.equal(first_fragment_text(braces[0]), "a{{b}}c")
    // Interpolation fragments carry source span and position.
    let interp = expect_ok("\"count={{x + 1}}!\"")
    testing.equal(string_fragment_count(interp[0]), 3, "literal + interpolation + literal")
    when interp[0].kind is {
        Stage1TokenKind.string_literal(fragments: fragments) => {
            when fragments[0] is {
                Stage1StringFragment.literal(text: text) => { testing.equal(text, "count=") }
                _ => { testing.fail("fragment 0 must be literal") }
            }
            when fragments[1] is {
                Stage1StringFragment.interpolation(source: source, line: line, column: column, offset: offset) => {
                    testing.equal(source, "x + 1")
                    testing.equal(line, 1)
                    testing.equal(column, 9)
                    testing.equal(offset, 8)
                }
                _ => { testing.fail("fragment 1 must be interpolation") }
            }
            when fragments[2] is {
                Stage1StringFragment.literal(text: text) => { testing.equal(text, "!") }
                _ => { testing.fail("fragment 2 must be literal") }
            }
        }
        _ => { testing.fail("string literal kind expected") }
    }
    // Interpolation scans nested strings, braces, comments and raw strings.
    let nested = expect_ok("\"nested={{\"inner {{n}}\"}}\"")
    testing.equal(string_fragment_count(nested[0]), 2)
    when nested[0].kind is {
        Stage1TokenKind.string_literal(fragments: fragments) => {
            when fragments[1] is {
                Stage1StringFragment.interpolation(source: source, line: _, column: _, offset: _) => {
                    testing.equal(source, "\"inner {{n}}\"")
                }
                _ => { testing.fail("nested interpolation expected") }
            }
        }
        _ => { testing.fail("string literal kind expected") }
    }
    let with_comment = expect_ok("\"v={{ /* }} */ 1 }}\"")
    testing.equal(string_fragment_count(with_comment[0]), 2)
    when with_comment[0].kind is {
        Stage1TokenKind.string_literal(fragments: fragments) => {
            when fragments[1] is {
                Stage1StringFragment.interpolation(source: source, line: _, column: _, offset: _) => {
                    testing.equal(source, " /* }} */ 1 ")
                }
                _ => { testing.fail("comment interpolation expected") }
            }
        }
        _ => { testing.fail("string literal kind expected") }
    }
    // Empty string literal has zero fragments.
    let empty = expect_ok("\"\"")
    testing.equal(string_fragment_count(empty[0]), 0)
    // Unterminated and multi-line strings are errors with position.
    let unterminated = expect_error_contains("\"abc", "string literal is not closed")
    testing.equal(unterminated.line, 1)
    testing.equal(unterminated.column, 1)
    expect_error_contains("\"a\nb\"", "string literal cannot cross a line")
    expect_error_contains("\"oops }}\"", "single `}}` in a string")
    expect_error_contains("\"bad \\q escape\"", "is not an escape sequence")
    expect_error_contains("\"\\x4\"", "needs exactly two hexadecimal digits")
    let bad_scalar = expect_error_contains("\"\\uD800\"", "not a valid Unicode scalar value")
    testing.equal(bad_scalar.line, 1)
}

function test_characters_and_raw_strings() {
    let chars = expect_ok("'x' '\\n' '\\x41' '\\u03B1' '\\'' '\\\\' '\\0' '中' '\\U0001F600'")
    testing.equal(chars.length(), 10, "nine characters plus EOF")
    testing.equal(count_tag(chars, "character_literal"), 9)
    when chars[0].kind is {
        Stage1TokenKind.character_literal(value: v) => { testing.equal(v, 120) }
        _ => { testing.fail("'x' must be character literal 120") }
    }
    when chars[1].kind is {
        Stage1TokenKind.character_literal(value: v) => { testing.equal(v, 10) }
        _ => { testing.fail("'\\n' must be character literal 10") }
    }
    when chars[2].kind is {
        Stage1TokenKind.character_literal(value: v) => { testing.equal(v, 65) }
        _ => { testing.fail("'\\x41' must be character literal 65") }
    }
    when chars[3].kind is {
        Stage1TokenKind.character_literal(value: v) => { testing.equal(v, 945) }
        _ => { testing.fail("'\\u03B1' must be character literal 945") }
    }
    when chars[6].kind is {
        Stage1TokenKind.character_literal(value: v) => { testing.equal(v, 0) }
        _ => { testing.fail("'\\0' must be character literal 0") }
    }
    when chars[7].kind is {
        Stage1TokenKind.character_literal(value: v) => { testing.equal(v, 20013) }
        _ => { testing.fail("'中' must be character literal 20013") }
    }
    when chars[8].kind is {
        Stage1TokenKind.character_literal(value: v) => { testing.equal(v, 128512) }
        _ => { testing.fail("'\\U0001F600' must be character literal 128512") }
    }
    expect_error_contains("''", "character literal must contain exactly one character")
    expect_error_contains("'ab'", "character literal must contain exactly one character")
    expect_error_contains("'", "character literal is not closed")
    expect_error_contains("'\\q'", "is not an escape sequence")

    let raw = expect_ok("`raw \\n {{x}} \"q\" // not comment`")
    testing.equal(raw.length(), 2)
    testing.equal(stage1_token_kind_tag(raw[0].kind), "raw_string_literal")
    when raw[0].kind is {
        Stage1TokenKind.raw_string_literal(value: value) => {
            testing.equal(value, "raw \\n {{x}} \"q\" // not comment")
        }
        _ => { testing.fail("raw string literal expected") }
    }
    // Raw strings may span lines; CRLF normalizes to '\n'.
    let multiline = expect_ok("`first\nsecond`")
    when multiline[0].kind is {
        Stage1TokenKind.raw_string_literal(value: value) => {
            testing.equal(value, "first\nsecond")
        }
        _ => { testing.fail("multiline raw string expected") }
    }
    let crlf = expect_ok("`a\r\nb`")
    when crlf[0].kind is {
        Stage1TokenKind.raw_string_literal(value: value) => {
            testing.equal(value, "a\nb")
        }
        _ => { testing.fail("raw string must normalize CRLF") }
    }
    expect_error_contains("`abc", "raw string is not closed")
    // Adjacent literal whitespace inside backticks is preserved.
    let spaced = expect_ok("`  `")
    when spaced[0].kind is {
        Stage1TokenKind.raw_string_literal(value: value) => { testing.equal(value, "  ") }
        _ => { testing.fail("raw string with spaces expected") }
    }
}

function test_operators() {
    // Valid multi-character operators; stage0's forbidden spellings (...,
    // ..<, ..=, &&, ||, ++, --, ::, :=, .., <>, &^, <-) are negative checks.
    let ops = expect_ok("<<= >>= => -> == != <= >= += -= *= /= %= &= |= ^= << >>")
    testing.equal(ops.length(), 19, "18 long operators plus EOF")
    testing.equal(count_tag(ops, "operator"), 18)
    testing.equal(operator_text(ops[0]), "<<=")
    testing.equal(operator_text(ops[1]), ">>=")
    testing.equal(operator_text(ops[2]), "=>")
    testing.equal(operator_text(ops[17]), ">>")
    // Greedy longest match: != not ! + =, >>= not >> + =, <= not < + =.
    let greedy = expect_ok("a>=b==c!=d<<=e>>=f<=g")
    let mutable i = 0
    let mutable op_texts = ""
    while i < greedy.length() {
        let t = operator_text(greedy[i])
        if t != "" then {
            op_texts = op_texts + "[" + t + "]"
        }
        i += 1
    }
    testing.equal(op_texts, "[>=][==][!=][<<=][>>=][<=]")
    // Single-character punctuation.
    let singles = expect_ok("+ - * / % < > = & | ^ ~ . , : ; ( ) [ ] {{ }}")
    testing.equal(singles.length(), 23, "22 single operators plus EOF")
    testing.equal(count_tag(singles, "operator"), 22)
    testing.equal(operator_text(singles[0]), "+")
    testing.equal(operator_text(singles[21]), "}}")
    // Forbidden spellings report targeted diagnostics.
    let and_error = expect_error_contains("a && b", "use the word `and` instead of `&&`")
    testing.equal(and_error.column, 3)
    expect_error_contains("a || b", "use the word `or`")
    expect_error_contains("a ++", "X has no `++`")
    expect_error_contains("a --", "X has no `--`")
    expect_error_contains("0..10", "`..` is not X notation")
    expect_error_contains("0..<10", "`..<` is not X notation")
    expect_error_contains("0..=10", "`..=` is not X notation")
    expect_error_contains("0...10", "`...` is not X notation")
    expect_error_contains("a <> b", "use `!=` for not-equal")
    expect_error_contains("a :: b", "use `.` instead of `::`")
    expect_error_contains("x := 1", "X has no `:=`")
    expect_error_contains("a <- b", "channel.send")
    expect_error_contains("a &^ b", "X has no `&^`")
    expect_error_contains("a ! b", "use the word `not`")
    expect_error_contains("a \\ b", "cannot appear outside a string")
    let bad_char = expect_error_contains("@", "is not part of the X language here")
    testing.equal(bad_char.column, 1)
    testing.equal(bad_char.offset, 0)
    expect_error_contains("a = 1 ≤ 2", "the mathematical symbol U+2264")
    expect_error_contains("a = 1 \u2200 2", "the mathematical symbol U+2200")
}

function test_comments_and_whitespace() {
    let tokens = expect_ok("a // comment\nb /* block\ncomment */ c\td\x0c")
    testing.equal(tokens.length(), 6, "a, newline, b, c, d, EOF")
    testing.equal(count_tag(tokens, "newline"), 1)
    testing.equal(count_tag(tokens, "identifier"), 4)
    testing.equal(tokens[0].line, 1)
    testing.equal(tokens[0].column, 1)
    testing.equal(tokens[2].line, 2)
    testing.equal(tokens[2].column, 1)
    testing.equal(tokens[3].line, 3)
    testing.equal(tokens[3].column, 12)
    testing.equal(tokens[4].line, 3)
    testing.equal(tokens[4].column, 14)
    // Comments do not produce tokens and line comments keep Unicode text opaque.
    let comments = expect_ok("// 中文 \"quote\"\n/* nested // text */ x")
    testing.equal(comments.length(), 3)
    testing.equal(stage1_token_kind_tag(comments[0].kind), "newline")
    testing.equal(comments[1].line, 2)
    testing.equal(comments[1].column, 22)
    // Block comments do not nest in X; the first */ closes, so the tail
    // `c */` tokenizes as identifier c, operator *, operator /.
    let closed_early = expect_ok("/* a /* b */ c */")
    testing.equal(closed_early.length(), 4)
    testing.equal(stage1_token_kind_tag(closed_early[0].kind), "identifier")
    testing.equal(stage1_token_kind_tag(closed_early[1].kind), "operator")
    testing.equal(operator_text(closed_early[1]), "*")
    testing.equal(operator_text(closed_early[2]), "/")
    expect_error_contains("/* never ends", "block comment is not closed")
    // CRLF is one newline token; lone CR is a newline token; line numbers advance.
    let crlf = expect_ok("a\r\nb\rc")
    testing.equal(crlf.length(), 6)
    testing.equal(count_tag(crlf, "newline"), 2)
    testing.equal(crlf[0].line, 1)
    testing.equal(crlf[2].line, 2)
    testing.equal(crlf[2].column, 1)
    testing.equal(crlf[4].line, 3)
    testing.equal(crlf[4].column, 1)
    // Position of tokens after a newline: line and column are 1-based.
    let positioned = expect_ok("module m\n  let x = 7\n")
    testing.equal(positioned.length(), 9)
    testing.equal(positioned[3].line, 2)
    testing.equal(positioned[3].column, 3)
    testing.equal(positioned[6].line, 2)
    testing.equal(positioned[6].column, 11)
    // Leading UTF-8 BOM is ignored.
    let bom = expect_ok("\uFEFFmodule")
    testing.equal(bom.length(), 2)
    testing.equal(stage1_token_kind_tag(bom[0].kind), "keyword")
    testing.equal(bom[0].line, 1)
    testing.equal(bom[0].column, 1)
}

function smoke_source(label: string, path: string, fallback: string) -> integer {
    let mutable text = fallback
    let mutable from_file = false
    when filesystem.read_text(path) is {
        Result.ok(value: content) => {
            text = content
            from_file = true
        }
        Result.error(problem: _) => {
            text = fallback
        }
    }
    when stage1_lexer_tokenize(text) is {
        Result.ok(value: tokens) => {
            let count = tokens.length()
            testing.is_true(count > 0, label + ": token count must be positive")
            testing.equal(stage1_token_kind_tag(last_token(tokens).kind), "eof", label + ": last token must be EOF")
            testing.is_true(count_tag(tokens, "keyword") > 0, label + ": source has keywords")
            testing.is_true(count_tag(tokens, "operator") > 0, label + ": source has operators")
            return count
        }
        Result.error(problem: e) => {
            testing.fail(label + ": tokenize failed at " + string(e.line) + ":" + string(e.column) + ": " + e.message)
            return 0
        }
    }
    return 0
}

function main() {
    test_empty_and_eof()
    print("ok empty/eof")
    test_keywords()
    print("ok keywords")
    test_identifiers()
    print("ok identifiers")
    test_numbers()
    print("ok numbers")
    test_strings()
    print("ok strings")
    test_characters_and_raw_strings()
    print("ok characters/raw")
    test_operators()
    print("ok operators")
    test_comments_and_whitespace()
    print("ok comments/whitespace")
    let lexer_path = "compiler/stage1/src/stage1_lexer.x"
    let token_path = "compiler/stage1/src/stage1_token.x"
    let test_path = "compiler/stage1/tests/lexer_selftest.x"
    let fallback_source = "module fallback\nfunction f(x: integer) -> integer {{ return x + 1 }}\n"
    let c1 = smoke_source("lexer source", lexer_path, fallback_source)
    testing.is_true(c1 > 0, "lexer source smoke tokenized")
    let c2 = smoke_source("token source", token_path, fallback_source)
    testing.is_true(c2 > 0, "token source smoke tokenized")
    let c3 = smoke_source("selftest source", test_path, fallback_source)
    testing.is_true(c3 > 0, "selftest source smoke tokenized")
    print("smoke tokens: " + string(c1) + ", " + string(c2) + ", " + string(c3))
    print("stage1 lexer selftest: all checks passed")
}
