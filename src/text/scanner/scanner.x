// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package scanner provides a scanner and tokenizer for UTF-8-encoded text.
// It takes an io.Reader providing the source, which then can be tokenized
// through repeated calls to the Scan function. For compatibility with
// existing tools, the NUL character is not allowed. If the first character
// in the source is a UTF-8 encoded byte order mark (BOM), it is discarded.
//
// By default, a [Scanner] skips white space and Go comments and recognizes all
// literals as defined by the Go language specification. It may be
// customized to recognize only a subset of those literals and to recognize
// different identifier and white space characters.

// X 0.0.2 — src/text/scanner/scanner.x
module scanner

import bytes
import fmt
import io
import os
import unicode
import unicode.utf8

// Position is a value that represents a source position.
// A position is valid if Line > 0.
export struct Position {
    export filename: string,
    export offset: integer,
    export line: integer,
    export column: integer,
}

// Position.is_valid reports whether the position is valid.
export function (pos: &Position).is_valid() -> boolean {
    return pos.line > 0
}

export function (mutable pos: Position).string() -> string {
    let mutable s = pos.filename
    if s == "" {
        s = "<input>"
    }
    if pos.is_valid() {
        s += fmt::sprintf(":%d:%d", pos.line, pos.column)
    }
    return s
}

export const SCAN_IDENTS = 1 << -IDENT

export const SCAN_INTS = 1 << -INT

export const SCAN_FLOATS = 1 << -FLOAT

export const SCAN_CHARS = 1 << -CHAR

export const SCAN_STRINGS = 1 << -STRING

export const SCAN_RAW_STRINGS = 1 << -RAW_STRING

export const SCAN_COMMENTS = 1 << -COMMENT

export const SKIP_COMMENTS = 1 << -SKIP_COMMENT

export const GO_TOKENS = SCAN_IDENTS | SCAN_FLOATS | SCAN_CHARS | SCAN_STRINGS | SCAN_RAW_STRINGS | SCAN_COMMENTS | SKIP_COMMENTS

export const EOF = -1

export const IDENT = -2

export const INT = -3

export const FLOAT = -4

export const CHAR = -5

export const STRING = -6

export const RAW_STRING = -7

export const COMMENT = -8

// internal use only
const SKIP_COMMENT = -9

let token_string_inner: {character: string} = {
    EOF: "EOF",
    IDENT: "Ident",
    INT: "Int",
    FLOAT: "Float",
    CHAR: "Char",
    STRING: "String",
    RAW_STRING: "RawString",
    COMMENT: "Comment",
}

// token_string returns a printable string for a token or Unicode character.
export function token_string(tok: character) -> string {
    {
        let (s, found) = token_string_inner[tok]
        if found {
            return s
        }
    }
    return fmt::sprintf("%q", tok as string)
}

// GO_WHITESPACE is the default value for the `Scanner`'s Whitespace field.
// Its value selects Go's white space characters.
export const GO_WHITESPACE = (1 << '\t') | (1 << '\n') | (1 << '\r') | (1 << ' ')

const BUF_LEN = 1024

// A Scanner implements reading of Unicode characters and tokens from an `io::Reader`.
export struct Scanner {
    src: io::Reader,
    src_buf: [byte; BUF_LEN + 1],
    src_pos: integer,
    src_end: integer,
    src_buf_offset: integer,
    line: integer,
    column: integer,
    last_line_len: integer,
    last_char_len: integer,
    tok_buf: bytes::Buffer,
    tok_pos: integer,
    tok_end: integer,
    ch: character,
    export error: (&Scanner, string) -> unit,
    export error_count: integer,
    export mode: uint,
    export whitespace: uint64,
    export is_ident_rune: (character, integer) -> boolean,
    export position: Position,
}

export function (self_recv: &Scanner).is_valid() -> boolean {
    return self_recv.position.is_valid()
}

export function (self_recv: Scanner).string() -> string {
    return self_recv.position.string()
}

// Scanner.init initializes a `Scanner` with a new source and returns s.
// `Scanner.error` is set to nil, `Scanner.error_count` is set to 0, `Scanner.mode` is set to `GO_TOKENS`,
// and `Scanner.whitespace` is set to `GO_WHITESPACE`.
export function (mutable s: &Scanner).init(src: io::Reader) -> &Scanner {
    s.src = src
    s.src_buf[0] = utf8::RUNE_SELF
    s.src_pos = 0
    s.src_end = 0
    s.src_buf_offset = 0
    s.line = 1
    s.column = 0
    s.last_line_len = 0
    s.last_char_len = 0
    s.tok_pos = -1
    s.ch = -2
    s.error = nil
    s.error_count = 0
    s.mode = GO_TOKENS
    s.whitespace = GO_WHITESPACE
    s.position.line = 0
    return s
}

// Scanner.next_inner reads and returns the next Unicode character. It is designed such
// that only a minimal amount of work needs to be done in the common ASCII
// case (one test to check for both ASCII and end-of-buffer, and one test
// to check for newlines).
function (mutable s: &Scanner).next_inner() -> character {
    let mutable ch = s.src_buf[s.src_pos] as character
    let mutable width = 1
    if ch >= utf8::RUNE_SELF {
        while s.src_pos + utf8::UTF_MAX > s.src_end and not utf8::full_rune(s.src_buf[s.src_pos..<s.src_end]) {
            if s.tok_pos >= 0 {
                s.tok_buf.write(s.src_buf[s.tok_pos..<s.src_pos])
                s.tok_pos = 0
            }
            s.src_buf[0..].copy_from(s.src_buf[s.src_pos..<s.src_end])
            s.src_buf_offset += s.src_pos
            let i = s.src_end - s.src_pos
            let (n, err) = s.src.read(s.src_buf[i..<BUF_LEN])
            s.src_pos = 0
            s.src_end = i + n
            s.src_buf[s.src_end] = utf8::RUNE_SELF
            if err != nil {
                if err != io::eof {
                    s.error_inner(err.error())
                }
                if s.src_end == 0 {
                    if s.last_char_len > 0 {
                        s.column += 1
                    }
                    s.last_char_len = 0
                    return EOF
                }
                break
            }
        }
        ch = s.src_buf[s.src_pos] as character
        if ch >= utf8::RUNE_SELF {
            (ch, width) = utf8::decode_rune(s.src_buf[s.src_pos..<s.src_end])
            if ch == utf8::RUNE_ERROR and width == 1 {
                s.src_pos += width
                s.last_char_len = width
                s.column += 1
                s.error_inner("invalid UTF-8 encoding")
                return ch
            }
        }
    }
    s.src_pos += width
    s.last_char_len = width
    s.column += 1
    when ch is {
        0 => {
            s.error_inner("invalid character NUL")
        }
        '\n' => {
            s.line += 1
            s.last_line_len = s.column
            s.column = 0
        }
    }
    return ch
}

// Scanner.next reads and returns the next Unicode character.
// It returns `EOF` at the end of the source. It reports
// a read error by calling s.Error, if not nil; otherwise
// it prints an error message to `os::stderr`. Next does not
// update the `Scanner.position` field; use [Scanner.Pos]() to
// get the current position.
export function (mutable s: &Scanner).next() -> character {
    s.tok_pos = -1
    s.position.line = 0
    let ch = s.peek()
    if ch != EOF {
        s.ch = s.next_inner()
    }
    return ch
}

// Scanner.peek returns the next Unicode character in the source without advancing
// the scanner. It returns `EOF` if the scanner's position is at the last
// character of the source.
export function (mutable s: &Scanner).peek() -> character {
    if s.ch == -2 {
        s.ch = s.next_inner()
        if s.ch == '\uFEFF' {
            s.ch = s.next_inner()
        }
    }
    return s.ch
}

function (mutable s: &Scanner).error_inner(msg: string) {
    s.tok_end = s.src_pos - s.last_char_len
    s.error_count += 1
    if s.error != nil {
        s.error(s, msg)
        return
    }
    let mutable pos = s.position
    if not pos.is_valid() {
        pos = s.pos()
    }
    fmt::fprintf(os::stderr, "%s: %s\n", pos, msg)
}

function (mutable s: &Scanner).errorf(format: string, args: [any]...) {
    s.error_inner(fmt::sprintf(format, args...))
}

function (s: &Scanner).is_ident_rune_inner(ch: character, i: integer) -> boolean {
    if s.is_ident_rune != nil {
        return ch != EOF and s.is_ident_rune(ch, i)
    }
    return ch == '_' or unicode::is_letter(ch) or (unicode::is_digit(ch) and i > 0)
}

function (mutable s: &Scanner).scan_identifier() -> character {
    let mutable ch = s.next_inner()
    {
        let mutable i = 1
        while s.is_ident_rune_inner(ch, i) {
            ch = s.next_inner()
            i += 1
        }
    }
    return ch
}

function lower(ch: character) -> character {
    return ('a' - 'A') | ch
}

function is_decimal(ch: character) -> boolean {
    return '0' <= ch and ch <= '9'
}

function is_hex(ch: character) -> boolean {
    return ('0' <= ch and ch <= '9') or ('a' <= lower(ch) and lower(ch) <= 'f')
}

// Scanner.digits accepts the sequence { digit | '_' } starting with ch0.
// If base <= 10, digits accepts any decimal digit but records
// the first invalid digit >= base in *invalid if *invalid == 0.
// digits returns the first character that is not part of the sequence
// anymore, and a bitset describing whether the sequence contained
// digits (bit 0 is set), or separators '_' (bit 1 is set).
function (mutable s: &Scanner).digits(ch0: character, base: integer, mutable invalid: &character) -> (character, integer) {
    let mutable ch: character = '\0'
    let mutable digsep: integer = 0
    ch = ch0
    if base <= 10 {
        let max = ('0' + base) as character
        while is_decimal(ch) or ch == '_' {
            let mutable ds = 1
            if ch == '_' {
                ds = 2
            } else if ch >= max and *invalid == 0 {
                *invalid = ch
            }
            digsep |= ds
            ch = s.next_inner()
        }
    } else {
        while is_hex(ch) or ch == '_' {
            let mutable ds = 1
            if ch == '_' {
                ds = 2
            }
            digsep |= ds
            ch = s.next_inner()
        }
    }
    return (ch, digsep)
}

function (mutable s: &Scanner).scan_number(mutable ch: character, mutable seen_dot: boolean) -> (character, character) {
    let mutable base = 10
    let mutable prefix = 0 as character
    let mutable digsep = 0
    let mutable invalid = 0 as character
    let mutable tok: character = '\0'
    let mutable ds: integer = 0
    if not seen_dot {
        tok = INT
        if ch == '0' {
            ch = s.next_inner()
            when lower(ch) is {
                'x' => {
                    ch = s.next_inner()
                    (base, prefix) = (16, 'x')
                }
                'o' => {
                    ch = s.next_inner()
                    (base, prefix) = (8, 'o')
                }
                'b' => {
                    ch = s.next_inner()
                    (base, prefix) = (2, 'b')
                }
                _ => {
                    (base, prefix) = (8, '0')
                    digsep = 1
                }
            }
        }
        (ch, ds) = s.digits(ch, base, &invalid)
        digsep |= ds
        if ch == '.' and s.mode & SCAN_FLOATS != 0 {
            ch = s.next_inner()
            seen_dot = true
        }
    }
    if seen_dot {
        tok = FLOAT
        if prefix == 'o' or prefix == 'b' {
            s.error_inner("invalid radix point in " + litname(prefix))
        }
        (ch, ds) = s.digits(ch, base, &invalid)
        digsep |= ds
    }
    if digsep & 1 == 0 {
        s.error_inner(litname(prefix) + " has no digits")
    }
    {
        let e = lower(ch)
        if (e == 'e' or e == 'p') and s.mode & SCAN_FLOATS != 0 {
            when {
                e == 'e' and prefix != 0 and prefix != '0' => {
                    s.errorf("%q exponent requires decimal mantissa", ch)
                }
                e == 'p' and prefix != 'x' => {
                    s.errorf("%q exponent requires hexadecimal mantissa", ch)
                }
            }
            ch = s.next_inner()
            tok = FLOAT
            if ch == '+' or ch == '-' {
                ch = s.next_inner()
            }
            (ch, ds) = s.digits(ch, 10, nil)
            digsep |= ds
            if ds & 1 == 0 {
                s.error_inner("exponent has no digits")
            }
        } else if prefix == 'x' and tok == FLOAT {
            s.error_inner("hexadecimal mantissa requires a 'p' exponent")
        }
    }
    if tok == INT and invalid != 0 {
        s.errorf("invalid digit %q in %s", invalid, litname(prefix))
    }
    if digsep & 2 != 0 {
        s.tok_end = s.src_pos - s.last_char_len
        {
            let i = invalid_sep(s.token_text())
            if i >= 0 {
                s.error_inner("'_' must separate successive digits")
            }
        }
    }
    return (tok, ch)
}

function litname(prefix: character) -> string {
    when prefix is {
        'x' => {
            return "hexadecimal literal"
        }
        'o' | '0' => {
            return "octal literal"
        }
        'b' => {
            return "binary literal"
        }
        _ => {
            return "decimal literal"
        }
    }
}

// invalid_sep returns the index of the first invalid separator in x, or -1.
function invalid_sep(x: string) -> integer {
    let mutable x1 = ' '
    let mutable d = '.'
    let mutable i = 0
    if x.length() >= 2 and x[0] == '0' {
        x1 = lower(x[1] as character)
        if x1 == 'x' or x1 == 'o' or x1 == 'b' {
            d = '0'
            i = 2
        }
    }
    while i < x.length() {
        let p = d
        d = x[i] as character
        when {
            d == '_' => {
                if p != '0' {
                    return i
                }
            }
            is_decimal(d) or (x1 == 'x' and is_hex(d)) => {
                d = '0'
            }
            _ => {
                if p == '_' {
                    return i - 1
                }
                d = '.'
            }
        }
        i += 1
    }
    if d == '_' {
        return x.length() - 1
    }
    return -1
}

function digit_val(ch: character) -> integer {
    when {
        '0' <= ch and ch <= '9' => {
            return (ch - '0') as integer
        }
        'a' <= lower(ch) and lower(ch) <= 'f' => {
            return (lower(ch) - 'a' + 10) as integer
        }
    }
    return 16
}

function (mutable s: &Scanner).scan_digits(mutable ch: character, base: integer, mutable n: integer) -> character {
    while n > 0 and digit_val(ch) < base {
        ch = s.next_inner()
        n -= 1
    }
    if n > 0 {
        s.error_inner("invalid char escape")
    }
    return ch
}

function (mutable s: &Scanner).scan_escape(quote: character) -> character {
    let mutable ch = s.next_inner()
    when ch is {
        'a' | 'b' | 'f' | 'n' | 'r' | 't' | 'v' | '\\' | quote => {
            ch = s.next_inner()
        }
        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
            ch = s.scan_digits(ch, 8, 3)
        }
        'x' => {
            ch = s.scan_digits(s.next_inner(), 16, 2)
        }
        'u' => {
            ch = s.scan_digits(s.next_inner(), 16, 4)
        }
        'U' => {
            ch = s.scan_digits(s.next_inner(), 16, 8)
        }
        _ => {
            s.error_inner("invalid char escape")
        }
    }
    return ch
}

function (mutable s: &Scanner).scan_string(quote: character) -> integer {
    let mutable n: integer = 0
    let mutable ch = s.next_inner()
    while ch != quote {
        if ch == '\n' or ch < 0 {
            s.error_inner("literal not terminated")
            return n
        }
        if ch == '\\' {
            ch = s.scan_escape(quote)
        } else {
            ch = s.next_inner()
        }
        n += 1
    }
    return n
}

function (mutable s: &Scanner).scan_raw_string() {
    let mutable ch = s.next_inner()
    while ch != '`' {
        if ch < 0 {
            s.error_inner("literal not terminated")
            return
        }
        ch = s.next_inner()
    }
}

function (mutable s: &Scanner).scan_char() {
    if s.scan_string('\'') != 1 {
        s.error_inner("invalid char literal")
    }
}

function (mutable s: &Scanner).scan_comment(mutable ch: character) -> character {
    if ch == '/' {
        ch = s.next_inner()
        while ch != '\n' and ch >= 0 {
            ch = s.next_inner()
        }
        return ch
    }
    ch = s.next_inner()
    loop {
        if ch < 0 {
            s.error_inner("comment not terminated")
            break
        }
        let ch0 = ch
        ch = s.next_inner()
        if ch0 == '*' and ch == '/' {
            ch = s.next_inner()
            break
        }
    }
    return ch
}

// Scanner.scan reads the next token or Unicode character from source and returns it.
// It only recognizes tokens t for which the respective `Scanner.mode` bit (1<<-t) is set.
// It returns `EOF` at the end of the source. It reports scanner errors (read and
// token errors) by calling s.Error, if not nil; otherwise it prints an error
// message to `os::stderr`.
export function (mutable s: &Scanner).scan() -> character {
    let mutable ch = s.peek()
    s.tok_pos = -1
    s.position.line = 0
    label 'redo:
    while s.whitespace & (1 << (ch as uint)) != 0 {
        ch = s.next_inner()
    }
    s.tok_buf.reset()
    s.tok_pos = s.src_pos - s.last_char_len
    s.position.offset = s.src_buf_offset + s.tok_pos
    if s.column > 0 {
        s.position.line = s.line
        s.position.column = s.column
    } else {
        s.position.line = s.line - 1
        s.position.column = s.last_line_len
    }
    let mutable tok = ch
    when {
        s.is_ident_rune_inner(ch, 0) => {
            if s.mode & SCAN_IDENTS != 0 {
                tok = IDENT
                ch = s.scan_identifier()
            } else {
                ch = s.next_inner()
            }
        }
        is_decimal(ch) => {
            if s.mode & (SCAN_INTS | SCAN_FLOATS) != 0 {
                (tok, ch) = s.scan_number(ch, false)
            } else {
                ch = s.next_inner()
            }
        }
        _ => {
            when ch is {
                EOF => {
                    break
                }
                '"' => {
                    if s.mode & SCAN_STRINGS != 0 {
                        s.scan_string('"')
                        tok = STRING
                    }
                    ch = s.next_inner()
                }
                '\'' => {
                    if s.mode & SCAN_CHARS != 0 {
                        s.scan_char()
                        tok = CHAR
                    }
                    ch = s.next_inner()
                }
                '.' => {
                    ch = s.next_inner()
                    if is_decimal(ch) and s.mode & SCAN_FLOATS != 0 {
                        (tok, ch) = s.scan_number(ch, true)
                    }
                }
                '/' => {
                    ch = s.next_inner()
                    if (ch == '/' or ch == '*') and s.mode & SCAN_COMMENTS != 0 {
                        if s.mode & SKIP_COMMENTS != 0 {
                            s.tok_pos = -1
                            ch = s.scan_comment(ch)
                            jump 'redo
                        }
                        ch = s.scan_comment(ch)
                        tok = COMMENT
                    }
                }
                '`' => {
                    if s.mode & SCAN_RAW_STRINGS != 0 {
                        s.scan_raw_string()
                        tok = RAW_STRING
                    }
                    ch = s.next_inner()
                }
                _ => {
                    ch = s.next_inner()
                }
            }
        }
    }
    s.tok_end = s.src_pos - s.last_char_len
    s.ch = ch
    return tok
}

// Scanner.pos returns the position of the character immediately after
// the character or token returned by the last call to `Scanner.next` or `Scanner.scan`.
// Use the `Scanner.position` field for the start position of the most
// recently scanned token.
export function (s: &Scanner).pos() -> Position {
    let mutable pos = Position {}
    pos.filename = s.position.filename
    pos.offset = s.src_buf_offset + s.src_pos - s.last_char_len
    when {
        s.column > 0 => {
            pos.line = s.line
            pos.column = s.column
        }
        s.last_line_len > 0 => {
            pos.line = s.line - 1
            pos.column = s.last_line_len
        }
        _ => {
            pos.line = 1
            pos.column = 1
        }
    }
    return pos
}

// Scanner.token_text returns the string corresponding to the most recently scanned token.
// Valid after calling `Scanner.scan` and in calls of `Scanner.error`.
export function (mutable s: &Scanner).token_text() -> string {
    if s.tok_pos < 0 {
        return ""
    }
    if s.tok_end < s.tok_pos {
        s.tok_end = s.tok_pos
    }
    if s.tok_buf.len() == 0 {
        return s.src_buf[s.tok_pos..<s.tok_end] as string
    }
    s.tok_buf.write(s.src_buf[s.tok_pos..<s.tok_end])
    s.tok_pos = s.tok_end
    return s.tok_buf.string()
}
