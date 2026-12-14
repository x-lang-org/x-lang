// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements a simple printer performance benchmark:
// go test -bench=BenchmarkPrint

// Translated from go1.27.5 src/go/printer/performance_test.go
module printer

import bytes
import go.ast
import go.parser
import go.token
import io
import log
import os
import testing

let mutable file_node: &ast::File = nil

let mutable file_size: int64 = 0

let mutable decl_node: ast::Decl = nil

let mutable decl_size: int64 = 0

function testprint(out: io::Writer, node: ast::Node) {
    {
        let err = (&Config { mode: TAB_INDENT | USE_SPACES | NORMALIZE_NUMBERS, tabwidth: 8, indent: 0 }).fprint(out, fset, node)
        if err != nil {
            log::fatalf("print error: %s", err)
        }
    }
}

// cannot initialize in init because (printer) Fprint launches tasks.
function initialize() {
    const FILENAME = "testdata/parser.go"
    let (src, mutable err) = os::read_file(FILENAME)
    if err != nil {
        log::fatalf("%s", err)
    }
    let mutable file: &ast::File = nil
    (file, err) = parser::parse_file(fset, FILENAME, src, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        log::fatalf("%s", err)
    }
    let mutable buf = bytes::Buffer {}
    testprint(&buf, file)
    if not bytes::equal(buf.bytes(), src) {
        log::fatalf("print error: %s not idempotent", FILENAME)
    }
    file_node = file
    file_size = src.length() as int64
    for decl in file.decls {
        {
            let (mutable decl, ok) = try_as<&ast::GenDecl>(decl)
            if ok and decl.tok == token::VAR {
                decl_node = decl
                decl_size = (fset.position(decl.end()).offset - fset.position(decl.pos()).offset) as int64
                break
            }
        }
    }
}

export function benchmark_print_file(mutable b: &testing::B) {
    if file_node == nil {
        initialize()
    }
    b.report_allocs()
    b.set_bytes(file_size)
    {
        let mutable i = 0
        while i < b.n {
            testprint(io::discard, file_node)
            i += 1
        }
    }
}

export function benchmark_print_decl(mutable b: &testing::B) {
    if decl_node == nil {
        initialize()
    }
    b.report_allocs()
    b.set_bytes(decl_size)
    {
        let mutable i = 0
        while i < b.n {
            testprint(io::discard, decl_node)
            i += 1
        }
    }
}
