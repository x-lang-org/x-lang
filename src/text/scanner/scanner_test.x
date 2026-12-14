// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/text/scanner/scanner_test.go
module scanner

import bytes
import fmt
import io
import strings
import testing
import unicode.utf8

// A StringReader delivers its data one string segment at a time via Read.
export struct StringReader {
    data: [string],
    step: integer,
}

export function (mutable r: &StringReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if r.step < r.data.length() {
        let s = r.data[r.step]
        n = p.copy_from(s)
        r.step += 1
    } else {
        err = io::eof
    }
    return (n, err)
}

function read_rune_segments(mutable t: &testing::T, segments: [string]) {
    let mutable got = ""
    let want = strings::join(segments, "")
    let mutable s = (&Scanner {}).init(&StringReader { data: segments })
    loop {
        let ch = s.next()
        if ch == EOF {
            break
        }
        got += ch as string
    }
    if got != want {
        t.common.errorf("segments=%v got=%s want=%s", segments, got, want)
    }
}

let segment_list: [[string]] = [
    [], [""], ["日", "本語"], ["\u65e5", "\u672c", "\u8a9e"],
    ["\U000065e5", " ", "\U0000672c", "\U00008a9e"],
    ["\xe6", "\x97\xa5\xe6", "\x9c\xac\xe8\xaa\x9e"], ["Hello", ", ", "World", "!"],
    ["Hello", ", ", "", "World", "!"]
]

export function test_next(t: &testing::T) {
    for s in segment_list {
        read_rune_segments(t, s)
    }
}

struct Token {
    tok: character,
    text: string,
}

let f100 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"

let token_list: [Token] = [
    Token { tok: COMMENT, text: "// line comments" }, Token { tok: COMMENT, text: "//" },
    Token { tok: COMMENT, text: "////" }, Token { tok: COMMENT, text: "// comment" },
    Token { tok: COMMENT, text: "// /* comment */" },
    Token { tok: COMMENT, text: "// // comment //" },
    Token { tok: COMMENT, text: "//" + f100 },
    Token { tok: COMMENT, text: "// general comments" }, Token { tok: COMMENT, text: "/**/" },
    Token { tok: COMMENT, text: "/***/" }, Token { tok: COMMENT, text: "/* comment */" },
    Token { tok: COMMENT, text: "/* // comment */" },
    Token { tok: COMMENT, text: "/* /* comment */" },
    Token { tok: COMMENT, text: "/*\n comment\n*/" },
    Token { tok: COMMENT, text: "/*" + f100 + "*/" },
    Token { tok: COMMENT, text: "// identifiers" }, Token { tok: IDENT, text: "a" },
    Token { tok: IDENT, text: "a0" }, Token { tok: IDENT, text: "foobar" },
    Token { tok: IDENT, text: "abc123" }, Token { tok: IDENT, text: "LGTM" },
    Token { tok: IDENT, text: "_" }, Token { tok: IDENT, text: "_abc123" },
    Token { tok: IDENT, text: "abc123_" }, Token { tok: IDENT, text: "_abc_123_" },
    Token { tok: IDENT, text: "_äöü" }, Token { tok: IDENT, text: "_本" },
    Token { tok: IDENT, text: "äöü" }, Token { tok: IDENT, text: "本" },
    Token { tok: IDENT, text: "a۰۱۸" }, Token { tok: IDENT, text: "foo६४" },
    Token { tok: IDENT, text: "bar９８７６" }, Token { tok: IDENT, text: f100 },
    Token { tok: COMMENT, text: "// decimal ints" }, Token { tok: INT, text: "0" },
    Token { tok: INT, text: "1" }, Token { tok: INT, text: "9" },
    Token { tok: INT, text: "42" }, Token { tok: INT, text: "1234567890" },
    Token { tok: COMMENT, text: "// octal ints" }, Token { tok: INT, text: "00" },
    Token { tok: INT, text: "01" }, Token { tok: INT, text: "07" },
    Token { tok: INT, text: "042" }, Token { tok: INT, text: "01234567" },
    Token { tok: COMMENT, text: "// hexadecimal ints" }, Token { tok: INT, text: "0x0" },
    Token { tok: INT, text: "0x1" }, Token { tok: INT, text: "0xf" },
    Token { tok: INT, text: "0x42" }, Token { tok: INT, text: "0x123456789abcDEF" },
    Token { tok: INT, text: "0x" + f100 }, Token { tok: INT, text: "0X0" },
    Token { tok: INT, text: "0X1" }, Token { tok: INT, text: "0XF" },
    Token { tok: INT, text: "0X42" }, Token { tok: INT, text: "0X123456789abcDEF" },
    Token { tok: INT, text: "0X" + f100 }, Token { tok: COMMENT, text: "// floats" },
    Token { tok: FLOAT, text: "0." }, Token { tok: FLOAT, text: "1." },
    Token { tok: FLOAT, text: "42." }, Token { tok: FLOAT, text: "01234567890." },
    Token { tok: FLOAT, text: ".0" }, Token { tok: FLOAT, text: ".1" },
    Token { tok: FLOAT, text: ".42" }, Token { tok: FLOAT, text: ".0123456789" },
    Token { tok: FLOAT, text: "0.0" }, Token { tok: FLOAT, text: "1.0" },
    Token { tok: FLOAT, text: "42.0" }, Token { tok: FLOAT, text: "01234567890.0" },
    Token { tok: FLOAT, text: "0e0" }, Token { tok: FLOAT, text: "1e0" },
    Token { tok: FLOAT, text: "42e0" }, Token { tok: FLOAT, text: "01234567890e0" },
    Token { tok: FLOAT, text: "0E0" }, Token { tok: FLOAT, text: "1E0" },
    Token { tok: FLOAT, text: "42E0" }, Token { tok: FLOAT, text: "01234567890E0" },
    Token { tok: FLOAT, text: "0e+10" }, Token { tok: FLOAT, text: "1e-10" },
    Token { tok: FLOAT, text: "42e+10" }, Token { tok: FLOAT, text: "01234567890e-10" },
    Token { tok: FLOAT, text: "0E+10" }, Token { tok: FLOAT, text: "1E-10" },
    Token { tok: FLOAT, text: "42E+10" }, Token { tok: FLOAT, text: "01234567890E-10" },
    Token { tok: COMMENT, text: "// chars" }, Token { tok: CHAR, text: "' '" },
    Token { tok: CHAR, text: "'a'" }, Token { tok: CHAR, text: "'本'" },
    Token { tok: CHAR, text: "'\\a'" }, Token { tok: CHAR, text: "'\\b'" },
    Token { tok: CHAR, text: "'\\f'" }, Token { tok: CHAR, text: "'\\n'" },
    Token { tok: CHAR, text: "'\\r'" }, Token { tok: CHAR, text: "'\\t'" },
    Token { tok: CHAR, text: "'\\v'" }, Token { tok: CHAR, text: "'\\''" },
    Token { tok: CHAR, text: "'\\000'" }, Token { tok: CHAR, text: "'\\777'" },
    Token { tok: CHAR, text: "'\\x00'" }, Token { tok: CHAR, text: "'\\xff'" },
    Token { tok: CHAR, text: "'\\u0000'" }, Token { tok: CHAR, text: "'\\ufA16'" },
    Token { tok: CHAR, text: "'\\U00000000'" }, Token { tok: CHAR, text: "'\\U0000ffAB'" },
    Token { tok: COMMENT, text: "// strings" }, Token { tok: STRING, text: "\" \"" },
    Token { tok: STRING, text: "\"a\"" }, Token { tok: STRING, text: "\"本\"" },
    Token { tok: STRING, text: "\"\\a\"" }, Token { tok: STRING, text: "\"\\b\"" },
    Token { tok: STRING, text: "\"\\f\"" }, Token { tok: STRING, text: "\"\\n\"" },
    Token { tok: STRING, text: "\"\\r\"" }, Token { tok: STRING, text: "\"\\t\"" },
    Token { tok: STRING, text: "\"\\v\"" }, Token { tok: STRING, text: "\"\\\"\"" },
    Token { tok: STRING, text: "\"\\000\"" }, Token { tok: STRING, text: "\"\\777\"" },
    Token { tok: STRING, text: "\"\\x00\"" }, Token { tok: STRING, text: "\"\\xff\"" },
    Token { tok: STRING, text: "\"\\u0000\"" }, Token { tok: STRING, text: "\"\\ufA16\"" },
    Token { tok: STRING, text: "\"\\U00000000\"" },
    Token { tok: STRING, text: "\"\\U0000ffAB\"" },
    Token { tok: STRING, text: "\"" + f100 + "\"" },
    Token { tok: COMMENT, text: "// raw strings" }, Token { tok: RAW_STRING, text: "``" },
    Token { tok: RAW_STRING, text: "`\\`" },
    Token { tok: RAW_STRING, text: "`" + "\n\n/* foobar */\n\n" + "`" },
    Token { tok: RAW_STRING, text: "`" + f100 + "`" },
    Token { tok: COMMENT, text: "// individual characters" },
    Token { tok: '\x01', text: "\x01" }, Token { tok: ' ' - 1, text: (' ' - 1) as string },
    Token { tok: '+', text: "+" }, Token { tok: '/', text: "/" },
    Token { tok: '.', text: "." }, Token { tok: '~', text: "~" }, Token { tok: '(', text: "(" }
]

function make_source(pattern: string) -> &bytes::Buffer {
    let mutable buf = bytes::Buffer {}
    for k in token_list {
        fmt::fprintf(&buf, pattern, k.text)
    }
    return &buf
}

function check_tok(mutable t: &testing::T, mutable s: &Scanner, line: integer, got: character, want: character, text: string) {
    if got != want {
        t.common.fatalf("tok = %s, want %s for %q", token_string(got), token_string(want), text)
    }
    if s.position.line != line {
        t.common.errorf("line = %d, want %d for %q", s.position.line, line, text)
    }
    let mutable stext = s.token_text()
    if stext != text {
        t.common.errorf("text = %q, want %q", stext, text)
    } else {
        stext = s.token_text()
        if stext != text {
            t.common.errorf("text = %q, want %q (idempotency check)", stext, text)
        }
    }
}

function check_tok_err(mutable t: &testing::T, mutable s: &Scanner, line: integer, want: character, text: string) {
    let prev_count = s.error_count
    check_tok(t, s, line, s.scan(), want, text)
    if s.error_count != prev_count + 1 {
        t.common.fatalf("want error for %q", text)
    }
}

function count_newlines(s: string) -> integer {
    let mutable n = 0
    for ch in s {
        if ch == '\n' {
            n += 1
        }
    }
    return n
}

function test_scan_inner(t: &testing::T, mode: uint) {
    let mutable s = (&Scanner {}).init(make_source(" \t%s\n"))
    s.mode = mode
    let mutable tok = s.scan()
    let mutable line = 1
    for k in token_list {
        if mode & SKIP_COMMENTS == 0 or k.tok != COMMENT {
            check_tok(t, s, line, tok, k.tok, k.text)
            tok = s.scan()
        }
        line += count_newlines(k.text) + 1
    }
    check_tok(t, s, line, tok, EOF, "")
}

export function test_scan(t: &testing::T) {
    test_scan_inner(t, GO_TOKENS)
    test_scan_inner(t, GO_TOKENS & ~(SKIP_COMMENTS as integer))
}

export function test_invalid_exponent(mutable t: &testing::T) {
    const SRC = "1.5e 1.5E 1e+ 1e- 1.5z"
    let mutable s = (&Scanner {}).init(strings::new_reader(SRC))
    s.error = function(mutable s: &Scanner, msg: string) {
        const WANT = "exponent has no digits"
        if msg != WANT {
            t.common.errorf("%s: got error %q; want %q", s.token_text(), msg, WANT)
        }
    }
    check_tok_err(t, s, 1, FLOAT, "1.5e")
    check_tok_err(t, s, 1, FLOAT, "1.5E")
    check_tok_err(t, s, 1, FLOAT, "1e+")
    check_tok_err(t, s, 1, FLOAT, "1e-")
    check_tok(t, s, 1, s.scan(), FLOAT, "1.5")
    check_tok(t, s, 1, s.scan(), IDENT, "z")
    check_tok(t, s, 1, s.scan(), EOF, "")
    if s.error_count != 4 {
        t.common.errorf("%d errors, want 4", s.error_count)
    }
}

export function test_position(mutable t: &testing::T) {
    let src = make_source("\t\t\t\t%s\n")
    let mutable s = (&Scanner {}).init(src)
    s.mode = GO_TOKENS & ~(SKIP_COMMENTS as integer)
    s.scan()
    let mutable pos = Position { filename: "", offset: 4, line: 1, column: 5 }
    for k in token_list {
        if s.position.offset != pos.offset {
            t.common.errorf("offset = %d, want %d for %q", s.position.offset, pos.offset, k.text)
        }
        if s.position.line != pos.line {
            t.common.errorf("line = %d, want %d for %q", s.position.line, pos.line, k.text)
        }
        if s.position.column != pos.column {
            t.common.errorf("column = %d, want %d for %q", s.position.column, pos.column, k.text)
        }
        pos.offset += 4 + k.text.length() + 1
        pos.line += count_newlines(k.text) + 1
        s.scan()
    }
    if s.error_count != 0 {
        t.common.errorf("%d errors", s.error_count)
    }
}

export function test_scan_zero_mode(mutable t: &testing::T) {
    let mutable src = make_source("%s\n")
    let str = src.string()
    let mutable s = (&Scanner {}).init(src)
    s.mode = 0
    s.whitespace = 0
    let mutable tok = s.scan()
    for (i, ch) in str {
        if tok != ch {
            t.common.fatalf("%d. tok = %s, want %s", i, token_string(tok), token_string(ch))
        }
        tok = s.scan()
    }
    if tok != EOF {
        t.common.fatalf("tok = %s, want EOF", token_string(tok))
    }
    if s.error_count != 0 {
        t.common.errorf("%d errors", s.error_count)
    }
}

function test_scan_selected_mode(mutable t: &testing::T, mode: uint, class_val: character) {
    let src = make_source("%s\n")
    let mutable s = (&Scanner {}).init(src)
    s.mode = mode
    let mutable tok = s.scan()
    while tok != EOF {
        if tok < 0 and tok != class_val {
            t.common.fatalf("tok = %s, want %s", token_string(tok), token_string(class_val))
        }
        tok = s.scan()
    }
    if s.error_count != 0 {
        t.common.errorf("%d errors", s.error_count)
    }
}

export function test_scan_selected_mask(t: &testing::T) {
    test_scan_selected_mode(t, 0, 0)
    test_scan_selected_mode(t, SCAN_IDENTS, IDENT)
    test_scan_selected_mode(t, SCAN_CHARS, CHAR)
    test_scan_selected_mode(t, SCAN_STRINGS, STRING)
    test_scan_selected_mode(t, SKIP_COMMENTS, 0)
    test_scan_selected_mode(t, SCAN_COMMENTS, COMMENT)
}

export function test_scan_custom_ident(t: &testing::T) {
    const SRC = "faab12345 a12b123 a12 3b"
    let mutable s = (&Scanner {}).init(strings::new_reader(SRC))
    s.is_ident_rune = function(ch: character, i: integer) -> boolean {
        return (i == 0 and (ch == 'a' or ch == 'b')) or (0 < i and i < 4 and '0' <= ch and ch <= '3')
    }
    check_tok(t, s, 1, s.scan(), 'f', "f")
    check_tok(t, s, 1, s.scan(), IDENT, "a")
    check_tok(t, s, 1, s.scan(), IDENT, "a")
    check_tok(t, s, 1, s.scan(), IDENT, "b123")
    check_tok(t, s, 1, s.scan(), INT, "45")
    check_tok(t, s, 1, s.scan(), IDENT, "a12")
    check_tok(t, s, 1, s.scan(), IDENT, "b123")
    check_tok(t, s, 1, s.scan(), IDENT, "a12")
    check_tok(t, s, 1, s.scan(), INT, "3")
    check_tok(t, s, 1, s.scan(), IDENT, "b")
    check_tok(t, s, 1, s.scan(), EOF, "")
}

export function test_scan_next(mutable t: &testing::T) {
    const BOM = '\uFEFF'
    let bo_ms = BOM as string
    let mutable s = (&Scanner {}).init(strings::new_reader(bo_ms + "if a == bcd /* com" + bo_ms + "ment */ {\n\ta += c\n}" + bo_ms + "// line comment ending in eof"))
    check_tok(t, s, 1, s.scan(), IDENT, "if")
    check_tok(t, s, 1, s.scan(), IDENT, "a")
    check_tok(t, s, 1, s.scan(), '=', "=")
    check_tok(t, s, 0, s.next(), '=', "")
    check_tok(t, s, 0, s.next(), ' ', "")
    check_tok(t, s, 0, s.next(), 'b', "")
    check_tok(t, s, 1, s.scan(), IDENT, "cd")
    check_tok(t, s, 1, s.scan(), '{', "{")
    check_tok(t, s, 2, s.scan(), IDENT, "a")
    check_tok(t, s, 2, s.scan(), '+', "+")
    check_tok(t, s, 0, s.next(), '=', "")
    check_tok(t, s, 2, s.scan(), IDENT, "c")
    check_tok(t, s, 3, s.scan(), '}', "}")
    check_tok(t, s, 3, s.scan(), BOM, bo_ms)
    check_tok(t, s, 3, s.scan(), -1, "")
    if s.error_count != 0 {
        t.common.errorf("%d errors", s.error_count)
    }
}

export function test_scan_whitespace(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable ws: uint64 = 0
    {
        let mutable ch = 1 as byte
        while ch < ' ' {
            buf.write_byte(ch)
            ws |= 1 << ch
            ch += 1
        }
    }
    const ORIG = 'x'
    buf.write_byte(ORIG)
    let mutable s = (&Scanner {}).init(&buf)
    s.mode = 0
    s.whitespace = ws
    let tok = s.scan()
    if tok != ORIG {
        t.common.errorf("tok = %s, want %s", token_string(tok), token_string(ORIG))
    }
}

function test_error_inner(mutable t: &testing::T, src: string, pos: string, msg: string, tok: character) {
    let mutable s = (&Scanner {}).init(strings::new_reader(src))
    let mutable error_called = false
    s.error = function(mutable s: &Scanner, m: string) {
        if not error_called {
            {
                let p = s.pos().string()
                if p != pos {
                    t.common.errorf("pos = %q, want %q for %q", p, pos, src)
                }
            }
            if m != msg {
                t.common.errorf("msg = %q, want %q for %q", m, msg, src)
            }
            error_called = true
        }
    }
    let tk = s.scan()
    if tk != tok {
        t.common.errorf("tok = %s, want %s for %q", token_string(tk), token_string(tok), src)
    }
    if not error_called {
        t.common.errorf("error handler not called for %q", src)
    }
    if s.error_count == 0 {
        t.common.errorf("count = %d, want > 0 for %q", s.error_count, src)
    }
}

export function test_error(t: &testing::T) {
    test_error_inner(t, "\x00", "<input>:1:1", "invalid character NUL", 0)
    test_error_inner(t, "\x80", "<input>:1:1", "invalid UTF-8 encoding", utf8::RUNE_ERROR)
    test_error_inner(t, "\xff", "<input>:1:1", "invalid UTF-8 encoding", utf8::RUNE_ERROR)
    test_error_inner(t, "a\x00", "<input>:1:2", "invalid character NUL", IDENT)
    test_error_inner(t, "ab\x80", "<input>:1:3", "invalid UTF-8 encoding", IDENT)
    test_error_inner(t, "abc\xff", "<input>:1:4", "invalid UTF-8 encoding", IDENT)
    test_error_inner(t, "\"a" + "\x00", "<input>:1:3", "invalid character NUL", STRING)
    test_error_inner(t, "\"ab" + "\x80", "<input>:1:4", "invalid UTF-8 encoding", STRING)
    test_error_inner(t, "\"abc" + "\xff", "<input>:1:5", "invalid UTF-8 encoding", STRING)
    test_error_inner(t, "`a" + "\x00", "<input>:1:3", "invalid character NUL", RAW_STRING)
    test_error_inner(t, "`ab" + "\x80", "<input>:1:4", "invalid UTF-8 encoding", RAW_STRING)
    test_error_inner(t, "`abc" + "\xff", "<input>:1:5", "invalid UTF-8 encoding", RAW_STRING)
    test_error_inner(t, "'\\\"'", "<input>:1:3", "invalid char escape", CHAR)
    test_error_inner(t, "\"\\'\"", "<input>:1:3", "invalid char escape", STRING)
    test_error_inner(t, "01238", "<input>:1:6", "invalid digit '8' in octal literal", INT)
    test_error_inner(t, "01238123", "<input>:1:9", "invalid digit '8' in octal literal", INT)
    test_error_inner(t, "0x", "<input>:1:3", "hexadecimal literal has no digits", INT)
    test_error_inner(t, "0xg", "<input>:1:3", "hexadecimal literal has no digits", INT)
    test_error_inner(t, "'aa'", "<input>:1:4", "invalid char literal", CHAR)
    test_error_inner(t, "1.5e", "<input>:1:5", "exponent has no digits", FLOAT)
    test_error_inner(t, "1.5E", "<input>:1:5", "exponent has no digits", FLOAT)
    test_error_inner(t, "1.5e+", "<input>:1:6", "exponent has no digits", FLOAT)
    test_error_inner(t, "1.5e-", "<input>:1:6", "exponent has no digits", FLOAT)
    test_error_inner(t, "'", "<input>:1:2", "literal not terminated", CHAR)
    test_error_inner(t, "'" + "\n", "<input>:1:2", "literal not terminated", CHAR)
    test_error_inner(t, "\"abc", "<input>:1:5", "literal not terminated", STRING)
    test_error_inner(t, "\"abc" + "\n", "<input>:1:5", "literal not terminated", STRING)
    test_error_inner(t, "`abc\n", "<input>:2:1", "literal not terminated", RAW_STRING)
    test_error_inner(t, "/*/", "<input>:1:4", "comment not terminated", EOF)
}

// An errReader returns (0, err) where err is not io.EOF.
struct ErrReader {}

export function (ErrReader).read(b: [byte]) -> (integer, Error) {
    return (0, io::err_no_progress)
}

export function test_io_error(mutable t: &testing::T) {
    let mutable s = (&Scanner {}).init(ErrReader {})
    let mutable error_called = false
    s.error = function(s: &Scanner, msg: string) {
        if not error_called {
            {
                let want = io::err_no_progress.error()
                if msg != want {
                    t.common.errorf("msg = %q, want %q", msg, want)
                }
            }
            error_called = true
        }
    }
    let tok = s.scan()
    if tok != EOF {
        t.common.errorf("tok = %s, want EOF", token_string(tok))
    }
    if not error_called {
        t.common.errorf("error handler not called")
    }
}

function check_pos(mutable t: &testing::T, got: Position, want: Position) {
    if got.offset != want.offset or got.line != want.line or got.column != want.column {
        t.common.errorf("got offset, line, column = %d, %d, %d; want %d, %d, %d", got.offset, got.line, got.column, want.offset, want.line, want.column)
    }
}

function check_next_pos(mutable t: &testing::T, mutable s: &Scanner, offset: integer, line: integer, column: integer, char: character) {
    {
        let ch = s.next()
        if ch != char {
            t.common.errorf("ch = %s, want %s", token_string(ch), token_string(char))
        }
    }
    let want = Position { offset: offset, line: line, column: column }
    check_pos(t, s.pos(), want)
}

function check_scan_pos(mutable t: &testing::T, mutable s: &Scanner, offset: integer, line: integer, column: integer, char: character) {
    let want = Position { offset: offset, line: line, column: column }
    check_pos(t, s.pos(), want)
    {
        let ch = s.scan()
        if ch != char {
            t.common.errorf("ch = %s, want %s", token_string(ch), token_string(char))
            if ch as string != s.token_text() {
                t.common.errorf("tok = %q, want %q", s.token_text(), ch as string)
            }
        }
    }
    check_pos(t, s.position, want)
}

export function test_pos(mutable t: &testing::T) {
    let mutable s = (&Scanner {}).init(strings::new_reader(""))
    check_pos(t, s.pos(), Position { offset: 0, line: 1, column: 1 })
    s.peek()
    check_pos(t, s.pos(), Position { offset: 0, line: 1, column: 1 })
    s = (&Scanner {}).init(strings::new_reader("\n"))
    check_pos(t, s.pos(), Position { offset: 0, line: 1, column: 1 })
    check_next_pos(t, s, 1, 2, 1, '\n')
    {
        let mutable i = 10
        while i > 0 {
            check_scan_pos(t, s, 1, 2, 1, EOF)
            i -= 1
        }
    }
    if s.error_count != 0 {
        t.common.errorf("%d errors", s.error_count)
    }
    s = (&Scanner {}).init(strings::new_reader("本"))
    check_pos(t, s.pos(), Position { offset: 0, line: 1, column: 1 })
    check_next_pos(t, s, 3, 1, 2, '本')
    {
        let mutable i = 10
        while i > 0 {
            check_scan_pos(t, s, 3, 1, 2, EOF)
            i -= 1
        }
    }
    if s.error_count != 0 {
        t.common.errorf("%d errors", s.error_count)
    }
    s = (&Scanner {}).init(strings::new_reader("  foo६४  \n\n本語\n"))
    check_next_pos(t, s, 1, 1, 2, ' ')
    s.peek()
    check_next_pos(t, s, 2, 1, 3, ' ')
    check_next_pos(t, s, 3, 1, 4, 'f')
    check_next_pos(t, s, 4, 1, 5, 'o')
    check_next_pos(t, s, 5, 1, 6, 'o')
    check_next_pos(t, s, 8, 1, 7, '६')
    check_next_pos(t, s, 11, 1, 8, '४')
    check_next_pos(t, s, 12, 1, 9, ' ')
    check_next_pos(t, s, 13, 1, 10, ' ')
    check_next_pos(t, s, 14, 2, 1, '\n')
    check_next_pos(t, s, 15, 3, 1, '\n')
    check_next_pos(t, s, 18, 3, 2, '本')
    check_next_pos(t, s, 21, 3, 3, '語')
    check_next_pos(t, s, 22, 4, 1, '\n')
    {
        let mutable i = 10
        while i > 0 {
            check_scan_pos(t, s, 22, 4, 1, EOF)
            i -= 1
        }
    }
    if s.error_count != 0 {
        t.common.errorf("%d errors", s.error_count)
    }
    s = (&Scanner {}).init(strings::new_reader("abc\n本語\n\nx"))
    s.mode = 0
    s.whitespace = 0
    check_scan_pos(t, s, 0, 1, 1, 'a')
    s.peek()
    check_scan_pos(t, s, 1, 1, 2, 'b')
    check_scan_pos(t, s, 2, 1, 3, 'c')
    check_scan_pos(t, s, 3, 1, 4, '\n')
    check_scan_pos(t, s, 4, 2, 1, '本')
    check_scan_pos(t, s, 7, 2, 2, '語')
    check_scan_pos(t, s, 10, 2, 3, '\n')
    check_scan_pos(t, s, 11, 3, 1, '\n')
    check_scan_pos(t, s, 12, 4, 1, 'x')
    {
        let mutable i = 10
        while i > 0 {
            check_scan_pos(t, s, 13, 4, 2, EOF)
            i -= 1
        }
    }
    if s.error_count != 0 {
        t.common.errorf("%d errors", s.error_count)
    }
}

type CountReader = integer

export function (mutable r: &CountReader).read(_: [byte]) -> (integer, Error) {
    *r += 1
    return (0, io::eof)
}

export function test_next_eof_handling(mutable t: &testing::T) {
    let mutable r: CountReader = 0
    let mutable s = (&Scanner {}).init(&r)
    let mutable tok = s.next()
    if tok != EOF {
        t.common.error("1) EOF not reported")
    }
    tok = s.peek()
    if tok != EOF {
        t.common.error("2) EOF not reported")
    }
    if r != 1 {
        t.common.errorf("scanner called Read %d times, not once", r)
    }
}

export function test_scan_eof_handling(mutable t: &testing::T) {
    let mutable r: CountReader = 0
    let mutable s = (&Scanner {}).init(&r)
    let mutable tok = s.scan()
    if tok != EOF {
        t.common.error("1) EOF not reported")
    }
    tok = s.peek()
    if tok != EOF {
        t.common.error("2) EOF not reported")
    }
    if r != 1 {
        t.common.errorf("scanner called Read %d times, not once", r)
    }
}

export function test_issue29723(mutable t: &testing::T) {
    let mutable s = (&Scanner {}).init(strings::new_reader("x \""))
    s.error = function(mutable s: &Scanner, _: string) {
        let got = s.token_text()
        const WANT = "\""
        if got != WANT {
            t.common.errorf("got %q; want %q", got, WANT)
        }
    }
    {
        let mutable r = s.scan()
        while r != EOF {
            r = s.scan()
        }
    }
}

export function test_numbers(mutable t: &testing::T) {
    for test in [struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0b0", tokens: "0b0", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0b1010", tokens: "0b1010", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0B1110", tokens: "0B1110", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0b",
        tokens: "0b",
        err: "binary literal has no digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0b0190",
        tokens: "0b0190",
        err: "invalid digit '9' in binary literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0b01a0", tokens: "0b01 a0", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0b.",
        tokens: "0b.",
        err: "invalid radix point in binary literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0b.1",
        tokens: "0b.1",
        err: "invalid radix point in binary literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0b1.0",
        tokens: "0b1.0",
        err: "invalid radix point in binary literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0b1e10",
        tokens: "0b1e10",
        err: "'e' exponent requires decimal mantissa",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0b1P-1",
        tokens: "0b1P-1",
        err: "'P' exponent requires hexadecimal mantissa",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0o0", tokens: "0o0", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0o1234", tokens: "0o1234", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0O1234", tokens: "0O1234", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0o",
        tokens: "0o",
        err: "octal literal has no digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0o8123",
        tokens: "0o8123",
        err: "invalid digit '8' in octal literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0o1293",
        tokens: "0o1293",
        err: "invalid digit '9' in octal literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0o12a3", tokens: "0o12 a3", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0o.",
        tokens: "0o.",
        err: "invalid radix point in octal literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0o.2",
        tokens: "0o.2",
        err: "invalid radix point in octal literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0o1.2",
        tokens: "0o1.2",
        err: "invalid radix point in octal literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0o1E+2",
        tokens: "0o1E+2",
        err: "'E' exponent requires decimal mantissa",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0o1p10",
        tokens: "0o1p10",
        err: "'p' exponent requires hexadecimal mantissa",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0", tokens: "0", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0123", tokens: "0123", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "08123",
        tokens: "08123",
        err: "invalid digit '8' in octal literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "01293",
        tokens: "01293",
        err: "invalid digit '9' in octal literal",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0F.", tokens: "0 F .", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0123F.", tokens: "0123 F .", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0123456x",
        tokens: "0123456 x",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "1", tokens: "1", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "1234", tokens: "1234", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "1f", tokens: "1 f", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: "0.", tokens: "0.", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: "123.", tokens: "123.", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: "0123.", tokens: "0123.", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: ".0", tokens: ".0", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: ".123", tokens: ".123", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: ".0123", tokens: ".0123", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: "0.0", tokens: "0.0", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "123.123",
        tokens: "123.123",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0123.0123",
        tokens: "0123.0123",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: "0e0", tokens: "0e0", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: "123e+0", tokens: "123e+0", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0123E-1",
        tokens: "0123E-1",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: "0.e+1", tokens: "0.e+1", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "123.E-10",
        tokens: "123.E-10",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0123.e123",
        tokens: "0123.e123",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: ".0e-1", tokens: ".0e-1", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: ".123E+10",
        tokens: ".123E+10",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: ".0123E123",
        tokens: ".0123E123",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: "0.0e1", tokens: "0.0e1", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "123.123E-10",
        tokens: "123.123E-10",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0123.0123e+456",
        tokens: "0123.0123e+456",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0e",
        tokens: "0e",
        err: "exponent has no digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0E+",
        tokens: "0E+",
        err: "exponent has no digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "1e+f",
        tokens: "1e+ f",
        err: "exponent has no digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0p0",
        tokens: "0p0",
        err: "'p' exponent requires hexadecimal mantissa",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "1.0P-1",
        tokens: "1.0P-1",
        err: "'P' exponent requires hexadecimal mantissa",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0x0", tokens: "0x0", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0x1234", tokens: "0x1234", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0xcafef00d",
        tokens: "0xcafef00d",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0XCAFEF00D",
        tokens: "0XCAFEF00D",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0x",
        tokens: "0x",
        err: "hexadecimal literal has no digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0x1g", tokens: "0x1 g", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: FLOAT, src: "0x0p0", tokens: "0x0p0", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x12efp-123",
        tokens: "0x12efp-123",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0xABCD.p+0",
        tokens: "0xABCD.p+0",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x.0189P-0",
        tokens: "0x.0189P-0",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x1.ffffp+1023",
        tokens: "0x1.ffffp+1023",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x.",
        tokens: "0x.",
        err: "hexadecimal literal has no digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x0.",
        tokens: "0x0.",
        err: "hexadecimal mantissa requires a 'p' exponent",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x.0",
        tokens: "0x.0",
        err: "hexadecimal mantissa requires a 'p' exponent",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x1.1",
        tokens: "0x1.1",
        err: "hexadecimal mantissa requires a 'p' exponent",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x1.1e0",
        tokens: "0x1.1e0",
        err: "hexadecimal mantissa requires a 'p' exponent",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x1.2gp1a",
        tokens: "0x1.2 gp1a",
        err: "hexadecimal mantissa requires a 'p' exponent",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x0p",
        tokens: "0x0p",
        err: "exponent has no digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0xeP-",
        tokens: "0xeP-",
        err: "exponent has no digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x1234PAB",
        tokens: "0x1234P AB",
        err: "exponent has no digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x1.2p1a",
        tokens: "0x1.2p1 a",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0b_1000_0001",
        tokens: "0b_1000_0001",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0o_600", tokens: "0o_600", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0_466", tokens: "0_466", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "1_000", tokens: "1_000", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "1_000.000_1",
        tokens: "1_000.000_1",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } { tok: INT, src: "0x_f00d", tokens: "0x_f00d", err: "" }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x_f00d.0p1_2",
        tokens: "0x_f00d.0p1_2",
        err: "",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0b__1000",
        tokens: "0b__1000",
        err: "'_' must separate successive digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0o60___0",
        tokens: "0o60___0",
        err: "'_' must separate successive digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0466_",
        tokens: "0466_",
        err: "'_' must separate successive digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "1_.",
        tokens: "1_.",
        err: "'_' must separate successive digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0._1",
        tokens: "0._1",
        err: "'_' must separate successive digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "2.7_e0",
        tokens: "2.7_e0",
        err: "'_' must separate successive digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: INT,
        src: "0x___0",
        tokens: "0x___0",
        err: "'_' must separate successive digits",
    }, struct { tok: int32, src: string, tokens: string, err: string } {
        tok: FLOAT,
        src: "0x1.0_p0",
        tokens: "0x1.0_p0",
        err: "'_' must separate successive digits",
    }] {
        let mutable s = (&Scanner {}).init(strings::new_reader(test.src))
        let mutable err: string = ""
        s.error = function(s: &Scanner, msg: string) {
            if err == "" {
                err = msg
            }
        }
        for (i, want) in strings::split(test.tokens, " ") {
            err = ""
            let tok = s.scan()
            let lit = s.token_text()
            if i == 0 {
                if tok != test.tok {
                    t.common.errorf("%q: got token %s; want %s", test.src, token_string(tok), token_string(test.tok))
                }
                if err != test.err {
                    t.common.errorf("%q: got error %q; want %q", test.src, err, test.err)
                }
            }
            if lit != want {
                t.common.errorf("%q: got literal %q (%s); want %s", test.src, lit, token_string(tok), want)
            }
        }
        {
            let tok = s.scan()
            if tok != EOF {
                t.common.errorf("%q: got %s; want EOF", test.src, token_string(tok))
            }
        }
    }
}

export function test_issue30320(mutable t: &testing::T) {
    for test in [
        struct { in: string, want: string, mode: uint } { in: "foo01.bar31.xx-0-1-1-0", want: "01 31 0 1 1 0", mode: SCAN_INTS },
        struct { in: string, want: string, mode: uint } { in: "foo0/12/0/5.67", want: "0 12 0 5 67", mode: SCAN_INTS },
        struct { in: string, want: string, mode: uint } { in: "xxx1e0yyy", want: "1 0", mode: SCAN_INTS },
        struct { in: string, want: string, mode: uint } { in: "1_2", want: "1_2", mode: SCAN_INTS },
        struct { in: string, want: string, mode: uint } { in: "xxx1.0yyy2e3ee", want: "1 0 2 3", mode: SCAN_INTS },
        struct { in: string, want: string, mode: uint } { in: "xxx1.0yyy2e3ee", want: "1.0 2e3", mode: SCAN_FLOATS }
    ] {
        let got = extract_ints(test.in, test.mode)
        if got != test.want {
            t.common.errorf("%q: got %q; want %q", test.in, got, test.want)
        }
    }
}

function extract_ints(t: string, mode: uint) -> string {
    let mutable res: string = ""
    let mutable s = Scanner {}
    s.init(strings::new_reader(t))
    s.mode = mode
    loop {
        {
            let tok = s.scan()
            when tok is {
                INT | FLOAT => {
                    if res.length() > 0 {
                        res += " "
                    }
                    res += s.token_text()
                }
                EOF => {
                    return res
                }
            }
        }
    }
}

export function test_issue50909(mutable t: &testing::T) {
    let mutable s = Scanner {}
    s.init(strings::new_reader("hello \n\nworld\n!\n"))
    s.is_ident_rune = function(ch: character, _: integer) -> boolean {
        return ch != '\n'
    }
    let mutable r = ""
    let mutable n = 0
    while s.scan() != EOF and n < 10 {
        r += s.token_text()
        n += 1
    }
    const R = "hello world!"
    const N = 3
    if r != R or n != N {
        t.common.errorf("got %q (n = %d); want %q (n = %d)", r, n, R, N)
    }
}
