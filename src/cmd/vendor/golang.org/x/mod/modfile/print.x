// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Module file printer.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/mod/modfile/print.go
module modfile

import bytes
import fmt
import strings
import io

// format returns a go.mod file as a byte slice, formatted in standard style.
export function format(f: &FileSyntax) -> [byte] {
    let mutable pr = &Printer {}
    pr.file(f)
    let mutable b = pr.buffer.bytes()
    while b.length() > 0 and b[b.length() - 1] == '\n' and (b.length() == 1 or b[b.length() - 2] == '\n') {
        b = b[..<b.length() - 1]
    }
    return b
}

// A printer collects the state during printing of a file or expression.
struct Printer {
    export buffer: bytes::Buffer,
    comment: [Comment],
    margin: integer,
}

export function (self_recv: &Printer).available() -> integer {
    return self_recv.buffer.available()
}

export function (self_recv: &Printer).available_buffer() -> [byte] {
    return self_recv.buffer.available_buffer()
}

export function (self_recv: &Printer).bytes() -> [byte] {
    return self_recv.buffer.bytes()
}

export function (self_recv: &Printer).cap() -> integer {
    return self_recv.buffer.cap()
}

export function (self_recv: &Printer).grow(n: integer) {
    self_recv.buffer.grow(n)
}

export function (self_recv: &Printer).len() -> integer {
    return self_recv.buffer.len()
}

export function (self_recv: &Printer).next(n: integer) -> [byte] {
    return self_recv.buffer.next(n)
}

export function (self_recv: &Printer).peek(n: integer) -> ([byte], Error) {
    return self_recv.buffer.peek(n)
}

export function (self_recv: &Printer).read(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.read(p)
}

export function (self_recv: &Printer).read_byte() -> (byte, Error) {
    return self_recv.buffer.read_byte()
}

export function (self_recv: &Printer).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.buffer.read_bytes(delim)
}

export function (self_recv: &Printer).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.buffer.read_from(r)
}

export function (self_recv: &Printer).read_rune() -> (int32, integer, Error) {
    return self_recv.buffer.read_rune()
}

export function (self_recv: &Printer).read_string(delim: byte) -> (string, Error) {
    return self_recv.buffer.read_string(delim)
}

export function (self_recv: &Printer).reset() {
    self_recv.buffer.reset()
}

export function (self_recv: &Printer).string() -> string {
    return self_recv.buffer.string()
}

export function (self_recv: &Printer).truncate(n: integer) {
    self_recv.buffer.truncate(n)
}

export function (self_recv: &Printer).unread_byte() -> Error {
    return self_recv.buffer.unread_byte()
}

export function (self_recv: &Printer).unread_rune() -> Error {
    return self_recv.buffer.unread_rune()
}

export function (self_recv: &Printer).write(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.write(p)
}

export function (self_recv: &Printer).write_byte(c: byte) -> Error {
    return self_recv.buffer.write_byte(c)
}

export function (self_recv: &Printer).write_rune(r: int32) -> (integer, Error) {
    return self_recv.buffer.write_rune(r)
}

export function (self_recv: &Printer).write_string(s: string) -> (integer, Error) {
    return self_recv.buffer.write_string(s)
}

export function (self_recv: &Printer).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.buffer.write_to(w)
}

// Printer.printf prints to the buffer.
function (p: &Printer).printf(format: string, args: [any]...) {
    fmt::fprintf(p, format, args...)
}

// Printer.indent returns the position on the current line, in bytes, 0-indexed.
function (mutable p: &Printer).indent() -> integer {
    let b = p.buffer.bytes()
    let mutable n = 0
    while n < b.length() and b[b.length() - 1 - n] != '\n' {
        n += 1
    }
    return n
}

// Printer.newline ends the current line, flushing end-of-line comments.
function (mutable p: &Printer).newline() {
    if p.comment.length() > 0 {
        p.printf(" ")
        for (i, com) in p.comment {
            if i > 0 {
                p.trim()
                p.printf("\n")
                {
                    let mutable i = 0
                    while i < p.margin {
                        p.printf("\t")
                        i += 1
                    }
                }
            }
            p.printf("%s", strings::trim_space(com.token))
        }
        p.comment = p.comment[..<0]
    }
    p.trim()
    {
        let b = p.buffer.bytes()
        if b.length() == 0 or (b.length() >= 2 and b[b.length() - 1] == '\n' and b[b.length() - 2] == '\n') {
        } else {
            p.printf("\n")
        }
    }
    {
        let mutable i = 0
        while i < p.margin {
            p.printf("\t")
            i += 1
        }
    }
}

// Printer.trim removes trailing spaces and tabs from the current line.
function (mutable p: &Printer).trim() {
    let b = p.buffer.bytes()
    let mutable n = b.length()
    while n > 0 and (b[n - 1] == '\t' or b[n - 1] == ' ') {
        n -= 1
    }
    p.buffer.truncate(n)
}

// Printer.file formats the given file into the print buffer.
function (mutable p: &Printer).file(f: &FileSyntax) {
    for com in f.comments.before {
        p.printf("%s", strings::trim_space(com.token))
        p.newline()
    }
    for (i, stmt) in f.stmt {
        {
            let x = stmt
            when x is {
                &CommentBlock as x => {
                    p.expr(x)
                }
                _ => {
                    p.expr(x)
                    p.newline()
                }
            }
        }
        for com in stmt.comment().after {
            p.printf("%s", strings::trim_space(com.token))
            p.newline()
        }
        if i + 1 < f.stmt.length() {
            p.newline()
        }
    }
}

function (mutable p: &Printer).expr(x: Expr) {
    {
        let before = x.comment().before
        if before.length() > 0 {
            p.trim()
            if p.indent() > 0 {
                p.printf("\n")
            }
            {
                let mutable i = 0
                while i < p.margin {
                    p.printf("\t")
                    i += 1
                }
            }
            for com in before {
                p.printf("%s", strings::trim_space(com.token))
                p.newline()
            }
        }
    }
    {
        let x = x
        when x is {
            _ => {
                panic(fmt::errorf("printer: unexpected type %T", x))
            }
            &CommentBlock => {
            }
            &LParen => {
                p.printf("(")
            }
            &RParen => {
                p.printf(")")
            }
            &Line as x => {
                p.tokens(x.token)
            }
            &LineBlock as x => {
                p.tokens(x.token)
                p.printf(" ")
                p.expr(&x.l_paren)
                p.margin += 1
                for l in x.line {
                    p.newline()
                    p.expr(l)
                }
                p.margin -= 1
                p.newline()
                p.expr(&x.r_paren)
            }
        }
    }
    p.comment = p.comment.extend(x.comment().suffix)
}

function (mutable p: &Printer).tokens(tokens: [string]) {
    let mutable sep = ""
    for t in tokens {
        if t == "," or t == ")" or t == "]" or t == "}" {
            sep = ""
        }
        p.printf("%s%s", sep, t)
        sep = " "
        if t == "(" or t == "[" or t == "{" {
            sep = ""
        }
    }
}
