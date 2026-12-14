// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/format/format_test.go
module format

import bytes
import go.ast
import go.parser
import go.token
import os
import strings
import testing

const TESTFILE = "format_test.go"

function diff(mutable t: &testing::T, dst: [byte], src: [byte]) {
    let mutable line = 1
    let mutable offs = 0
    {
        let mutable i = 0
        while i < dst.length() and i < src.length() {
            let d = dst[i]
            let s = src[i]
            if d != s {
                t.common.errorf("dst:%d: %s\n", line, dst[offs..<i + 1])
                t.common.errorf("src:%d: %s\n", line, src[offs..<i + 1])
                return
            }
            if s == '\n' {
                line += 1
                offs = i + 1
            }
            i += 1
        }
    }
    if dst.length() != src.length() {
        t.common.errorf("len(dst) = %d, len(src) = %d\nsrc = %q", dst.length(), src.length(), src)
    }
}

export function test_node(mutable t: &testing::T) {
    let (src, mutable err) = os::read_file(TESTFILE)
    if err != nil {
        t.common.fatal(err)
    }
    let fset = token::new_file_set()
    let mutable file: &ast::File = nil
    (file, err) = parser::parse_file(fset, TESTFILE, src, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable buf = bytes::Buffer {}
    {
        err = node(&buf, fset, file)
        if err != nil {
            t.common.fatal("Node failed:", err)
        }
    }
    diff(t, buf.bytes(), src)
}

// Node is documented to not modify the AST.
// Test that it is so even when numbers are normalized.
export function test_node_no_modify(mutable t: &testing::T) {
    const SRC = "package p\n\nconst _ = 0000000123i\n"
    const GOLDEN = "package p\n\nconst _ = 123i\n"
    let fset = token::new_file_set()
    let (file, mutable err) = parser::parse_file(fset, "", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let want_lit = assert_as<&ast::BasicLit>((assert_as<&ast::ValueSpec>((assert_as<&ast::GenDecl>(file.decls[0])).specs[0])).values[0])
    let want_val = want_lit.value
    let mutable buf = bytes::Buffer {}
    {
        err = node(&buf, fset, file)
        if err != nil {
            t.common.fatal("Node failed:", err)
        }
    }
    diff(t, buf.bytes(), GOLDEN as [byte])
    let got_lit = assert_as<&ast::BasicLit>((assert_as<&ast::ValueSpec>((assert_as<&ast::GenDecl>(file.decls[0])).specs[0])).values[0])
    let got_val = got_lit.value
    if got_lit != want_lit {
        t.common.errorf("got *ast.BasicLit address %p, want %p", got_lit, want_lit)
    }
    if got_val != want_val {
        t.common.errorf("got *ast.BasicLit value %q, want %q", got_val, want_val)
    }
}

export function test_source(mutable t: &testing::T) {
    let (src, mutable err) = os::read_file(TESTFILE)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable res: [byte] = nil
    (res, err) = source(src)
    if err != nil {
        t.common.fatal("Source failed:", err)
    }
    diff(t, res, src)
}

// Test cases that are expected to fail are marked by the prefix "ERROR".
// The formatted result must look the same as the input for successful tests.
let tests = [
    "import \"go/format\"", "var x int", "var x int\n\ntype T struct{}", "x := 0",
    "f(a, b, c)\nvar x int = f(1, 2, 3)", "\tx := 0\n\tgo f()", "\tx := 0\n\tgo f()\n\n\n",
    "\n\t\t\n\n\tx := 0\n\tgo f()\n\n\n", "\n\t\t\n\n\t\t\tx := 0\n\t\t\tgo f()\n\n\n",
    "\n\t\t\n\n\t\t\tx := 0\n\t\t\tconst s = `\nfoo\n`\n\n\n",
    "\n\t\t\n\n\t\t\tx := 0\n\t\t\tconst s = `\n\t\tfoo\n`\n\n\n", "/* Comment */",
    "\t/* Comment */ ", "\n/* Comment */ ", "i := 5 /* Comment */", "\ta()\n//line :1",
    "\t//xxx\n\ta()\n//line :2", "\ta() //line :1\n\tb()\n", "x := 0\n//line :1\n//line :2",
    "", " ", "\t", "\t\t", "\n", "\n\n", "\t\n", "ERROR1 + 2 +", "ERRORx :=  0",
    "// copyright\n\n//go:build x\n\npackage p\n",
    "// copyright\n\n//go:build x\n// +build x\n\npackage p\n"
]

export function string(s: string) -> (string, Error) {
    let (res, err) = source(s as [byte])
    if err != nil {
        return ("", err)
    }
    return (res as string, nil)
}

export function test_partial(mutable t: &testing::T) {
    for src in tests {
        if strings::has_prefix(src, "ERROR") {
            src = src[5..]
            let (res, err) = string(src)
            if err == nil and res == src {
                t.common.errorf("formatting succeeded but was expected to fail:\n%q", src)
            }
        } else {
            let (res, err) = string(src)
            if err != nil {
                t.common.errorf("formatting failed (%s):\n%q", err, src)
            } else if res != src {
                t.common.errorf("formatting incorrect:\nsource: %q\nresult: %q", src, res)
            }
        }
    }
}
