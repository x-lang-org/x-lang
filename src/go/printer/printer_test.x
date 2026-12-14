// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/printer/printer_test.go
module printer

import bytes
import errors
import flag
import fmt
import go.ast
import go.parser
import go.token
import internal.diff
import io
import os
import path.filepath
import testing
import time

const DATA_DIR = "testdata"

const TABWIDTH = 8

let update = flag::bool("update", false, "update golden files")

let mutable fset = token::new_file_set()

type CheckMode = uint

const EXPORT: CheckMode = 1

const RAW_FORMAT_inner: CheckMode = 2

const NORM_NUMBER: CheckMode = 4

const IDEMPOTENT: CheckMode = 8

const ALLOW_TYPE_PARAMS: CheckMode = 16

// format parses src, prints the corresponding AST, verifies the resulting
// src is syntactically correct, and returns the resulting src or an error
// if any.
function format(src: [byte], mode: CheckMode) -> ([byte], Error) {
    let (mutable f, err) = parser::parse_file(fset, "", src, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        return (nil, fmt::errorf("parse: %s\n%s", err, src))
    }
    if mode & EXPORT != 0 {
        ast::file_exports(f)
        f.comments = nil
    }
    let mutable cfg = Config { tabwidth: TABWIDTH }
    if mode & RAW_FORMAT_inner != 0 {
        cfg.mode |= RAW_FORMAT
    }
    if mode & NORM_NUMBER != 0 {
        cfg.mode |= NORMALIZE_NUMBERS
    }
    let mutable buf = bytes::Buffer {}
    {
        let err = cfg.fprint(&buf, fset, f)
        if err != nil {
            return (nil, fmt::errorf("print: %s", err))
        }
    }
    let res = buf.bytes()
    {
        let (_, err) = parser::parse_file(fset, "", res, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            return (nil, fmt::errorf("re-parse: %s\n%s", err, buf.bytes()))
        }
    }
    return (res, nil)
}

// line_at returns the line in text starting at offset offs.
function line_at(text: [byte], offs: integer) -> [byte] {
    let mutable i = offs
    while i < text.length() and text[i] != '\n' {
        i += 1
    }
    return text[offs..<i]
}

// check_equal compares a and b.
function check_equal(aname: string, bname: string, a: [byte], b: [byte]) -> Error {
    if bytes::equal(a, b) {
        return nil
    }
    return errors::new(diff::diff(aname, a, bname, b) as string)
}

function runcheck(mutable t: &testing::T, source: string, golden: string, mode: CheckMode) {
    let (src, mutable err) = os::read_file(source)
    if err != nil {
        t.common.error(err)
        return
    }
    let mutable res: [byte] = nil
    (res, err) = format(src, mode)
    if err != nil {
        t.common.error(err)
        return
    }
    if *update {
        {
            let err = os::write_file(golden, res, 0o644)
            if err != nil {
                t.common.error(err)
            }
        }
        return
    }
    let mutable gld: [byte] = nil
    (gld, err) = os::read_file(golden)
    if err != nil {
        t.common.error(err)
        return
    }
    {
        let err = check_equal(fmt::sprintf("format(%v)", source), golden, res, gld)
        if err != nil {
            t.common.error(err)
            return
        }
    }
    if mode & IDEMPOTENT != 0 {
        (res, err) = format(gld, mode)
        if err != nil {
            t.common.error(err)
            return
        }
        {
            let err = check_equal(golden, fmt::sprintf("format(%s)", golden), gld, res)
            if err != nil {
                t.common.errorf("golden is not idempotent: %s", err)
            }
        }
    }
}

function check(mutable t: &testing::T, source: string, golden: string, mode: CheckMode) {
    let cc = Channel<integer>::new(1)
    concurrently { function() {
        runcheck(t, source, golden, mode)
        cc.send(0)
    }() }
    wait race {
        time::after(10 * time::SECOND).receive() => {
            t.common.errorf("%s: running too slowly", source)
        }
        cc.receive() => {
        }
    }
}

struct Entry {
    source: string,
    golden: string,
    mode: CheckMode,
}

// Use go test -update to create/update the respective golden files.
let data: [Entry] = [
    Entry { source: "empty.input", golden: "empty.golden", mode: IDEMPOTENT },
    Entry { source: "comments.input", golden: "comments.golden", mode: 0 },
    Entry { source: "comments.input", golden: "comments.x", mode: EXPORT },
    Entry { source: "comments2.input", golden: "comments2.golden", mode: IDEMPOTENT },
    Entry { source: "alignment.input", golden: "alignment.golden", mode: IDEMPOTENT },
    Entry { source: "linebreaks.input", golden: "linebreaks.golden", mode: IDEMPOTENT },
    Entry { source: "expressions.input", golden: "expressions.golden", mode: IDEMPOTENT },
    Entry { source: "expressions.input", golden: "expressions.raw", mode: RAW_FORMAT_inner | IDEMPOTENT },
    Entry { source: "declarations.input", golden: "declarations.golden", mode: 0 },
    Entry { source: "statements.input", golden: "statements.golden", mode: 0 },
    Entry { source: "slow.input", golden: "slow.golden", mode: IDEMPOTENT },
    Entry { source: "complit.input", golden: "complit.x", mode: EXPORT },
    Entry { source: "go2numbers.input", golden: "go2numbers.golden", mode: IDEMPOTENT },
    Entry { source: "go2numbers.input", golden: "go2numbers.norm", mode: NORM_NUMBER | IDEMPOTENT },
    Entry { source: "generics.input", golden: "generics.golden", mode: IDEMPOTENT | ALLOW_TYPE_PARAMS },
    Entry { source: "gobuild1.input", golden: "gobuild1.golden", mode: IDEMPOTENT },
    Entry { source: "gobuild2.input", golden: "gobuild2.golden", mode: IDEMPOTENT },
    Entry { source: "gobuild3.input", golden: "gobuild3.golden", mode: IDEMPOTENT },
    Entry { source: "gobuild4.input", golden: "gobuild4.golden", mode: IDEMPOTENT },
    Entry { source: "gobuild5.input", golden: "gobuild5.golden", mode: IDEMPOTENT },
    Entry { source: "gobuild6.input", golden: "gobuild6.golden", mode: IDEMPOTENT },
    Entry { source: "gobuild7.input", golden: "gobuild7.golden", mode: IDEMPOTENT }
]

export function test_files(mutable t: &testing::T) {
    t.parallel()
    for e in data {
        let source = filepath::join(DATA_DIR, e.source)
        let golden = filepath::join(DATA_DIR, e.golden)
        let mode = e.mode
        t.run(e.source, function(mutable t: &testing::T) {
            t.parallel()
            check(t, source, golden, mode)
        })
    }
}

// TestLineComments, using a simple test case, checks that consecutive line
// comments are properly terminated with a newline even if the AST position
// information is incorrect.
export function test_line_comments(mutable t: &testing::T) {
    const SRC = "// comment 1\n\t// comment 2\n\t// comment 3\n\tpackage main\n\t"
    let mutable fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, "", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        panic(err)
    }
    let mutable buf = bytes::Buffer {}
    fset = token::new_file_set()
    fprint(&buf, fset, f)
    let mutable nlines = 0
    for ch in buf.bytes() {
        if ch == '\n' {
            nlines += 1
        }
    }
    const EXPECTED = 3
    if nlines < EXPECTED {
        t.common.errorf("got %d, expected %d\n", nlines, EXPECTED)
        t.common.errorf("result:\n%s", buf.bytes())
    }
}

// Verify that the printer can be invoked during initialization.
function init() {
    const NAME = "foobar"
    let mutable buf = bytes::Buffer {}
    {
        let err = fprint(&buf, fset, &ast::Ident { name: NAME })
        if err != nil {
            panic(err)
        }
    }
    {
        let s = buf.string()
        if not DEBUG and s != NAME {
            panic("got " + s + ", want " + NAME)
        }
    }
}

// Verify that the printer doesn't crash if the AST contains BadXXX nodes.
export function test_bad_nodes(mutable t: &testing::T) {
    const SRC = "package p\n("
    const RES = "package p\nBadDecl\n"
    let (f, err) = parser::parse_file(fset, "", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err == nil {
        t.common.error("expected illegal program")
    }
    let mutable buf = bytes::Buffer {}
    fprint(&buf, fset, f)
    if buf.string() != RES {
        t.common.errorf("got %q, expected %q", buf.string(), RES)
    }
}

// test_comment verifies that f can be parsed again after printing it
// with its first comment set to comment at any possible source offset.
function test_comment(mutable t: &testing::T, mutable f: &ast::File, srclen: integer, mutable comment: &ast::Comment) {
    f.comments[0].list[0] = comment
    let mutable buf = bytes::Buffer {}
    {
        let mutable offs = 0
        while offs <= srclen {
            buf.reset()
            {
                let err = fprint(&buf, fset, f)
                if err != nil {
                    t.common.error(err)
                }
            }
            {
                let (_, err) = parser::parse_file(fset, "", buf.bytes(), parser::SKIP_OBJECT_RESOLUTION)
                if err != nil {
                    t.common.fatalf("incorrect program for pos = %d:\n%s", comment.slash, buf.string())
                }
            }
            comment.slash += 1
            offs += 1
        }
    }
}

// Verify that the printer produces a correct program
// even if the position information of comments introducing newlines
// is incorrect.
export function test_bad_comments(mutable t: &testing::T) {
    t.parallel()
    const SRC = "\n// first comment - text and position changed by test\npackage p\nimport \"fmt\"\nconst pi = 3.14 // rough circle\nvar (\n\tx, y, z int = 1, 2, 3\n\tu, v float64\n)\nfunc fibo(n int) {\n\tif n < 2 {\n\t\treturn n /* seed values */\n\t}\n\treturn fibo(n-1) + fibo(n-2)\n}\n"
    let (f, err) = parser::parse_file(fset, "", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.error(err)
    }
    let mutable comment = f.comments[0].list[0]
    let pos = comment.pos()
    if fset.position_for(pos, false).offset != 1 {
        t.common.error("expected offset 1")
    }
    test_comment(t, f, SRC.length(), &ast::Comment { slash: pos, text: "//-style comment" })
    test_comment(t, f, SRC.length(), &ast::Comment { slash: pos, text: "/*-style comment */" })
    test_comment(t, f, SRC.length(), &ast::Comment { slash: pos, text: "/*-style \n comment */" })
    test_comment(t, f, SRC.length(), &ast::Comment { slash: pos, text: "/*-style comment \n\n\n */" })
}

type Visitor = Channel<&ast::Ident>

export function (v: Visitor).visit(n: ast::Node) -> ast::Visitor {
    {
        let (ident, ok) = try_as<&ast::Ident>(n)
        if ok {
            v.send(ident)
        }
    }
    return v
}

// idents is an iterator that returns all idents in f via the result channel.
function idents(f: &ast::File) -> Channel<&ast::Ident> {
    let v = Visitor::new()
    concurrently { function() {
        ast::walk(v, f)
        v.close()
    }() }
    return v
}

// ident_count returns the number of identifiers found in f.
function ident_count(f: &ast::File) -> integer {
    let mutable n = 0
    for _ in idents(f) {
        n += 1
    }
    return n
}

// Verify that the SourcePos mode emits correct //line directives
// by testing that position information for matching identifiers
// is maintained.
export function test_source_pos(mutable t: &testing::T) {
    const SRC = "\npackage p\nimport ( \"go/printer\"; \"math\" )\nconst pi = 3.14; var x = 0\ntype t struct{ x, y, z int; u, v, w float32 }\nfunc (t *t) foo(a, b, c int) int {\n\treturn a*t.x + b*t.y +\n\t\t// two extra lines here\n\t\t// ...\n\t\tc*t.z\n}\n"
    let (f1, mutable err) = parser::parse_file(fset, "src", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable buf = bytes::Buffer {}
    err = (&Config { mode: USE_SPACES | SOURCE_POS, tabwidth: 8 }).fprint(&buf, fset, f1)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable f2: &ast::File = nil
    (f2, err) = parser::parse_file(fset, "", buf.bytes(), parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatalf("%s\n%s", err, buf.bytes())
    }
    let n1 = ident_count(f1)
    let n2 = ident_count(f2)
    if n1 == 0 {
        t.common.fatal("got no idents")
    }
    if n2 != n1 {
        t.common.errorf("got %d idents; want %d", n2, n1)
    }
    let i2range = idents(f2)
    for i1 in idents(f1) {
        let mutable i2 = i2range.receive()
        if i2.name != i1.name {
            t.common.errorf("got ident %s; want %s", i2.name, i1.name)
        }
        let l1 = fset.position(i1.pos()).line
        let l2 = fset.position(i2.pos()).line
        if l2 != l1 {
            t.common.errorf("got line %d; want %d for %s", l2, l1, i1.name)
        }
    }
    if t.common.failed() {
        t.common.logf("\n%s", buf.bytes())
    }
}

// Verify that the SourcePos mode doesn't emit unnecessary //line directives
// before empty lines.
export function test_issue5945(mutable t: &testing::T) {
    const ORIG = "\npackage p   // line 2\nfunc f() {} // line 3\n\nvar x, y, z int\n\n\nfunc g() { // line 8\n}\n"
    const WANT = "//line src.go:2\npackage p\n\n//line src.go:3\nfunc f() {}\n\nvar x, y, z int\n\n//line src.go:8\nfunc g() {\n}\n"
    let (f1, mutable err) = parser::parse_file(fset, "src.go", ORIG, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable buf = bytes::Buffer {}
    err = (&Config { mode: USE_SPACES | SOURCE_POS, tabwidth: 8 }).fprint(&buf, fset, f1)
    if err != nil {
        t.common.fatal(err)
    }
    let got = buf.string()
    if got != WANT {
        t.common.errorf("got:\n%s\nwant:\n%s\n", got, WANT)
    }
}

export function test_issue52605(mutable t: &testing::T) {
    const ORIG = "\npackage p\n\n// Doc\n//\ntype T struct {\n// This is not\n//\ta doc comment.\nX int\n}\n"
    const WANT = "package p\n\n// Doc\ntype T struct {\n\t// This is not\n\t//\ta doc comment.\n\tX int\n}\n"
    let (f, mutable err) = parser::parse_file(fset, "src.go", ORIG, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable buf = bytes::Buffer {}
    err = fprint(&buf, fset, f)
    if err != nil {
        t.common.fatal(err)
    }
    let got = buf.string()
    if got != WANT {
        t.common.errorf("got:\n%s\nwant:\n%s\n", got, WANT)
    }
}

let decls = ["import \"fmt\"", "const pi = 3.1415\nconst e = 2.71828\n\nvar x = pi", "func sum(x, y int) int\t{ return x + y }"]

export function test_decl_lists(mutable t: &testing::T) {
    for src in decls {
        let (file, mutable err) = parser::parse_file(fset, "", "package p;" + src, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            panic(err)
        }
        let mutable buf = bytes::Buffer {}
        err = fprint(&buf, fset, file.decls)
        if err != nil {
            panic(err)
        }
        let out = buf.string()
        if out != src {
            t.common.errorf("\ngot : %q\nwant: %q\n", out, src)
        }
    }
}

let stmts = ["i := 0", "select {}\nvar a, b = 1, 2\nreturn a + b", "go f()\ndefer func() {}()"]

export function test_stmt_lists(mutable t: &testing::T) {
    for src in stmts {
        let (file, mutable err) = parser::parse_file(fset, "", "package p; func _() {" + src + "}", parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            panic(err)
        }
        let mutable buf = bytes::Buffer {}
        err = fprint(&buf, fset, (assert_as<&ast::FuncDecl>(file.decls[0])).body.list)
        if err != nil {
            panic(err)
        }
        let out = buf.string()
        if out != src {
            t.common.errorf("\ngot : %q\nwant: %q\n", out, src)
        }
    }
}

export function test_base_indent(mutable t: &testing::T) {
    t.parallel()
    // The testfile must not contain multi-line raw strings since those
    // are not indented (because their values must not change) and make
    // this test fail.
    const FILENAME = "printer.go"
    let (src, mutable err) = os::read_file(FILENAME)
    if err != nil {
        panic(err)
    }
    let mutable file: &ast::File = nil
    (file, err) = parser::parse_file(fset, FILENAME, src, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        panic(err)
    }
    {
        let mutable indent = 0
        while indent < 4 {
            t.run(fmt::sprint(indent), function(mutable t: &testing::T) {
                t.parallel()
                let mutable buf = bytes::Buffer {}
                (&Config { tabwidth: TABWIDTH, indent: indent }).fprint(&buf, fset, file)
                let lines = bytes::split(buf.bytes(), ['\n'])
                for (i, line) in lines {
                    if line.length() == 0 {
                        continue
                    }
                    let mutable n = 0
                    for (j, b) in line {
                        if b != '\t' {
                            n = j
                            break
                        }
                    }
                    if n < indent {
                        t.common.errorf("line %d: got only %d tabs; want at least %d: %q", i, n, indent, line)
                    }
                }
            })
            indent += 1
        }
    }
}

// test_func_type tests that an ast.FuncType with a nil Params field
// can be printed (per go/ast specification). Test case for issue 3870.
export function test_func_type(mutable t: &testing::T) {
    let src = &ast::File { name: &ast::Ident { name: "p" }, decls: [&ast::FuncDecl { name: &ast::Ident { name: "f" }, type: &ast::FuncType {} }] }
    let mutable buf = bytes::Buffer {}
    {
        let err = fprint(&buf, fset, src)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let got = buf.string()
    const WANT = "package p\n\nfunc f()\n"
    if got != WANT {
        t.common.fatalf("got:\n%s\nwant:\n%s\n", got, WANT)
    }
}

// test_chan_type tests that the tree for <-(<-chan int), without
// ParenExpr, is correctly formatted with parens.
// Test case for issue #63362.
export function test_chan_type(mutable t: &testing::T) {
    let expr = &ast::UnaryExpr { op: token::ARROW, x: &ast::CallExpr { fun: &ast::ChanType { dir: ast::RECV, value: &ast::Ident { name: "int" } }, args: [&ast::Ident { name: "nil" }] } }
    let mutable buf = bytes::Buffer {}
    {
        let err = fprint(&buf, fset, expr)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let got = buf.string()
        let want = "<-(<-chan int)(nil)"
        if got != want {
            t.common.fatalf("got:\n%s\nwant:\n%s\n", got, want)
        }
    }
}

struct LimitWriter {
    remaining: integer,
    err_count: integer,
}

export function (mutable l: &LimitWriter).write(buf: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    n = buf.length()
    if n >= l.remaining {
        n = l.remaining
        err = io::eof
        l.err_count += 1
    }
    l.remaining -= n
    return (n, err)
}

// Test whether the printer stops writing after the first error
export function test_write_errors(mutable t: &testing::T) {
    t.parallel()
    const FILENAME = "printer.go"
    let (src, mutable err) = os::read_file(FILENAME)
    if err != nil {
        panic(err)
    }
    let mutable file: &ast::File = nil
    (file, err) = parser::parse_file(fset, FILENAME, src, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        panic(err)
    }
    {
        let mutable i = 0
        while i < 20 {
            let lw = &LimitWriter { remaining: i }
            let err = (&Config { mode: RAW_FORMAT }).fprint(lw, fset, file)
            if lw.err_count > 1 {
                t.common.fatal("Writes continued after first error returned")
            }
            if (lw.err_count != 0) != (err != nil) {
                t.common.fatal("Expected err when errCount != 0")
            }
            i += 1
        }
    }
}

// test_x is a skeleton test that can be filled in for debugging one-off cases.
// Do not remove.
export function test_x(mutable t: &testing::T) {
    const SRC = "\npackage p\nfunc _() {}\n"
    let (_, err) = format(SRC as [byte], 0)
    if err != nil {
        t.common.error(err)
    }
}

export function test_commented_node(mutable t: &testing::T) {
    const INPUT = "package main\n\nfunc foo() {\n\t// comment inside func\n}\n\n// leading comment\ntype bar int // comment2\n\n"
    const FOO = "func foo() {\n\t// comment inside func\n}"
    const BAR = "// leading comment\ntype bar int\t// comment2\n"
    let fset = token::new_file_set()
    let (f, mutable err) = parser::parse_file(fset, "input.go", INPUT, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable buf = bytes::Buffer {}
    err = fprint(&buf, fset, &CommentedNode { node: f.decls[0], comments: f.comments })
    if err != nil {
        t.common.fatal(err)
    }
    if buf.string() != FOO {
        t.common.errorf("got %q, want %q", buf.string(), FOO)
    }
    buf.reset()
    err = fprint(&buf, fset, &CommentedNode { node: f.decls[1], comments: f.comments })
    if err != nil {
        t.common.fatal(err)
    }
    if buf.string() != BAR {
        t.common.errorf("got %q, want %q", buf.string(), BAR)
    }
}

export function test_issue11151(mutable t: &testing::T) {
    const SRC = "package p\t/*\r/1\r*\r/2*\r\r\r\r/3*\r\r+\r\r/4*/\n"
    let fset = token::new_file_set()
    let (f, mutable err) = parser::parse_file(fset, "", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable buf = bytes::Buffer {}
    fprint(&buf, fset, f)
    let got = buf.string()
    const WANT = "package p\t/*/1*\r/2*\r/3*+/4*/\n"
    if got != WANT {
        t.common.errorf("\ngot : %q\nwant: %q", got, WANT)
    }
    (_, err) = parser::parse_file(fset, "", got, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.errorf("%v\norig: %q\ngot : %q", err, SRC, got)
    }
}

// If a declaration has multiple specifications, a parenthesized
// declaration must be printed even if Lparen is token.NoPos.
export function test_parenthesized_decl(mutable t: &testing::T) {
    // a package with multiple specs in a single declaration
    const SRC = "package p; var ( a float64; b int )"
    let fset = token::new_file_set()
    let (f, mutable err) = parser::parse_file(fset, "", SRC, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable buf = bytes::Buffer {}
    err = fprint(&buf, fset, f)
    if err != nil {
        t.common.fatal(err)
    }
    let original = buf.string()
    {
        let mutable i = 0
        while i != f.decls.length() {
            (assert_as<&ast::GenDecl>(f.decls[i])).lparen = token::NO_POS
            i += 1
        }
    }
    buf.reset()
    err = fprint(&buf, fset, f)
    if err != nil {
        t.common.fatal(err)
    }
    let noparen = buf.string()
    if noparen != original {
        t.common.errorf("got %q, want %q", noparen, original)
    }
}

// Verify that we don't print a newline between "return" and its results, as
// that would incorrectly cause a naked return.
export function test_issue32854(mutable t: &testing::T) {
    let src = "package foo\n\nfunc f() {\n        return Composite{\n                call(),\n        }\n}"
    let fset = token::new_file_set()
    let (file, err) = parser::parse_file(fset, "", src, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        panic(err)
    }
    let fd = assert_as<&ast::FuncDecl>(file.decls[0])
    let mutable ret = assert_as<&ast::ReturnStmt>(fd.body.list[0])
    ret.results[0] = (assert_as<&ast::CompositeLit>(ret.results[0])).elts[0]
    let mutable buf = bytes::Buffer {}
    {
        let err = fprint(&buf, fset, ret)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let want = "return call()"
    {
        let got = buf.string()
        if got != want {
            t.common.fatalf("got %q, want %q", got, want)
        }
    }
}

export function test_source_pos_newline(mutable t: &testing::T) {
    let fname = "foo\nbar/bar.go"
    let src = "package bar"
    let fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, fname, src, parser::PARSE_COMMENTS | parser::ALL_ERRORS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable cfg = &Config { mode: SOURCE_POS, tabwidth: 8 }
    let mutable buf = bytes::Buffer {}
    {
        let err = cfg.fprint(&buf, fset, f)
        if err == nil {
            t.common.errorf("Fprint did not error for source file path containing newline")
        }
    }
    if buf.len() != 0 {
        t.common.errorf("unexpected Fprint output:\n%s", buf.bytes())
    }
}

// test_empty_decl tests that empty decls for const, var, import are printed with
// valid syntax e.g "var ()" instead of just "var", which is invalid and cannot
// be parsed.
export function test_empty_decl(mutable t: &testing::T) {
    for tok in [token::IMPORT, token::CONST, token::TYPE, token::VAR] {
        let mutable buf = bytes::Buffer {}
        fprint(&buf, token::new_file_set(), &ast::GenDecl { tok: tok })
        let got = buf.string()
        let want = tok.string() + " ()"
        if got != want {
            t.common.errorf("got %q, want %q", got, want)
        }
    }
}

// test_issue7195 checks that go/printer does not add an extra level of indentation
// when printing a return statement with multiple multi-line composite literals.
export function test_issue7195(mutable t: &testing::T) {
    const SRC = "package p\ntype T struct{ x int }\nfunc _() (T, *T) {\n\treturn T{\n\t\t\tx: 1,\n\t\t}, &T{\n\t\t\tx: 2,\n\t\t}\n}\n"
    const WANT = "package p\n\ntype T struct{ x int }\n\nfunc _() (T, *T) {\n\treturn T{\n\t\tx: 1,\n\t}, &T{\n\t\tx: 2,\n\t}\n}\n"
    let (got, err) = format(SRC as [byte], 0)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = got as string
        if got != WANT {
            t.common.fatalf("got:\n%s\nwant:\n%s\n", got, WANT)
        }
    }
}
