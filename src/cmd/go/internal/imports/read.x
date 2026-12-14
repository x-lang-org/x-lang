// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Copied from Go distribution src/go/build/read.go.

// Translated from go1.27.5 src/cmd/go/internal/imports/read.go
module imports

import bufio
import bytes
import errors
import io
import unicode.utf8

struct ImportReader {
    b: &bufio::Reader,
    buf: [byte],
    peek: byte,
    err: Error,
    eof: boolean,
    nerr: integer,
}

let bom: [byte] = [0xef, 0xbb, 0xbf]

function new_import_reader(mutable b: &bufio::Reader) -> &ImportReader {
    {
        let (leading_bytes, err) = b.peek(3)
        if err == nil and bytes::equal(leading_bytes, bom) {
            b.discard(3)
        }
    }
    return &ImportReader { b: b }
}

function is_ident(c: byte) -> boolean {
    return ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z') or ('0' <= c and c <= '9') or c == '_' or c >= utf8::RUNE_SELF
}

let err_syntax = errors::new("syntax error")

let err_nul = errors::new("unexpected NUL in input")

// ImportReader.syntax_error records a syntax error, but only if an I/O error has not already been recorded.
function (mutable r: &ImportReader).syntax_error() {
    if r.err == nil {
        r.err = err_syntax
    }
}

// ImportReader.read_byte reads the next byte from the input, saves it in buf, and returns it.
// If an error occurs, readByte records the error in r.err and returns 0.
function (mutable r: &ImportReader).read_byte() -> byte {
    let (mutable c, mutable err) = r.b.read_byte()
    if err == nil {
        r.buf = r.buf.appending(c)
        if c == 0 {
            err = err_nul
        }
    }
    if err != nil {
        if err == io::eof {
            r.eof = true
        } else if r.err == nil {
            r.err = err
        }
        c = 0
    }
    return c
}

// ImportReader.peek_byte returns the next byte from the input reader but does not advance beyond it.
// If skipSpace is set, peekByte skips leading spaces and comments.
function (mutable r: &ImportReader).peek_byte(skip_space: boolean) -> byte {
    if r.err != nil {
        {
            r.nerr += 1
            if r.nerr > 10000 {
                panic("go/build: import reader looping")
            }
        }
        return 0
    }
    let mutable c = r.peek
    if c == 0 {
        c = r.read_byte()
    }
    while r.err == nil and not r.eof {
        if skip_space {
            when c is {
                ' ' | '\f' | '\t' | '\r' | '\n' | ';' => {
                    c = r.read_byte()
                    continue
                }
                '/' => {
                    c = r.read_byte()
                    if c == '/' {
                        while c != '\n' and r.err == nil and not r.eof {
                            c = r.read_byte()
                        }
                    } else if c == '*' {
                        let mutable c1: byte = 0
                        while (c != '*' or c1 != '/') and r.err == nil {
                            if r.eof {
                                r.syntax_error()
                            }
                            (c, c1) = (c1, r.read_byte())
                        }
                    } else {
                        r.syntax_error()
                    }
                    c = r.read_byte()
                    continue
                }
            }
        }
        break
    }
    r.peek = c
    return r.peek
}

// ImportReader.next_byte is like peekByte but advances beyond the returned byte.
function (mutable r: &ImportReader).next_byte(skip_space: boolean) -> byte {
    let c = r.peek_byte(skip_space)
    r.peek = 0
    return c
}

// ImportReader.read_keyword reads the given keyword from the input.
// If the keyword is not present, readKeyword records a syntax error.
function (mutable r: &ImportReader).read_keyword(kw: string) {
    r.peek_byte(true)
    {
        let mutable i = 0
        while i < kw.length() {
            if r.next_byte(false) != kw[i] {
                r.syntax_error()
                return
            }
            i += 1
        }
    }
    if is_ident(r.peek_byte(false)) {
        r.syntax_error()
    }
}

// ImportReader.read_ident reads an identifier from the input.
// If an identifier is not present, readIdent records a syntax error.
function (mutable r: &ImportReader).read_ident() {
    let c = r.peek_byte(true)
    if not is_ident(c) {
        r.syntax_error()
        return
    }
    while is_ident(r.peek_byte(false)) {
        r.peek = 0
    }
}

// ImportReader.read_string reads a quoted string literal from the input.
// If an identifier is not present, readString records a syntax error.
function (mutable r: &ImportReader).read_string(mutable save: &[string]) {
    when r.next_byte(true) is {
        '`' => {
            let start = r.buf.length() - 1
            while r.err == nil {
                if r.next_byte(false) == '`' {
                    if save != nil {
                        *save = (*save).appending(r.buf[start..] as string)
                    }
                    break
                }
                if r.eof {
                    r.syntax_error()
                }
            }
        }
        '"' => {
            let start = r.buf.length() - 1
            while r.err == nil {
                let c = r.next_byte(false)
                if c == '"' {
                    if save != nil {
                        *save = (*save).appending(r.buf[start..] as string)
                    }
                    break
                }
                if r.eof or c == '\n' {
                    r.syntax_error()
                }
                if c == '\\' {
                    r.next_byte(false)
                }
            }
        }
        _ => {
            r.syntax_error()
        }
    }
}

// ImportReader.read_import reads an import clause - optional identifier followed by quoted string -
// from the input.
function (mutable r: &ImportReader).read_import(imports: &[string]) {
    let c = r.peek_byte(true)
    if c == '.' {
        r.peek = 0
    } else if is_ident(c) {
        r.read_ident()
    }
    r.read_string(imports)
}

// read_comments is like io.ReadAll, except that it only reads the leading
// block of comments in the file.
export function read_comments(f: io::Reader) -> ([byte], Error) {
    let mutable r = new_import_reader(bufio::new_reader(f))
    r.peek_byte(true)
    if r.err == nil and not r.eof {
        r.buf = r.buf[..<r.buf.length() - 1]
    }
    return (r.buf, r.err)
}

// read_imports is like io.ReadAll, except that it expects a Go file as input
// and stops reading the input once the imports have completed.
export function read_imports(f: io::Reader, report_syntax_error: boolean, imports: &[string]) -> ([byte], Error) {
    let mutable r = new_import_reader(bufio::new_reader(f))
    r.read_keyword("package")
    r.read_ident()
    while r.peek_byte(true) == 'i' {
        r.read_keyword("import")
        if r.peek_byte(true) == '(' {
            r.next_byte(false)
            while r.peek_byte(true) != ')' and r.err == nil {
                r.read_import(imports)
            }
            r.next_byte(false)
        } else {
            r.read_import(imports)
        }
    }
    if r.err == nil and not r.eof {
        return (r.buf[..<r.buf.length() - 1], nil)
    }
    if r.err == err_syntax and not report_syntax_error {
        r.err = nil
        while r.err == nil and not r.eof {
            r.read_byte()
        }
    }
    return (r.buf, r.err)
}
