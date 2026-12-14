// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bufio/scan_test.go
module bufio_test

import bufio as .
import bytes
import errors
import io
import strings
import testing
import unicode
import unicode.utf8

const SMALL_MAX_TOKEN_SIZE = 256

// Test white space table matches the Unicode definition.
export function test_space(mutable t: &testing::T) {
    {
        let mutable r = 0 as character
        while r <= utf8::MAX_RUNE {
            if is_space(r) != unicode::is_space(r) {
                t.common.fatalf("white space property disagrees: %#U should be %t", r, unicode::is_space(r))
            }
            r += 1
        }
    }
}

let scan_tests = [
    "", "a", "¼", "☹", "\x81", "\uFFFD", "abcdefgh", "abc def\n\t\tgh    ",
    "abc¼☹\x81\uFFFD日本語\x82abc"
]

export function test_scan_byte(mutable t: &testing::T) {
    for (n, test) in scan_tests {
        let buf = strings::new_reader(test)
        let mutable s = new_scanner(buf)
        s.split(scan_bytes)
        let mutable i: integer = 0
        {
            i = 0
            while s.scan() {
                {
                    let b = s.bytes()
                    if b.length() != 1 or b[0] != test[i] {
                        t.common.errorf("#%d: %d: expected %q got %q", n, i, test, b)
                    }
                }
                i += 1
            }
        }
        if i != test.length() {
            t.common.errorf("#%d: termination expected at %d; got %d", n, test.length(), i)
        }
        let err = s.err()
        if err != nil {
            t.common.errorf("#%d: %v", n, err)
        }
    }
}

// Test that the character splitter returns same sequence of characters (not bytes) as for range string.
export function test_scan_rune(mutable t: &testing::T) {
    for (n, test) in scan_tests {
        let buf = strings::new_reader(test)
        let mutable s = new_scanner(buf)
        s.split(scan_runes)
        let i: integer = 0
        let mutable rune_count: integer = 0
        let expect: character = '\0'
        for (i, expect) in test {
            if not s.scan() {
                break
            }
            rune_count += 1
            let (got, _) = utf8::decode_rune(s.bytes())
            if got != expect {
                t.common.errorf("#%d: %d: expected %q got %q", n, i, expect, got)
            }
        }
        if s.scan() {
            t.common.errorf("#%d: scan ran too long, got %q", n, s.text())
        }
        let test_rune_count = utf8::rune_count_in_string(test)
        if rune_count != test_rune_count {
            t.common.errorf("#%d: termination expected at %d; got %d", n, test_rune_count, rune_count)
        }
        let err = s.err()
        if err != nil {
            t.common.errorf("#%d: %v", n, err)
        }
    }
}

let word_scan_tests = [
    "", " ", "\n", "a", " a ", "abc def", " abc def ",
    " abc\tdef\nghi\rjkl\fmno\vpqr\u0085stu\u00a0\n"
]

// Test that the word splitter returns the same data as strings.Fields.
export function test_scan_words(mutable t: &testing::T) {
    for (n, test) in word_scan_tests {
        let buf = strings::new_reader(test)
        let mutable s = new_scanner(buf)
        s.split(scan_words)
        let words = strings::fields(test)
        let mutable word_count: integer = 0
        {
            word_count = 0
            while word_count < words.length() {
                if not s.scan() {
                    break
                }
                let got = s.text()
                if got != words[word_count] {
                    t.common.errorf("#%d: %d: expected %q got %q", n, word_count, words[word_count], got)
                }
                word_count += 1
            }
        }
        if s.scan() {
            t.common.errorf("#%d: scan ran too long, got %q", n, s.text())
        }
        if word_count != words.length() {
            t.common.errorf("#%d: termination expected at %d; got %d", n, words.length(), word_count)
        }
        let err = s.err()
        if err != nil {
            t.common.errorf("#%d: %v", n, err)
        }
    }
}

// SlowReader is a reader that returns only a few bytes at a time, to test the incremental
// reads in Scanner.Scan.
struct SlowReader {
    max: integer,
    buf: io::Reader,
}

export function (sr: &SlowReader).read(mutable p: [byte]) -> (integer, Error) {
    if p.length() > sr.max {
        p = p[0..<sr.max]
    }
    return sr.buf.read(p)
}

// gen_line writes to buf a predictable but non-trivial line of text of length
// n, including the terminal newline and an occasional carriage return.
// If addNewline is false, the \r and \n are not emitted.
function gen_line(mutable buf: &bytes::Buffer, line_num: integer, mutable n: integer, add_newline: boolean) {
    buf.reset()
    let do_cr = line_num % 5 == 0
    if do_cr {
        n -= 1
    }
    {
        let mutable i = 0
        while i < n - 1 {
            let mutable c = 'a' + ((line_num + i) as byte)
            if c == '\n' or c == '\r' {
                c = 'N'
            }
            buf.write_byte(c)
            i += 1
        }
    }
    if add_newline {
        if do_cr {
            buf.write_byte('\r')
        }
        buf.write_byte('\n')
    }
}

// Test the line splitter, including some carriage returns but no long lines.
export function test_scan_long_lines(mutable t: &testing::T) {
    let mutable tmp = &bytes::Buffer {}
    let mutable buf = &bytes::Buffer {}
    let mutable line_num = 0
    let mutable j = 0
    {
        let mutable i = 0
        while i < 2 * SMALL_MAX_TOKEN_SIZE {
            gen_line(tmp, line_num, j, true)
            if j < SMALL_MAX_TOKEN_SIZE {
                j += 1
            } else {
                j -= 1
            }
            buf.write(tmp.bytes())
            line_num += 1
            i += 1
        }
    }
    let mutable s = new_scanner(&SlowReader { max: 1, buf: buf })
    s.split(scan_lines)
    s.max_token_size(SMALL_MAX_TOKEN_SIZE)
    j = 0
    {
        let mutable line_num = 0
        while s.scan() {
            gen_line(tmp, line_num, j, false)
            if j < SMALL_MAX_TOKEN_SIZE {
                j += 1
            } else {
                j -= 1
            }
            let line = tmp.string()
            if s.text() != line {
                t.common.errorf("%d: bad line: %d %d\n%.100q\n%.100q\n", line_num, s.bytes().length(), line.length(), s.text(), line)
            }
            line_num += 1
        }
    }
    let err = s.err()
    if err != nil {
        t.common.fatal(err)
    }
}

// Test that the line splitter errors out on a long line.
export function test_scan_line_too_long(mutable t: &testing::T) {
    const SMALL_MAX_TOKEN_SIZE = 256
    let mutable tmp = &bytes::Buffer {}
    let mutable buf = &bytes::Buffer {}
    let mutable line_num = 0
    let mutable j = 0
    {
        let mutable i = 0
        while i < 2 * SMALL_MAX_TOKEN_SIZE {
            gen_line(tmp, line_num, j, true)
            j += 1
            buf.write(tmp.bytes())
            line_num += 1
            i += 1
        }
    }
    let mutable s = new_scanner(&SlowReader { max: 3, buf: buf })
    s.split(scan_lines)
    s.max_token_size(SMALL_MAX_TOKEN_SIZE)
    j = 0
    {
        let mutable line_num = 0
        while s.scan() {
            gen_line(tmp, line_num, j, false)
            if j < SMALL_MAX_TOKEN_SIZE {
                j += 1
            } else {
                j -= 1
            }
            let line = tmp.bytes()
            if not bytes::equal(s.bytes(), line) {
                t.common.errorf("%d: bad line: %d %d\n%.100q\n%.100q\n", line_num, s.bytes().length(), line.length(), s.bytes(), line)
            }
            line_num += 1
        }
    }
    let err = s.err()
    if err != err_too_long {
        t.common.fatalf("expected ErrTooLong; got %s", err)
    }
}

// Test that the line splitter handles a final line without a newline.
function test_no_newline(text: string, lines: [string], mutable t: &testing::T) {
    let buf = strings::new_reader(text)
    let mutable s = new_scanner(&SlowReader { max: 7, buf: buf })
    s.split(scan_lines)
    {
        let mutable line_num = 0
        while s.scan() {
            let line = lines[line_num]
            if s.text() != line {
                t.common.errorf("%d: bad line: %d %d\n%.100q\n%.100q\n", line_num, s.bytes().length(), line.length(), s.bytes(), line)
            }
            line_num += 1
        }
    }
    let err = s.err()
    if err != nil {
        t.common.fatal(err)
    }
}

// Test that the line splitter handles a final line without a newline.
export function test_scan_line_no_newline(t: &testing::T) {
    const TEXT = "abcdefghijklmn\nopqrstuvwxyz"
    let lines = ["abcdefghijklmn", "opqrstuvwxyz"]
    test_no_newline(TEXT, lines, t)
}

// Test that the line splitter handles a final line with a carriage return but no newline.
export function test_scan_line_return_but_no_newline(t: &testing::T) {
    const TEXT = "abcdefghijklmn\nopqrstuvwxyz\r"
    let lines = ["abcdefghijklmn", "opqrstuvwxyz"]
    test_no_newline(TEXT, lines, t)
}

// Test that the line splitter handles a final empty line.
export function test_scan_line_empty_final_line(t: &testing::T) {
    const TEXT = "abcdefghijklmn\nopqrstuvwxyz\n\n"
    let lines = ["abcdefghijklmn", "opqrstuvwxyz", ""]
    test_no_newline(TEXT, lines, t)
}

// Test that the line splitter handles a final empty line with a carriage return but no newline.
export function test_scan_line_empty_final_line_with_cr(t: &testing::T) {
    const TEXT = "abcdefghijklmn\nopqrstuvwxyz\n\r"
    let lines = ["abcdefghijklmn", "opqrstuvwxyz", ""]
    test_no_newline(TEXT, lines, t)
}

let test_error = errors::new("testError")

// Test the correct error is returned when the split function errors out.
export function test_split_error(mutable t: &testing::T) {
    let mutable num_splits = 0
    const OK_COUNT = 7
    let error_split = function(data: [byte], at_eof: boolean) -> (integer, [byte], Error) {
        if at_eof {
            panic("didn't get enough data")
        }
        if num_splits >= OK_COUNT {
            return (0, nil, test_error)
        }
        num_splits += 1
        return (1, data[0..<1], nil)
    }
    // Read the data.
    const TEXT = "abcdefghijklmnopqrstuvwxyz"
    let buf = strings::new_reader(TEXT)
    let mutable s = new_scanner(&SlowReader { max: 1, buf: buf })
    s.split(error_split)
    let mutable i: integer = 0
    {
        i = 0
        while s.scan() {
            if s.bytes().length() != 1 or TEXT[i] != s.bytes()[0] {
                t.common.errorf("#%d: expected %q got %q", i, TEXT[i], s.bytes()[0])
            }
            i += 1
        }
    }
    if i != OK_COUNT {
        t.common.errorf("unexpected termination; expected %d tokens got %d", OK_COUNT, i)
    }
    let err = s.err()
    if err != test_error {
        t.common.fatalf("expected %q got %v", test_error, err)
    }
}

// Test that an EOF is overridden by a user-generated scan error.
export function test_err_at_eof(mutable t: &testing::T) {
    let mutable s = new_scanner(strings::new_reader("1 2 33"))
    let split = function(data: [byte], at_eof: boolean) -> (integer, [byte], Error) {
        let mutable advance: integer = 0
        let mutable token: [byte] = nil
        let mutable err: Error = nil
        (advance, token, err) = scan_words(data, at_eof)
        if token.length() > 1 {
            if s.err_or_eof() != io::eof {
                t.common.fatal("not testing EOF")
            }
            err = test_error
        }
        return (advance, token, err)
    }
    s.split(split)
    while s.scan() {
    }
    if s.err() != test_error {
        t.common.fatal("wrong error:", s.err())
    }
}

// Test for issue 5268.
struct AlwaysError {}

export function (AlwaysError).read(p: [byte]) -> (integer, Error) {
    return (0, io::err_unexpected_eof)
}

export function test_non_eof_with_empty_read(mutable t: &testing::T) {
    let mutable scanner = new_scanner(AlwaysError {})
    while scanner.scan() {
        t.common.fatal("read should fail")
    }
    let err = scanner.err()
    if err != io::err_unexpected_eof {
        t.common.errorf("unexpected error: %v", err)
    }
}

// Test that Scan finishes if we have endless empty reads.
struct EndlessZeros {}

export function (EndlessZeros).read(p: [byte]) -> (integer, Error) {
    return (0, nil)
}

export function test_bad_reader(mutable t: &testing::T) {
    let mutable scanner = new_scanner(EndlessZeros {})
    while scanner.scan() {
        t.common.fatal("read should fail")
    }
    let err = scanner.err()
    if err != io::err_no_progress {
        t.common.errorf("unexpected error: %v", err)
    }
}

export function test_scan_words_excessive_white_space(mutable t: &testing::T) {
    const WORD = "ipsum"
    let s = strings::repeat(" ", 4 * SMALL_MAX_TOKEN_SIZE) + WORD
    let mutable scanner = new_scanner(strings::new_reader(s))
    scanner.max_token_size(SMALL_MAX_TOKEN_SIZE)
    scanner.split(scan_words)
    if not scanner.scan() {
        t.common.fatalf("scan failed: %v", scanner.err())
    }
    {
        let token = scanner.text()
        if token != WORD {
            t.common.fatalf("unexpected token: %v", token)
        }
    }
}

function comma_split(data: [byte], at_eof: boolean) -> (integer, [byte], Error) {
    {
        let mutable i = 0
        while i < data.length() {
            if data[i] == ',' {
                return (i + 1, data[..<i], nil)
            }
            i += 1
        }
    }
    return (0, data, err_final_token)
}

function test_empty_tokens_inner(mutable t: &testing::T, text: string, values: [string]) {
    let mutable s = new_scanner(strings::new_reader(text))
    s.split(comma_split)
    let mutable i: integer = 0
    {
        i = 0
        while s.scan() {
            if i >= values.length() {
                t.common.fatalf("got %d fields, expected %d", i + 1, values.length())
            }
            if s.text() != values[i] {
                t.common.errorf("%d: expected %q got %q", i, values[i], s.text())
            }
            i += 1
        }
    }
    if i != values.length() {
        t.common.fatalf("got %d fields, expected %d", i, values.length())
    }
    {
        let err = s.err()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_empty_tokens(t: &testing::T) {
    test_empty_tokens_inner(t, "1,2,3,", ["1", "2", "3", ""])
}

export function test_with_no_empty_tokens(t: &testing::T) {
    test_empty_tokens_inner(t, "1,2,3", ["1", "2", "3"])
}

function loop_at_eof_split(data: [byte], at_eof: boolean) -> (integer, [byte], Error) {
    if data.length() > 0 {
        return (1, data[..<1], nil)
    }
    return (0, data, nil)
}

export function test_dont_loop_forever(mutable t: &testing::T) {
    let mutable s = new_scanner(strings::new_reader("abc"))
    s.split(loop_at_eof_split)
    defer function() {
        let err = recover()
        if err == nil {
            t.common.fatal("should have panicked")
        }
        {
            let (msg, ok) = try_as<string>(err)
            if not ok or not strings::contains(msg, "empty tokens") {
                panic(err)
            }
        }
    }()
    {
        let mutable count = 0
        while s.scan() {
            if count > 1000 {
                t.common.fatal("looping")
            }
            count += 1
        }
    }
    if s.err() != nil {
        t.common.fatal("after scan:", s.err())
    }
}

export function test_blank_lines(mutable t: &testing::T) {
    let mutable s = new_scanner(strings::new_reader(strings::repeat("\n", 1000)))
    {
        let mutable count = 0
        while s.scan() {
            if count > 2000 {
                t.common.fatal("looping")
            }
            count += 1
        }
    }
    if s.err() != nil {
        t.common.fatal("after scan:", s.err())
    }
}

type Countdown = integer

function (mutable c: &Countdown).split(data: [byte], at_eof: boolean) -> (integer, [byte], Error) {
    if *c > 0 {
        *c -= 1
        return (1, data[..<1], nil)
    }
    return (0, nil, nil)
}

// Check that the looping-at-EOF check doesn't trigger for merely empty tokens.
export function test_empty_lines_ok(mutable t: &testing::T) {
    let c = 10000 as Countdown
    let mutable s = new_scanner(strings::new_reader(strings::repeat("\n", 10000)))
    s.split(c.split)
    while s.scan() {
    }
    if s.err() != nil {
        t.common.fatal("after scan:", s.err())
    }
    if c != 0 {
        t.common.fatalf("stopped with %d left to process", c)
    }
}

// Make sure we can read a huge token if a big enough buffer is provided.
export function test_huge_buffer(mutable t: &testing::T) {
    let text = strings::repeat("x", 2 * MAX_SCAN_TOKEN_SIZE)
    let mutable s = new_scanner(strings::new_reader(text + "\n"))
    s.buffer(([byte])::with_length(100), 3 * MAX_SCAN_TOKEN_SIZE)
    while s.scan() {
        let token = s.text()
        if token != text {
            t.common.errorf("scan got incorrect token of length %d", token.length())
        }
    }
    if s.err() != nil {
        t.common.fatal("after scan:", s.err())
    }
}

// NegativeEOFReader returns an invalid -1 at the end, as though it
// were wrapping the read system call.
type NegativeEOFReader = integer

export function (mutable r: &NegativeEOFReader).read(mutable p: [byte]) -> (integer, Error) {
    if *r > 0 {
        let mutable c = (*r) as integer
        if c > p.length() {
            c = p.length()
        }
        {
            let mutable i = 0
            while i < c {
                p[i] = 'a'
                i += 1
            }
        }
        p[c - 1] = '\n'
        *r -= c as NegativeEOFReader
        return (c, nil)
    }
    return (-1, io::eof)
}

// Test that the scanner doesn't panic and returns ErrBadReadCount
// on a reader that returns a negative count of bytes read (issue 38053).
export function test_negative_eof_reader(mutable t: &testing::T) {
    let mutable r = 10 as NegativeEOFReader
    let mutable scanner = new_scanner(&r)
    let mutable c = 0
    while scanner.scan() {
        c += 1
        if c > 1 {
            t.common.error("read too many lines")
            break
        }
    }
    {
        let got = scanner.err()
        let want = err_bad_read_count
        if got != want {
            t.common.errorf("scanner.Err: got %v, want %v", got, want)
        }
    }
}

// LargeReader returns an invalid count that is larger than the number
// of bytes requested.
struct LargeReader {}

export function (LargeReader).read(p: [byte]) -> (integer, Error) {
    return (p.length() + 1, nil)
}

// Test that the scanner doesn't panic and returns ErrBadReadCount
// on a reader that returns an impossibly large count of bytes read (issue 38053).
export function test_large_reader(mutable t: &testing::T) {
    let mutable scanner = new_scanner(LargeReader {})
    while scanner.scan() {
    }
    {
        let got = scanner.err()
        let want = err_bad_read_count
        if got != want {
            t.common.errorf("scanner.Err: got %v, want %v", got, want)
        }
    }
}
