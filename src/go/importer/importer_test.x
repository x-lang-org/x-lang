// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/importer/importer_test.go
module importer

import go.build
import go.token
import internal.testenv
import io
import os
import strings
import testing

export function test_main(mutable m: &testing::M) {
    build::default.goroot = testenv::goroot(nil)
    os::exit(m.run())
}

export function test_for_compiler(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    const THE_PACKAGE = "math/big"
    let (out, err) = testenv::command(t, testenv::go_tool_path(t), "list", "-export", "-f={{context.Compiler}}:{{.Export}}", THE_PACKAGE).combined_output()
    if err != nil {
        t.common.fatalf("go list %s: %v\n%s", THE_PACKAGE, err, out)
    }
    let export_item = strings::trim_space(out as string)
    let (compiler, target, _) = strings::cut(export_item, ":")
    if compiler == "gccgo" {
        t.common.skip("golang.org/issue/22500")
    }
    let mutable fset = token::new_file_set()
    t.run("LookupDefault", function(mutable t: &testing::T) {
        let imp = for_compiler(fset, compiler, nil)
        let (mutable pkg, mutable err) = imp.import(THE_PACKAGE)
        if err != nil {
            t.common.fatal(err)
        }
        if pkg.path() != THE_PACKAGE {
            t.common.fatalf("Path() = %q, want %q", pkg.path(), THE_PACKAGE)
        }
        let math_big_int = pkg.scope().lookup("Int")
        let posn = fset.position(math_big_int.pos())
        let filename = strings::replace(posn.filename, "$GOROOT", testenv::goroot(t), 1)
        let mutable data: [byte] = nil
        (data, err) = os::read_file(filename)
        if err != nil {
            t.common.fatalf("can't read file containing declaration of math/big.Int: %v", err)
        }
        let lines = strings::split(data as string, "\n")
        if posn.line > lines.length() or not strings::has_prefix(lines[posn.line - 1], "type Int") {
            t.common.fatalf("Object %v position %s does not contain its declaration", math_big_int, posn)
        }
    })
    t.run("LookupCustom", function(mutable t: &testing::T) {
        if true {
            t.common.skip("not supported by GOEXPERIMENT=unified; see go.dev/cl/406319")
        }
        let lookup = function(path: string) -> (io::ReadCloser, Error) {
            if path != "math/bigger" {
                t.common.fatalf("lookup called with unexpected path %q", path)
            }
            let (f, err) = os::open(target)
            if err != nil {
                t.common.fatal(err)
            }
            return (f, nil)
        }
        let imp = for_compiler(fset, compiler, lookup)
        let (mutable pkg, err) = imp.import("math/bigger")
        if err != nil {
            t.common.fatal(err)
        }
        if pkg.path() != "math/bigger" {
            t.common.fatalf("Path() = %q, want %q", pkg.path(), "math/bigger")
        }
    })
}
