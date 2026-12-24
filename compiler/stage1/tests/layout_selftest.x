// X stage1 self-hosting compiler: layout selftest (self-contained bundle)
//
// GENERATED FILE: do not edit directly.  Regenerate from
//   compiler/stage1/src/stage1_token.x
//   compiler/stage1/src/stage1_lexer.x
//   compiler/stage1/src/stage1_layout.x
//   compiler/stage1/tests/layout_selftest_body.x
// with:
//   python -I compiler/stage1/tools/layout_generate_selftest.py
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/layout_selftest.x
//
// The bundle merges the stage1 token, lexer and layout declarations into one
// module because the stage0 import loader only searches stdlib directories.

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

// ---- begin selftest body (tests/layout_selftest_body.x) ----
// X stage1 self-hosting compiler: layout selftest body (template)
//
// This file holds the layout assertions that are bundled by
//   python -I compiler/stage1/tools/layout_generate_selftest.py
// with src/stage1_token.x, src/stage1_lexer.x and src/stage1_layout.x into
// tests/layout_selftest.x.  The resulting file is self-contained and runs
// without X_STDLIB:
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/layout_selftest.x
//
// In X source string literals a literal `{` must be written `{{` and a
// literal `}` as `}}`; the expected-signature strings below therefore encode
// brace operators as LB/RB instead of emitting braces.
//
// Signature encoding (one symbol per emitted token, space separated):
//   keyword -> kw:<name>      identifier -> id:<name>
//   integer_literal -> int:<n>   float -> flt / char -> chr / string -> str
//   raw_string_literal -> raw   underscore -> _
//   operator -> op:<text> (with `{` -> LB and `}` -> RB)
//   statement_separator -> SEP  eof -> EOF  newline -> NL (must never appear)

function layout_tokens_for(source: string) -> [Stage1Token] {
    when stage1_lexer_tokenize(source) is {
        Result.ok(value: raw) => {
            return stage1_layout_apply_layout(raw)
        }
        Result.error(problem: e) => {
            testing.fail("expected tokenize+layout to succeed for `" + source + "`: " + e.message)
            let empty: [Stage1Token] = []
            return empty
        }
    }
    let empty: [Stage1Token] = []
    return empty
}

function layout_token_symbol(token: Stage1Token) -> string {
    when token.kind is {
        Stage1TokenKind.keyword(name: name) => { return "kw:" + name }
        Stage1TokenKind.identifier(name: name) => { return "id:" + name }
        Stage1TokenKind.integer_literal(value: value) => { return "int:" + string(value) }
        Stage1TokenKind.float_literal(value: _) => { return "flt" }
        Stage1TokenKind.character_literal(value: _) => { return "chr" }
        Stage1TokenKind.string_literal(fragments: _) => { return "str" }
        Stage1TokenKind.raw_string_literal(value: _) => { return "raw" }
        Stage1TokenKind.operator(text: text) => {
            if text == "{{" then {
                return "LB"
            }
            if text == "}}" then {
                return "RB"
            }
            return "op:" + text
        }
        Stage1TokenKind.underscore => { return "_" }
        Stage1TokenKind.newline => { return "NL" }
        Stage1TokenKind.statement_separator => { return "SEP" }
        Stage1TokenKind.eof => { return "EOF" }
    }
    return "???"
}

function layout_signature(tokens: [Stage1Token]) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < tokens.length() {
        if i > 0 then {
            out = out + " "
        }
        out = out + layout_token_symbol(tokens[i])
        i += 1
    }
    return out
}

function layout_expect(source: string, expected: string) {
    let laid = layout_tokens_for(source)
    let actual = layout_signature(laid)
    testing.equal(actual, expected, "layout signature of `" + source + "`")
}

function layout_count_tag(tokens: [Stage1Token], tag: string) -> integer {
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

// Every layout result must drop all Newline tokens and end in a single Eof.
function layout_expect_clean(source: string) {
    let laid = layout_tokens_for(source)
    testing.equal(layout_count_tag(laid, "newline"), 0,
        "laid-out stream of `" + source + "` must contain no Newline tokens")
    testing.equal(layout_count_tag(laid, "eof"), 1,
        "laid-out stream of `" + source + "` must contain exactly one Eof")
    testing.is_true(laid.length() > 0, "laid-out stream of `" + source + "` must not be empty")
    let last = laid[laid.length() - 1]
    testing.equal(stage1_token_kind_tag(last.kind), "eof",
        "last laid-out token of `" + source + "` must be Eof")
}

// ---------------------------------------------------------------- newlines / EOF

function test_newlines_and_eof() {
    layout_expect("", "EOF")
    layout_expect("   \t  ", "EOF")
    layout_expect("\n\n", "EOF")
    layout_expect("\n\n\n   \n", "EOF")
    layout_expect("a", "id:a EOF")
    layout_expect("a\nb", "id:a SEP id:b EOF")
    layout_expect("a\nb\n", "id:a SEP id:b SEP EOF")
    layout_expect("a\n\n\nb", "id:a SEP id:b EOF")
    layout_expect("a\n\n\n", "id:a SEP EOF")
    let laid = layout_tokens_for("a\nb\n")
    testing.equal(laid.length(), 5, "a\\nb\\n -> a SEP b SEP EOF")
    testing.equal(stage1_token_kind_tag(laid[0].kind), "identifier")
    testing.equal(stage1_token_kind_tag(laid[1].kind), "statement_separator")
    testing.equal(stage1_token_kind_tag(laid[2].kind), "identifier")
    testing.equal(stage1_token_kind_tag(laid[3].kind), "statement_separator")
    testing.equal(stage1_token_kind_tag(laid[4].kind), "eof")
    // Eof is carried through unchanged, including position.
    layout_expect_clean("a\nb\n")
    layout_expect_clean("")
    layout_expect_clean("\n\n")
    let eof_source = layout_tokens_for("a\n")
    let eof_tok = eof_source[eof_source.length() - 1]
    testing.equal(eof_tok.line, 2, "EOF line after trailing newline")
    testing.equal(eof_tok.column, 1, "EOF column after trailing newline")
}

// ---------------------------------------------------------------- parentheses / brackets

function test_parens_and_brackets() {
    // Line breaks inside (...) or [...] never produce separators.
    layout_expect("f(1,\n2)", "id:f op:( int:1 op:, int:2 op:) EOF")
    layout_expect("f(\n1\n)\nx", "id:f op:( int:1 op:) SEP id:x EOF")
    layout_expect("f(a\n+b)", "id:f op:( id:a op:+ id:b op:) EOF")
    layout_expect("f(g(\n1)\n, 2)", "id:f op:( id:g op:( int:1 op:) op:, int:2 op:) EOF")
    layout_expect("a[0\n]", "id:a op:[ int:0 op:] EOF")
    layout_expect("a[\n1\n]\nb", "id:a op:[ int:1 op:] SEP id:b EOF")
    // A break between `)` and the following token is outside the parens.
    layout_expect(")\nx", "op:) SEP id:x EOF")
    layout_expect("]\nx", "op:] SEP id:x EOF")
    // Paren depth never drops below zero on stray closers.
    layout_expect("))\nx", "op:) op:) SEP id:x EOF")
    layout_expect_clean("f(\n1\n)\nx")
    layout_expect_clean("a[\n1\n]\nb")
}

// ---------------------------------------------------------------- braces and brace_stack

function test_braces() {
    // Inside a brace block line breaks produce separators again.
    layout_expect("{{\na\n}}", "LB id:a SEP RB EOF")
    layout_expect("{{\na\nb\n}}", "LB id:a SEP id:b SEP RB EOF")
    // First line break after `{` has `{` as previous token, which cannot end
    // a statement, so no separator is emitted before `a`.
    layout_expect("{{\n\na\n}}", "LB id:a SEP RB EOF")
    // `{` resets paren depth: a function body inside call parens gets layout.
    layout_expect(
        "f(function() {{\nreturn 1\n}})\nx",
        "id:f op:( kw:function op:( op:) LB kw:return int:1 SEP RB op:) SEP id:x EOF")
    // `}` restores the surrounding paren depth: the break after `}` before
    // `)` is ignored, the break after `)` is not.
    layout_expect(
        "f(\n{{\n a\n }}\n)\nx",
        "id:f op:( LB id:a SEP RB op:) SEP id:x EOF")
    // `{` inside call parens: inner newlines separate, and after `}` the
    // restored depth hides the newline before the next argument.
    layout_expect(
        "f({{ a\nb }}\nc)",
        "id:f op:( LB id:a SEP id:b RB id:c op:) EOF")
    // Stray `}` with an empty brace stack leaves paren depth untouched.
    layout_expect("}}\nx", "RB SEP id:x EOF")
    layout_expect("a }}\nb", "id:a RB SEP id:b EOF")
    layout_expect_clean("if x then {{\n a\n}} else {{\nb\n}}")
    layout_expect_clean("f(function() {{\nreturn 1\n}})\nx")
}

// ---------------------------------------------------------------- else / catch / finally

function test_else_catch_finally() {
    // `}` followed by else/catch/finally continues the statement: no SEP.
    layout_expect(
        "if x then {{\na\n}} else {{\nb\n}}",
        "kw:if id:x kw:then LB id:a SEP RB kw:else LB id:b SEP RB EOF")
    layout_expect(
        "try {{\na\n}} catch e {{\nb\n}} finally {{\nc\n}}",
        "kw:try LB id:a SEP RB kw:catch id:e LB id:b SEP RB kw:finally LB id:c SEP RB EOF")
    // The look-ahead skips line breaks between `}` and else/catch/finally.
    layout_expect(
        "if x then {{\na\n}}\nelse {{\nb\n}}",
        "kw:if id:x kw:then LB id:a SEP RB kw:else LB id:b SEP RB EOF")
    layout_expect(
        "if x then {{\na\n}}\n\n\nelse {{\nb\n}}",
        "kw:if id:x kw:then LB id:a SEP RB kw:else LB id:b SEP RB EOF")
    layout_expect(
        "try {{\na\n}}\ncatch e {{\nb\n}}\nfinally {{\nc\n}}",
        "kw:try LB id:a SEP RB kw:catch id:e LB id:b SEP RB kw:finally LB id:c SEP RB EOF")
    layout_expect(
        "if x then {{\na\n}}\nelse\n{{\n b\n}}",
        "kw:if id:x kw:then LB id:a SEP RB kw:else LB id:b SEP RB EOF")
    // Any other token after `}` still ends the statement.
    layout_expect(
        "if x then {{\na\n}}\nx",
        "kw:if id:x kw:then LB id:a SEP RB SEP id:x EOF")
    layout_expect(
        "try {{\na\n}}\n\nx",
        "kw:try LB id:a SEP RB SEP id:x EOF")
    layout_expect(
        "if x then {{\na\n}}\nwhen y {{\nb\n}}",
        "kw:if id:x kw:then LB id:a SEP RB SEP kw:when id:y LB id:b SEP RB EOF")
    // Only a `}` immediately before the look-ahead triggers continuation:
    // `then` is not a statement end, so no SEP appears before `else`.
    layout_expect("if x then\nelse", "kw:if id:x kw:then kw:else EOF")
    layout_expect_clean("if x then {{\na\n}}\nelse {{\nb\n}}")
}

// ---------------------------------------------------------------- semicolons / dedupe

function test_semicolons_and_dedupe() {
    layout_expect("a; b", "id:a SEP id:b EOF")
    layout_expect("a;b", "id:a SEP id:b EOF")
    layout_expect("a;;b", "id:a SEP id:b EOF")
    layout_expect("a; ; b", "id:a SEP id:b EOF")
    layout_expect("a;\nb", "id:a SEP id:b EOF")
    layout_expect("a\n;b", "id:a SEP id:b EOF")
    layout_expect("a\n;\nb", "id:a SEP id:b EOF")
    layout_expect("a;\n\n;b", "id:a SEP id:b EOF")
    layout_expect("a;;\nb", "id:a SEP id:b EOF")
    layout_expect("let a = 1; let b = 2", "kw:let id:a op:= int:1 SEP kw:let id:b op:= int:2 EOF")
    // `;` emits a separator regardless of paren/bracket depth (lexer.ml).
    layout_expect("f(a; b)", "id:f op:( id:a SEP id:b op:) EOF")
    layout_expect("[a; b]", "op:[ id:a SEP id:b op:] EOF")
    layout_expect("f(a;\nb)", "id:f op:( id:a SEP id:b op:) EOF")
    // Separator at the very start is emitted once; trailing `;` stays.
    layout_expect(";a", "SEP id:a EOF")
    layout_expect(";", "SEP EOF")
    layout_expect("a;", "id:a SEP EOF")
    layout_expect("a\n;", "id:a SEP EOF")
    layout_expect("f(); g()", "id:f op:( op:) SEP id:g op:( op:) EOF")
    layout_expect("a;\n\nb\n\nc", "id:a SEP id:b SEP id:c EOF")
    layout_expect_clean("a;;;b")
    layout_expect_clean("let a = 1; let b = 2")
}

// ---------------------------------------------------------------- can_end_statement

function test_can_end_statement() {
    // Keywords that can end a statement.
    let ending_keywords: [string] = ["true", "false", "none", "self", "return", "break", "continue", "any"]
    let mutable i = 0
    while i < ending_keywords.length() {
        let keyword_name = ending_keywords[i]
        layout_expect(keyword_name + "\nx", "kw:" + keyword_name + " SEP id:x EOF")
        i += 1
    }
    // All other X keywords cannot end a statement.
    let non_ending_keywords: [string] = [
        "module", "import", "export", "function", "record", "choice", "interface",
        "newtype", "alias", "constant", "let", "mutable", "if", "then", "else",
        "when", "while", "loop", "for", "in", "type", "named", "is", "as",
        "where", "and", "or", "not", "until", "through", "from", "concurrently",
        "wait", "try", "catch", "finally", "throw", "asm", "naked", "naked_asm",
    ]
    i = 0
    while i < non_ending_keywords.length() {
        let keyword_name = non_ending_keywords[i]
        layout_expect(keyword_name + "\nx", "kw:" + keyword_name + " id:x EOF")
        i += 1
    }
    // Literals, identifiers, raw strings and `_` can end a statement.
    layout_expect("a\nx", "id:a SEP id:x EOF")
    layout_expect("1\nx", "int:1 SEP id:x EOF")
    layout_expect("1.5\nx", "flt SEP id:x EOF")
    layout_expect("'c'\nx", "chr SEP id:x EOF")
    layout_expect("\"s\"\nx", "str SEP id:x EOF")
    layout_expect("`r`\nx", "raw SEP id:x EOF")
    layout_expect("_\nx", "_ SEP id:x EOF")
    // Only `)`, `]` and `}` can end a statement among operators.
    layout_expect(")\nx", "op:) SEP id:x EOF")
    layout_expect("]\nx", "op:] SEP id:x EOF")
    layout_expect("}}\nx", "RB SEP id:x EOF")
    let non_ending_ops: [string] = ["+", ".", ",", "=", "*", ":", "<", "->"]
    i = 0
    while i < non_ending_ops.length() {
        let op = non_ending_ops[i]
        layout_expect(op + "\nx", "op:" + op + " id:x EOF")
        i += 1
    }
    // An opening delimiter cannot end a statement; `(` and `[` also suppress
    // the line break via paren depth, while `{` resets depth to 0 and still
    // does not produce a separator because `{` itself cannot end.
    layout_expect("(\nx", "op:( id:x EOF")
    layout_expect("[\nx", "op:[ id:x EOF")
    layout_expect("{{\nx", "LB id:x EOF")
    // A line break after an incomplete binary operator is ignored.
    layout_expect("let a = 1 +\n2", "kw:let id:a op:= int:1 op:+ int:2 EOF")
    layout_expect("a = 1 +\n2\nb", "id:a op:= int:1 op:+ int:2 SEP id:b EOF")
    layout_expect("if x then\ny", "kw:if id:x kw:then id:y EOF")
    layout_expect("a.\nb", "id:a op:. id:b EOF")
    layout_expect_clean("let a = 1 +\n2\nb")
}

// ---------------------------------------------------------------- keyword after dot

function test_keyword_after_dot() {
    // The token before the line break is a keyword preceded (among significant
    // tokens) by `.`: after_dot makes it able to end the statement.
    layout_expect("x.\nnot\ny", "id:x op:. kw:not SEP id:y EOF")
    layout_expect("x.not\ny", "id:x op:. kw:not SEP id:y EOF")
    layout_expect("x.\nelse\ny", "id:x op:. kw:else SEP id:y EOF")
    layout_expect("x.\nreturn\ny", "id:x op:. kw:return SEP id:y EOF")
    // Without the dot the same keyword cannot end the statement.
    layout_expect("x not\ny", "id:x kw:not id:y EOF")
    layout_expect("a\nnot\ny", "id:a SEP kw:not id:y EOF")
    // The break directly after the dot is governed by the dot itself, which
    // cannot end a statement.
    layout_expect("x.\nnot", "id:x op:. kw:not EOF")
    layout_expect("x.\nreturn", "id:x op:. kw:return EOF")
    // More than one token between probe and dot: `prev2_sig` is the token
    // immediately before the keyword, so a keyword after `x.y.` still works.
    layout_expect("x.y.\nnot\nz", "id:x op:. id:y op:. kw:not SEP id:z EOF")
    // A separator is not significant, so after a separator prev2_sig is still
    // `.`: the keyword after the separator still sees after_dot and ends the
    // statement again.
    layout_expect("x.\n;not\ny", "id:x op:. SEP kw:not SEP id:y EOF")
    layout_expect_clean("x.\nnot\ny")
}

// ---------------------------------------------------------------- positions / CRLF / comments

function test_positions_and_crlf() {
    // `let x = 1\n  x\n`
    let laid = layout_tokens_for("let x = 1\n  x\n")
    testing.equal(layout_signature(laid), "kw:let id:x op:= int:1 SEP id:x SEP EOF")
    testing.equal(laid.length(), 8)
    testing.equal(laid[0].line, 1)
    testing.equal(laid[0].column, 1)
    testing.equal(laid[0].offset, 0)
    testing.equal(laid[3].line, 1)
    testing.equal(laid[3].column, 9)
    testing.equal(laid[3].offset, 8)
    testing.equal(laid[4].line, 1)
    testing.equal(laid[4].column, 10)
    testing.equal(laid[4].offset, 9)
    testing.equal(laid[5].line, 2)
    testing.equal(laid[5].column, 3)
    testing.equal(laid[5].offset, 12)
    testing.equal(laid[6].line, 2)
    testing.equal(laid[6].column, 4)
    testing.equal(laid[6].offset, 13)
    testing.equal(laid[7].line, 3)
    testing.equal(laid[7].column, 1)
    testing.equal(laid[7].offset, 14)
    // Semicolon-created separator keeps the `;` position.
    let semi = layout_tokens_for("a; b")
    testing.equal(layout_signature(semi), "id:a SEP id:b EOF")
    testing.equal(semi.length(), 4)
    testing.equal(semi[1].line, 1)
    testing.equal(semi[1].column, 2)
    testing.equal(semi[1].offset, 1)
    testing.equal(semi[2].line, 1)
    testing.equal(semi[2].column, 4)
    testing.equal(semi[2].offset, 3)
    // CRLF: `\r\n` is one newline token; separator inherits its position.
    layout_expect("a\r\nb", "id:a SEP id:b EOF")
    layout_expect("a\r\nb\r\n", "id:a SEP id:b SEP EOF")
    layout_expect("a\r\nb\rc", "id:a SEP id:b SEP id:c EOF")
    layout_expect("a;\r\nb", "id:a SEP id:b EOF")
    layout_expect("f(\r\n1\r\n)\r\nb", "id:f op:( int:1 op:) SEP id:b EOF")
    let crlf = layout_tokens_for("a\r\nb\r\n")
    testing.equal(crlf.length(), 5)
    testing.equal(crlf[1].line, 1, "CRLF separator line")
    testing.equal(crlf[1].column, 2, "CRLF separator column")
    testing.equal(crlf[1].offset, 1, "CRLF separator offset")
    testing.equal(crlf[2].line, 2, "token after CRLF line")
    testing.equal(crlf[2].column, 1, "token after CRLF column")
    testing.equal(crlf[2].offset, 3, "token after CRLF offset")
    testing.equal(crlf[3].line, 2, "CRLF trailing separator line")
    testing.equal(crlf[3].column, 2, "CRLF trailing separator column")
    testing.equal(crlf[3].offset, 4, "CRLF trailing separator offset")
    testing.equal(crlf[4].line, 3, "EOF line after CRLF")
    // Comments produce no tokens of their own; the surrounding break remains.
    layout_expect("a // c\nb", "id:a SEP id:b EOF")
    layout_expect("a /* c */\nb", "id:a SEP id:b EOF")
    layout_expect("a /* c\nd */ b", "id:a id:b EOF")
    layout_expect_clean("a\r\nb\r\n")
}

// ---------------------------------------------------------------- bundled source smoke

function layout_smoke_source(label: string, path: string, fallback: string) -> integer {
    let mutable text = fallback
    when filesystem.read_text(path) is {
        Result.ok(value: content) => {
            text = content
        }
        Result.error(problem: _) => {
            text = fallback
        }
    }
    when stage1_lexer_tokenize(text) is {
        Result.ok(value: raw) => {
            let laid = stage1_layout_apply_layout(raw)
            testing.is_true(laid.length() > 0, label + ": laid-out token count must be positive")
            testing.equal(layout_count_tag(laid, "newline"), 0, label + ": no Newline tokens survive layout")
            let last = laid[laid.length() - 1]
            testing.equal(stage1_token_kind_tag(last.kind), "eof", label + ": last token must be Eof")
            return laid.length()
        }
        Result.error(problem: e) => {
            testing.fail(label + ": tokenize failed at " + string(e.line) + ":" + string(e.column) + ": " + e.message)
            return 0
        }
    }
    return 0
}

function test_source_smoke() {
    let fallback_source = "module fallback\nfunction f(x: integer) -> integer {{ return x + 1 }}\n"
    let c1 = layout_smoke_source("layout source", "compiler/stage1/src/stage1_layout.x", fallback_source)
    let c2 = layout_smoke_source("layout fixture", "compiler/tests/lexer_parser/fixtures/positive/lexer_layout.x", fallback_source)
    testing.is_true(c1 > 0, "stage1_layout.x laid out")
    testing.is_true(c2 > 0, "lexer_layout fixture laid out")
    print("smoke tokens: " + string(c1) + ", " + string(c2))
}

function main() {
    test_newlines_and_eof()
    print("ok newlines/eof")
    test_parens_and_brackets()
    print("ok parens/brackets")
    test_braces()
    print("ok braces")
    test_else_catch_finally()
    print("ok else/catch/finally")
    test_semicolons_and_dedupe()
    print("ok semicolons/dedupe")
    test_can_end_statement()
    print("ok can_end_statement")
    test_keyword_after_dot()
    print("ok keyword-after-dot")
    test_positions_and_crlf()
    print("ok positions/crlf/comments")
    test_source_smoke()
    print("stage1 layout selftest: all checks passed")
}
