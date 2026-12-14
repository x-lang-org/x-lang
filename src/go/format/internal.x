// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TODO(gri): This file and the file src/cmd/gofmt/internal.go are
// the same (but for this comment and the package name). Do not modify
// one without the other. Determine if we can factor out functionality
// in a public API. See also #11844 for context.

// Translated from go1.27.5 src/go/format/internal.go
module format

import bytes
import go.ast
import go.parser
import go.printer
import go.token
import strings

// parse parses src, which was read from the named file,
// as a Go source file, declaration, or statement list.
function parse(fset: &token::FileSet, filename: string, src: [byte], fragment_ok: boolean) -> (&ast::File, ([byte], integer) -> [byte], integer, Error) {
    let mutable file: &ast::File = nil
    let mutable source_adj: ([byte], integer) -> [byte] = nil
    let mutable indent_adj: integer = 0
    let mutable err: Error = nil
    (file, err) = parser::parse_file(fset, filename, src, PARSER_MODE)
    if err == nil or not fragment_ok or not strings::contains(err.error(), "expected 'package'") {
        return (file, source_adj, indent_adj, err)
    }
    let psrc = ("package p;" as [byte]).extend(src)
    (file, err) = parser::parse_file(fset, filename, psrc, PARSER_MODE)
    if err == nil {
        source_adj = function(mutable src: [byte], indent: integer) -> [byte] {
            src = src[indent + "package p\n".length()..]
            return bytes::trim_space(src)
        }
        return (file, source_adj, indent_adj, err)
    }
    if not strings::contains(err.error(), "expected declaration") {
        return (file, source_adj, indent_adj, err)
    }
    let fsrc = ("package p; func _() {" as [byte]).extend(src).appending_all(['\n', '\n', '}'])
    (file, err) = parser::parse_file(fset, filename, fsrc, PARSER_MODE)
    if err == nil {
        source_adj = function(mutable src: [byte], mutable indent: integer) -> [byte] {
            if indent < 0 {
                indent = 0
            }
            src = src[2 * indent + "package p\n\nfunc _() {".length()..]
            src = src[..<src.length() - "}\n".length()]
            return bytes::trim_space(src)
        }
        indent_adj = -1
    }
    return (file, source_adj, indent_adj, err)
}

// format formats the given package file originally obtained from src
// and adjusts the result based on the original source via sourceAdj
// and indentAdj.
function format(fset: &token::FileSet, file: &ast::File, source_adj: ([byte], integer) -> [byte], indent_adj: integer, src: [byte], mutable cfg: printer::Config) -> ([byte], Error) {
    if source_adj == nil {
        let mutable buf = bytes::Buffer {}
        let err = cfg.fprint(&buf, fset, file)
        if err != nil {
            return (nil, err)
        }
        return (buf.bytes(), nil)
    }
    let mutable i = 0
    let mutable j = 0
    while j < src.length() and is_space(src[j]) {
        if src[j] == '\n' {
            i = j + 1
        }
        j += 1
    }
    let mutable res: [byte] = nil
    res = res.extend(src[..<i])
    let mutable indent = 0
    let mutable has_space = false
    for b in src[i..<j] {
        when b is {
            ' ' => {
                has_space = true
            }
            '\t' => {
                indent += 1
            }
        }
    }
    if indent == 0 and has_space {
        indent = 1
    }
    {
        let mutable i = 0
        while i < indent {
            res = res.appending('\t')
            i += 1
        }
    }
    cfg.indent = indent + indent_adj
    let mutable buf = bytes::Buffer {}
    let err = cfg.fprint(&buf, fset, file)
    if err != nil {
        return (nil, err)
    }
    let out = source_adj(buf.bytes(), cfg.indent)
    if out.length() == 0 {
        return (src, nil)
    }
    res = res.extend(out)
    i = src.length()
    while i > 0 and is_space(src[i - 1]) {
        i -= 1
    }
    return (res.extend(src[i..]), nil)
}

// is_space reports whether the byte is a space character.
// isSpace defines a space as being among the following bytes: ' ', '\t', '\n' and '\r'.
function is_space(b: byte) -> boolean {
    return b == ' ' or b == '\t' or b == '\n' or b == '\r'
}
