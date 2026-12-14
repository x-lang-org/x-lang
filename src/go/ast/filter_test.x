// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// To avoid a cyclic dependency with go/parser, this file is in a separate package.

// Translated from go1.27.5 src/go/ast/filter_test.go
module ast_test

import go.ast
import go.format
import go.parser
import go.token
import strings
import testing

const INPUT = "package p\n\ntype t1 struct{}\ntype t2 struct{}\n\nfunc f1() {}\nfunc f1() {}\nfunc f2() {}\n\nfunc (*t1) f1() {}\nfunc (t1) f1() {}\nfunc (t1) f2() {}\n\nfunc (t2) f1() {}\nfunc (t2) f2() {}\nfunc (x *t2) f2() {}\n"

// Calling ast.MergePackageFiles with ast.FilterFuncDuplicates
// keeps a duplicate entry with attached documentation in favor
// of one without, and it favors duplicate entries appearing
// later in the source over ones appearing earlier. This is why
// (*t2).f2 is kept and t2.f2 is eliminated in this test case.
const GOLDEN = "package p\n\ntype t1 struct{}\ntype t2 struct{}\n\nfunc f1() {}\nfunc f2() {}\n\nfunc (t1) f1() {}\nfunc (t1) f2() {}\n\nfunc (t2) f1() {}\n\nfunc (x *t2) f2() {}\n"

export function test_filter_duplicates(mutable t: &testing::T) {
    let fset = token::new_file_set()
    let (file, mutable err) = parser::parse_file(fset, "", INPUT, 0)
    if err != nil {
        t.common.fatal(err)
    }
    let files = { "": file }
    let mutable pkg: &ast::Package = nil
    (pkg, err) = ast::new_package(fset, files, nil, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let merged = ast::merge_package_files(pkg, ast::FILTER_FUNC_DUPLICATES)
    let mutable buf = strings::Builder {}
    {
        let err = format::node(&buf, fset, merged)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let output = buf.string()
    if output != GOLDEN {
        t.common.errorf("incorrect output:\n%s", output)
    }
}
