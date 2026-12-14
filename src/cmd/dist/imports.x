// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file is forked from go/build/read.go.
// (cmd/dist must not import go/build because we do not want it to be
// sensitive to the specific version of go/build present in $GOROOT_BOOTSTRAP.)

// Translated from go1.27.5 src/cmd/dist/imports.go
module main

import bufio
import errors
import fmt
import io
import path
import path.filepath
import strconv
import strings
import unicode.utf8
import unsafe as _

struct ImportReader {
    b: &bufio::Reader,
    buf: [byte],
    peek: byte,
    err: Error,
    eof: boolean,
    nerr: integer,
}

//go:linkname is_ident cmd/dist.isIdent
function is_ident(c: byte) -> boolean {
    return ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z') or ('0' <= c and c <= '9') or c == '_' or c >= utf8::RUNE_SELF
}

//go:linkname err_syntax cmd/dist.errSyntax
let err_syntax = errors::new("syntax error")

//go:linkname err_nul cmd/dist.errNUL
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

// readimports returns the imports found in the named file.
function readimports(file: string) -> [string] {
    let mutable imports: [string] = nil
    let mutable r = &ImportReader { b: bufio::new_reader(strings::new_reader(readfile(file))) }
    r.read_keyword("package")
    r.read_ident()
    while r.peek_byte(true) == 'i' {
        r.read_keyword("import")
        if r.peek_byte(true) == '(' {
            r.next_byte(false)
            while r.peek_byte(true) != ')' and r.err == nil {
                r.read_import(&imports)
            }
            r.next_byte(false)
        } else {
            r.read_import(&imports)
        }
    }
    for i in 0..<imports.length() {
        let (unquoted, err) = strconv::unquote(imports[i])
        if err != nil {
            fatalf("reading imports from %s: %v", file, err)
        }
        imports[i] = unquoted
    }
    return imports
}

//go:linkname resolve_vendor cmd/dist.resolveVendor
// resolve_vendor returns a unique package path imported with the given import
// path from srcDir.
// resolveVendor assumes that a package is vendored if and only if its first
// path component contains a dot. If a package is vendored, its import path
// is returned with a "vendor" or "cmd/vendor" prefix, depending on srcDir.
// Otherwise, the import path is returned verbatim.
function resolve_vendor(imp: string, src_dir: string) -> string {
    let mutable first: string = ""
    {
        let i = strings::index(imp, "/")
        if i < 0 {
            first = imp
        } else {
            first = imp[..<i]
        }
    }
    let is_standard = not strings::contains(first, ".")
    if is_standard {
        return imp
    }
    if strings::has_prefix(src_dir, filepath::join(goroot, "src", "cmd")) {
        return path::join("cmd", "vendor", imp)
    } else if strings::has_prefix(src_dir, filepath::join(goroot, "src")) {
        return path::join("vendor", imp)
    } else {
        panic(fmt::sprintf("srcDir %q not in GOROOT/src", src_dir))
    }
}
