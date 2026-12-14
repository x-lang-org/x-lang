// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package scanner implements a scanner for Go source text.
// It takes a []byte as source which can then be tokenized
// through repeated calls to the Scan method.

// Translated from go1.27.5 src/go/scanner/scanner.go
module scanner

import bytes
import fmt
import go.token
import path.filepath
import strconv
import unicode
import unicode.utf8

// An ErrorHandler may be provided to `Scanner.init`. If a syntax error is
// encountered and a handler was installed, the handler is called with a
// position and an error message. The position points to the beginning of
// the offending token.
export type ErrorHandler = (token::Position, string) -> unit

// A Scanner holds the scanner's internal state while processing
// a given text. It can be allocated as part of another data
// structure but must be initialized via `Scanner.init` before use.
export struct Scanner {
    file: &token::File,
    dir: string,
    src: [byte],
    err: ErrorHandler,
    mode: Mode,
    ch: character,
    offset: integer,
    rd_offset: integer,
    line_offset: integer,
    insert_semi: boolean,
    nl_pos: token::Pos,
    end_pos_valid: boolean,
    end_pos: token::Pos,
    export error_count: integer,
}

const BOM = 0xFEFF

const EOF = -1

// Read the next Unicode char into s.ch.
// s.ch < 0 means end-of-file.
// For optimization, there is some overlap between this method and
// s.scanIdentifier.
function (mutable s: &Scanner).next() {
    if s.rd_offset < s.src.length() {
        s.offset = s.rd_offset
        if s.ch == '\n' {
            s.line_offset = s.offset
            s.file.add_line(s.offset)
        }
        let mutable r = s.src[s.rd_offset] as character
        let mutable w = 1
        when {
            r == 0 => {
                s.error(s.offset, "illegal character NUL")
            }
            r >= utf8::RUNE_SELF => {
                (r, w) = utf8::decode_rune(s.src[s.rd_offset..])
                if r == utf8::RUNE_ERROR and w == 1 {
                    let in = s.src[s.rd_offset..]
                    if s.offset == 0 and in.length() >= 2 and ((in[0] == 0xFF and in[1] == 0xFE) or (in[0] == 0xFE and in[1] == 0xFF)) {
                        s.error(s.offset, "illegal UTF-8 encoding (got UTF-16)")
                        s.rd_offset += in.length()
                    } else {
                        s.error(s.offset, "illegal UTF-8 encoding")
                    }
                } else if r == BOM and s.offset > 0 {
                    s.error(s.offset, "illegal byte order mark")
                }
            }
        }
        s.rd_offset += w
        s.ch = r
    } else {
        s.offset = s.src.length()
        if s.ch == '\n' {
            s.line_offset = s.offset
            s.file.add_line(s.offset)
        }
        s.ch = EOF
    }
}

// Scanner.peek returns the byte following the most recently read character without
// advancing the scanner. If the scanner is at EOF, peek returns 0.
function (s: &Scanner).peek() -> byte {
    if s.rd_offset < s.src.length() {
        return s.src[s.rd_offset]
    }
    return 0
}

// A Mode value is a set of flags (or 0).
// They control scanner behavior.
export type Mode = uint

export const SCAN_COMMENTS: Mode = 1

const DONT_INSERT_SEMIS: Mode = 2

// Scanner.init prepares the scanner s to tokenize the text src by setting the
// scanner at the beginning of src. The scanner uses the file set file
// for position information and it adds line information for each line.
// It is ok to re-use the same file when re-scanning the same file as
//line information which is already present is ignored. Init causes a
// panic if the file size does not match the src size.
// Calls to `Scanner.scan` will invoke the error handler err if they encounter a
// syntax error and err is not nil. Also, for each error encountered,
// the `Scanner` field ErrorCount is incremented by one. The mode parameter
// determines how comments are handled.
// Note that Init may call err if there is an error in the first character
// of the file.
export function (mutable s: &Scanner).init(mutable file: &token::File, src: [byte], err: ErrorHandler, mode: Mode) {
    if file.size() != src.length() {
        panic(fmt::sprintf("file size (%d) does not match src len (%d)", file.size(), src.length()))
    }
    let (dir, _) = filepath::split(file.name())
    *s = Scanner { file: file, dir: dir, src: src, err: err, mode: mode, ch: ' ', end_pos_valid: true, end_pos: token::NO_POS }
    s.next()
    if s.ch == BOM {
        s.next()
    }
}

function (mutable s: &Scanner).error(offs: integer, msg: string) {
    if s.err != nil {
        s.err(s.file.position(s.file.pos(offs)), msg)
    }
    s.error_count += 1
}

function (mutable s: &Scanner).errorf(offs: integer, format: string, args: [any]...) {
    s.error(offs, fmt::sprintf(format, args...))
}

// Scanner.scan_comment returns the text of the comment and (if nonzero)
// the offset of the first newline within it, which implies a
// /*...*/ comment.
function (mutable s: &Scanner).scan_comment() -> (string, integer) {
    let offs = s.offset - 1
    let mutable next = -1
    let mutable num_cr = 0
    let mutable nl_offset = 0
    if s.ch == '/' {
        s.next()
        while s.ch != '\n' and s.ch >= 0 {
            if s.ch == '\r' {
                num_cr += 1
            }
            s.next()
        }
        next = s.offset
        if s.ch == '\n' {
            next += 1
        }
        jump 'exit
    }
    s.next()
    while s.ch >= 0 {
        let ch = s.ch
        if ch == '\r' {
            num_cr += 1
        } else if ch == '\n' and nl_offset == 0 {
            nl_offset = s.offset
        }
        s.next()
        if ch == '*' and s.ch == '/' {
            s.next()
            next = s.offset
            jump 'exit
        }
    }
    s.error(offs, "comment not terminated")
    label 'exit:
    let mutable lit = s.src[offs..<s.offset]
    if num_cr > 0 and lit.length() >= 2 and lit[1] == '/' and lit[lit.length() - 1] == '\r' {
        lit = lit[..<lit.length() - 1]
        num_cr -= 1
    }
    if next >= 0 and (lit[1] == '*' or offs == s.line_offset) and bytes::has_prefix(lit[2..], prefix) {
        s.update_line_info(next, offs, lit)
    }
    if num_cr > 0 {
        lit = strip_cr(lit, lit[1] == '*')
    }
    return (lit as string, nl_offset)
}

let prefix = "line " as [byte]

// Scanner.update_line_info parses the incoming comment text at offset offs
// as a line directive. If successful, it updates the line info table
// for the position next per the line directive.
function (mutable s: &Scanner).update_line_info(next: integer, mutable offs: integer, mutable text: [byte]) {
    if text[1] == '*' {
        text = text[..<text.length() - 2]
    }
    text = text[7..]
    offs += 7
    let (mutable i, n, ok) = trailing_digits(text)
    if i == 0 {
        return
    }
    if not ok {
        s.error(offs + i, "invalid line number: " + (text[i..] as string))
        return
    }
    // Put a cap on the maximum size of line and column numbers.
    // 30 bits allows for some additional space before wrapping an int32.
    // Keep this consistent with cmd/compile/internal/syntax.PosMax.
    const MAX_LINE_COL = 1 << 30
    let mutable line: integer = 0
    let mutable col: integer = 0
    let (mutable i2, n2, ok2) = trailing_digits(text[..<i - 1])
    if ok2 {
        (i, i2) = (i2, i)
        (line, col) = (n2, n)
        if col == 0 or col > MAX_LINE_COL {
            s.error(offs + i2, "invalid column number: " + (text[i2..] as string))
            return
        }
        text = text[..<i2 - 1]
    } else {
        line = n
    }
    if line == 0 or line > MAX_LINE_COL {
        s.error(offs + i, "invalid line number: " + (text[i..] as string))
        return
    }
    let mutable filename = text[..<i - 1] as string
    if filename == "" and ok2 {
        filename = s.file.position(s.file.pos(offs)).filename
    } else if filename != "" {
        filename = filepath::clean(filename)
        if not filepath::is_abs(filename) {
            filename = filepath::join(s.dir, filename)
        }
    }
    s.file.add_line_column_info(next, filename, line, col)
}

function trailing_digits(text: [byte]) -> (integer, integer, boolean) {
    let i = bytes::last_index_byte(text, ':')
    if i < 0 {
        return (0, 0, false)
    }
    let (n, err) = strconv::parse_uint(text[i + 1..] as string, 10, 0)
    return (i + 1, n as integer, err == nil)
}

function is_letter(ch: character) -> boolean {
    return ('a' <= lower(ch) and lower(ch) <= 'z') or ch == '_' or (ch >= utf8::RUNE_SELF and unicode::is_letter(ch))
}

function is_digit(ch: character) -> boolean {
    return is_decimal(ch) or (ch >= utf8::RUNE_SELF and unicode::is_digit(ch))
}

// Scanner.scan_identifier reads the string of valid identifier characters at s.offset.
// It must only be called when s.ch is known to be a valid letter.
// Be careful when making changes to this function: it is optimized and affects
// scanning performance significantly.
function (mutable s: &Scanner).scan_identifier() -> string {
    let offs = s.offset
    for (rd_offset, b) in s.src[s.rd_offset..] {
        if ('a' <= b and b <= 'z') or ('A' <= b and b <= 'Z') or b == '_' or ('0' <= b and b <= '9') {
            continue
        }
        s.rd_offset += rd_offset
        if 0 < b and b < utf8::RUNE_SELF {
            s.ch = b as character
            s.offset = s.rd_offset
            s.rd_offset += 1
            jump 'exit
        }
        s.next()
        while is_letter(s.ch) or is_digit(s.ch) {
            s.next()
        }
        jump 'exit
    }
    s.offset = s.src.length()
    s.rd_offset = s.src.length()
    s.ch = EOF
    label 'exit:
    return s.src[offs..<s.offset] as string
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

function lower(ch: character) -> character {
    return ('a' - 'A') | ch
}

function is_decimal(ch: character) -> boolean {
    return '0' <= ch and ch <= '9'
}

function is_hex(ch: character) -> boolean {
    return ('0' <= ch and ch <= '9') or ('a' <= lower(ch) and lower(ch) <= 'f')
}

// Scanner.digits accepts the sequence { digit | '_' }.
// If base <= 10, digits accepts any decimal digit but records
// the offset (relative to the source start) of a digit >= base
// in *invalid, if *invalid < 0.
// digits returns a bitset describing whether the sequence contained
// digits (bit 0 is set), or separators '_' (bit 1 is set).
function (mutable s: &Scanner).digits(base: integer, mutable invalid: &integer) -> integer {
    let mutable digsep: integer = 0
    if base <= 10 {
        let max = ('0' + base) as character
        while is_decimal(s.ch) or s.ch == '_' {
            let mutable ds = 1
            if s.ch == '_' {
                ds = 2
            } else if s.ch >= max and *invalid < 0 {
                *invalid = s.offset
            }
            digsep |= ds
            s.next()
        }
    } else {
        while is_hex(s.ch) or s.ch == '_' {
            let mutable ds = 1
            if s.ch == '_' {
                ds = 2
            }
            digsep |= ds
            s.next()
        }
    }
    return digsep
}

function (mutable s: &Scanner).scan_number() -> (token::Token, string) {
    let offs = s.offset
    let mutable tok = token::ILLEGAL
    let mutable base = 10
    let mutable prefix = 0 as character
    let mutable digsep = 0
    let mutable invalid = -1
    if s.ch != '.' {
        tok = token::INT
        if s.ch == '0' {
            s.next()
            when lower(s.ch) is {
                'x' => {
                    s.next()
                    (base, prefix) = (16, 'x')
                }
                'o' => {
                    s.next()
                    (base, prefix) = (8, 'o')
                }
                'b' => {
                    s.next()
                    (base, prefix) = (2, 'b')
                }
                _ => {
                    (base, prefix) = (8, '0')
                    digsep = 1
                }
            }
        }
        digsep |= s.digits(base, &invalid)
    }
    if s.ch == '.' {
        tok = token::FLOAT
        if prefix == 'o' or prefix == 'b' {
            s.error(s.offset, "invalid radix point in " + litname(prefix))
        }
        s.next()
        digsep |= s.digits(base, &invalid)
    }
    if digsep & 1 == 0 {
        s.error(s.offset, litname(prefix) + " has no digits")
    }
    {
        let e = lower(s.ch)
        if e == 'e' or e == 'p' {
            when {
                e == 'e' and prefix != 0 and prefix != '0' => {
                    s.errorf(s.offset, "%q exponent requires decimal mantissa", s.ch)
                }
                e == 'p' and prefix != 'x' => {
                    s.errorf(s.offset, "%q exponent requires hexadecimal mantissa", s.ch)
                }
            }
            s.next()
            tok = token::FLOAT
            if s.ch == '+' or s.ch == '-' {
                s.next()
            }
            let ds = s.digits(10, nil)
            digsep |= ds
            if ds & 1 == 0 {
                s.error(s.offset, "exponent has no digits")
            }
        } else if prefix == 'x' and tok == token::FLOAT {
            s.error(s.offset, "hexadecimal mantissa requires a 'p' exponent")
        }
    }
    if s.ch == 'i' {
        tok = token::IMAG
        s.next()
    }
    let lit = s.src[offs..<s.offset] as string
    if tok == token::INT and invalid >= 0 {
        s.errorf(invalid, "invalid digit %q in %s", lit[invalid - offs], litname(prefix))
    }
    if digsep & 2 != 0 {
        {
            let i = invalid_sep(lit)
            if i >= 0 {
                s.error(offs + i, "'_' must separate successive digits")
            }
        }
    }
    return (tok, lit)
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
    }
    return "decimal literal"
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

// Scanner.scan_escape parses an escape sequence where character is the accepted
// escaped quote. In case of a syntax error, it stops at the offending
// character (without consuming it) and returns false. Otherwise
// it returns true.
function (mutable s: &Scanner).scan_escape(quote: character) -> boolean {
    let offs = s.offset
    let mutable n: integer = 0
    let mutable base: uint32 = 0
    let mutable max: uint32 = 0
    when s.ch is {
        'a' | 'b' | 'f' | 'n' | 'r' | 't' | 'v' | '\\' | quote => {
            s.next()
            return true
        }
        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
            (n, base, max) = (3, 8, 255)
        }
        'x' => {
            s.next()
            (n, base, max) = (2, 16, 255)
        }
        'u' => {
            s.next()
            (n, base, max) = (4, 16, unicode::MAX_RUNE)
        }
        'U' => {
            s.next()
            (n, base, max) = (8, 16, unicode::MAX_RUNE)
        }
        _ => {
            let mutable msg = "unknown escape sequence"
            if s.ch < 0 {
                msg = "escape sequence not terminated"
            }
            s.error(offs, msg)
            return false
        }
    }
    let mutable x: uint32 = 0
    while n > 0 {
        let d = digit_val(s.ch) as uint32
        if d >= base {
            let mutable msg = fmt::sprintf("illegal character %#U in escape sequence", s.ch)
            if s.ch < 0 {
                msg = "escape sequence not terminated"
            }
            s.error(s.offset, msg)
            return false
        }
        x = x * base + d
        s.next()
        n -= 1
    }
    if x > max or (0xD800 <= x and x < 0xE000) {
        s.error(offs, "escape sequence is invalid Unicode code point")
        return false
    }
    return true
}

function (mutable s: &Scanner).scan_rune() -> string {
    let offs = s.offset - 1
    let mutable valid = true
    let mutable n = 0
    loop {
        let ch = s.ch
        if ch == '\n' or ch < 0 {
            if valid {
                s.error(offs, "rune literal not terminated")
                valid = false
            }
            break
        }
        s.next()
        if ch == '\'' {
            break
        }
        n += 1
        if ch == '\\' {
            if not s.scan_escape('\'') {
                valid = false
            }
        }
    }
    if valid and n != 1 {
        s.error(offs, "illegal rune literal")
    }
    return s.src[offs..<s.offset] as string
}

function (mutable s: &Scanner).scan_string() -> string {
    let offs = s.offset - 1
    loop {
        let ch = s.ch
        if ch == '\n' or ch < 0 {
            s.error(offs, "string literal not terminated")
            break
        }
        s.next()
        if ch == '"' {
            break
        }
        if ch == '\\' {
            s.scan_escape('"')
        }
    }
    return s.src[offs..<s.offset] as string
}

function strip_cr(b: [byte], comment: boolean) -> [byte] {
    let mutable c = ([byte])::with_length(b.length())
    let mutable i = 0
    for (j, ch) in b {
        if ch != '\r' or (comment and i > "/*".length() and c[i - 1] == '*' and j + 1 < b.length() and b[j + 1] == '/') {
            c[i] = ch
            i += 1
        }
    }
    return c[..<i]
}

function (mutable s: &Scanner).scan_raw_string() -> string {
    let offs = s.offset - 1
    let mutable has_cr = false
    loop {
        let ch = s.ch
        if ch < 0 {
            s.error(offs, "raw string literal not terminated")
            break
        }
        s.next()
        if ch == '`' {
            break
        }
        if ch == '\r' {
            has_cr = true
        }
    }
    let mutable lit = s.src[offs..<s.offset]
    if has_cr {
        lit = strip_cr(lit, false)
    }
    return lit as string
}

function (mutable s: &Scanner).skip_whitespace() {
    while s.ch == ' ' or s.ch == '\t' or (s.ch == '\n' and not s.insert_semi) or s.ch == '\r' {
        s.next()
    }
}

function (mutable s: &Scanner).switch2(tok0: token::Token, tok1: token::Token) -> token::Token {
    if s.ch == '=' {
        s.next()
        return tok1
    }
    return tok0
}

function (mutable s: &Scanner).switch3(tok0: token::Token, tok1: token::Token, ch2: character, tok2: token::Token) -> token::Token {
    if s.ch == '=' {
        s.next()
        return tok1
    }
    if s.ch == ch2 {
        s.next()
        return tok2
    }
    return tok0
}

function (mutable s: &Scanner).switch4(tok0: token::Token, tok1: token::Token, ch2: character, tok2: token::Token, tok3: token::Token) -> token::Token {
    if s.ch == '=' {
        s.next()
        return tok1
    }
    if s.ch == ch2 {
        s.next()
        if s.ch == '=' {
            s.next()
            return tok3
        }
        return tok2
    }
    return tok0
}

// Scanner.end returns the position immediately after the last scanned token.
// If `Scanner.scan` has not been called yet, End returns `token::NO_POS`.
export function (mutable s: &Scanner).end() -> token::Pos {
    if s.end_pos_valid {
        return s.end_pos
    }
    return s.file.pos(s.offset)
}

// Scanner.scan scans the next token and returns the token position, the token,
// and its literal string if applicable. The source end is indicated by
// `token::EOF`.
// If the returned token is a literal (`token::IDENT`, `token::INT`, `token::FLOAT`,
// `token::IMAG`, `token::CHAR`, `token::STRING`) or `token::COMMENT`, the literal string
// has the corresponding value.
// If the returned token is a keyword, the literal string is the keyword.
// If the returned token is `token::SEMICOLON`, the corresponding
// literal string is ";" if the semicolon was present in the source,
// and "\n" if the semicolon was inserted because of a newline or
// at EOF. If the newline is within a /*...*/ comment, the SEMICOLON token
// is synthesized immediately after the COMMENT token; its position is that
// of the actual newline within the comment.
// If the returned token is `token::ILLEGAL`, the literal string is the
// offending character.
// In all other cases, Scan returns an empty literal string.
// For more tolerant parsing, Scan will return a valid token if
// possible even if a syntax error was encountered. Thus, even
// if the resulting token sequence contains no illegal tokens,
// a client may not assume that no error occurred. Instead it
// must check the scanner's ErrorCount or the number of calls
// of the error handler, if there was one installed.
// Scan adds line information to the file added to the file
// set with Init. Token positions are relative to that file
// and thus relative to the file set.
export function (mutable s: &Scanner).scan() -> (token::Pos, token::Token, string) {
    let mutable pos: token::Pos = 0
    let mutable tok: token::Token = 0
    let mutable lit: string = ""
    label 'scan_again:
    s.end_pos_valid = false
    if s.nl_pos.is_valid() {
        (pos, tok, lit) = (s.nl_pos, token::SEMICOLON, "\n")
        s.end_pos = pos + 1
        s.end_pos_valid = true
        s.nl_pos = token::NO_POS
        return (pos, tok, lit)
    }
    s.skip_whitespace()
    pos = s.file.pos(s.offset)
    let mutable insert_semi = false
    {
        let ch = s.ch
        when {
            is_letter(ch) => {
                lit = s.scan_identifier()
                if lit.length() > 1 {
                    tok = token::lookup(lit)
                    when tok is {
                        token::IDENT | token::BREAK | token::CONTINUE | token::FALLTHROUGH | token::RETURN => {
                            insert_semi = true
                        }
                    }
                } else {
                    insert_semi = true
                    tok = token::IDENT
                }
            }
            is_decimal(ch) or (ch == '.' and is_decimal(s.peek() as character)) => {
                insert_semi = true
                (tok, lit) = s.scan_number()
            }
            _ => {
                s.next()
                when ch is {
                    EOF => {
                        if s.insert_semi {
                            s.insert_semi = false
                            return (pos, token::SEMICOLON, "\n")
                        }
                        tok = token::EOF
                    }
                    '\n' => {
                        s.insert_semi = false
                        return (pos, token::SEMICOLON, "\n")
                    }
                    '"' => {
                        insert_semi = true
                        tok = token::STRING
                        lit = s.scan_string()
                    }
                    '\'' => {
                        insert_semi = true
                        tok = token::CHAR
                        lit = s.scan_rune()
                    }
                    '`' => {
                        insert_semi = true
                        tok = token::STRING
                        lit = s.scan_raw_string()
                    }
                    ':' => {
                        tok = s.switch2(token::COLON, token::DEFINE)
                    }
                    '.' => {
                        tok = token::PERIOD
                        if s.ch == '.' and s.peek() == '.' {
                            s.next()
                            s.next()
                            tok = token::ELLIPSIS
                        }
                    }
                    ',' => {
                        tok = token::COMMA
                    }
                    ';' => {
                        tok = token::SEMICOLON
                        lit = ";"
                    }
                    '(' => {
                        tok = token::LPAREN
                    }
                    ')' => {
                        insert_semi = true
                        tok = token::RPAREN
                    }
                    '[' => {
                        tok = token::LBRACK
                    }
                    ']' => {
                        insert_semi = true
                        tok = token::RBRACK
                    }
                    '{' => {
                        tok = token::LBRACE
                    }
                    '}' => {
                        insert_semi = true
                        tok = token::RBRACE
                    }
                    '+' => {
                        tok = s.switch3(token::ADD, token::ADD_ASSIGN, '+', token::INC)
                        if tok == token::INC {
                            insert_semi = true
                        }
                    }
                    '-' => {
                        tok = s.switch3(token::SUB, token::SUB_ASSIGN, '-', token::DEC)
                        if tok == token::DEC {
                            insert_semi = true
                        }
                    }
                    '*' => {
                        tok = s.switch2(token::MUL, token::MUL_ASSIGN)
                    }
                    '/' => {
                        if s.ch == '/' or s.ch == '*' {
                            let (comment, nl_offset) = s.scan_comment()
                            if s.insert_semi and nl_offset != 0 {
                                s.nl_pos = s.file.pos(nl_offset)
                                s.insert_semi = false
                            } else {
                                insert_semi = s.insert_semi
                            }
                            if s.mode & SCAN_COMMENTS == 0 {
                                jump 'scan_again
                            }
                            tok = token::COMMENT
                            lit = comment
                        } else {
                            tok = s.switch2(token::QUO, token::QUO_ASSIGN)
                        }
                    }
                    '%' => {
                        tok = s.switch2(token::REM, token::REM_ASSIGN)
                    }
                    '^' => {
                        tok = s.switch2(token::XOR, token::XOR_ASSIGN)
                    }
                    '<' => {
                        if s.ch == '-' {
                            s.next()
                            tok = token::ARROW
                        } else {
                            tok = s.switch4(token::LSS, token::LEQ, '<', token::SHL, token::SHL_ASSIGN)
                        }
                    }
                    '>' => {
                        tok = s.switch4(token::GTR, token::GEQ, '>', token::SHR, token::SHR_ASSIGN)
                    }
                    '=' => {
                        tok = s.switch2(token::ASSIGN, token::EQL)
                    }
                    '!' => {
                        tok = s.switch2(token::NOT, token::NEQ)
                    }
                    '&' => {
                        if s.ch == '^' {
                            s.next()
                            tok = s.switch2(token::AND_NOT, token::AND_NOT_ASSIGN)
                        } else {
                            tok = s.switch3(token::AND, token::AND_ASSIGN, '&', token::LAND)
                        }
                    }
                    '|' => {
                        tok = s.switch3(token::OR, token::OR_ASSIGN, '|', token::LOR)
                    }
                    '~' => {
                        tok = token::TILDE
                    }
                    _ => {
                        if ch != BOM {
                            if ch == '“' or ch == '”' {
                                s.errorf(s.file.offset(pos), "curly quotation mark %q (use neutral %q)", ch, '"')
                            } else {
                                s.errorf(s.file.offset(pos), "illegal character %#U", ch)
                            }
                        }
                        insert_semi = s.insert_semi
                        tok = token::ILLEGAL
                        lit = ch as string
                    }
                }
            }
        }
    }
    if s.mode & DONT_INSERT_SEMIS == 0 {
        s.insert_semi = insert_semi
    }
    return (pos, tok, lit)
}
