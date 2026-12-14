// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/ast/import_test.go
module ast_test

import go.ast
import go.parser
import go.token
import testing

export function test_sort_imports_updates_file_imports_field(mutable t: &testing::T) {
    t.run("one import statement", function(mutable t: &testing::T) {
        const SRC = "package test\n\nimport (\n\t\"test\"\n\t\"test\" // test comment\n)\n"
        let fset = token::new_file_set()
        let (f, err) = parser::parse_file(fset, "test.go", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            t.common.fatal(err)
        }
        ast::sort_imports(fset, f)
        let import_decl_spec_count = (assert_as<&ast::GenDecl>(f.decls[0])).specs.length()
        if import_decl_spec_count != 1 {
            t.common.fatalf("len(f.Decls[0].(*ast.GenDecl).Specs) = %v; want = 1", import_decl_spec_count)
        }
        if f.imports.length() != 1 {
            t.common.fatalf("len(f.Imports) = %v; want = 1", f.imports.length())
        }
    })
    t.run("multiple import statements", function(mutable t: &testing::T) {
        const SRC = "package test\n\nimport \"unsafe\"\n\nimport (\n\t\"package\"\n\t\"package\"\n)\n\nimport (\n\t\"test\"\n\t\"test\"\n)\n"
        let fset = token::new_file_set()
        let (f, err) = parser::parse_file(fset, "test.go", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            t.common.fatal(err)
        }
        ast::sort_imports(fset, f)
        for i in 0..<3 {
            let import_decl_spec_count = (assert_as<&ast::GenDecl>(f.decls[i])).specs.length()
            if import_decl_spec_count != 1 {
                t.common.fatalf("len(f.Decls[%v].(*ast.GenDecl).Specs) = %v; want = 1", i, import_decl_spec_count)
            }
        }
        if f.imports.length() != 3 {
            t.common.fatalf("len(f.Imports) = %v; want = 3", f.imports.length())
        }
    })
}

export function test_issue69183(mutable t: &testing::T) {
    const SRC = "package A\nimport (\n\"a\"//a\n\"a\")\n"
    let fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, "test.go", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    ast::sort_imports(fset, f)
}

export function test_sort_imports_same_last_line(mutable t: &testing::T) {
    const SRC = "package A\nimport (\n\"a\"//a\n\"a\")\nfunc a() {}\n"
    let mutable fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, "test.go", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    ast::sort_imports(fset, f)
    let mutable fd = assert_as<&ast::FuncDecl>(f.decls[1])
    let fd_pos = fset.position(fd.pos())
    if fd_pos.column != 1 {
        t.common.errorf("invalid fdPos.Column = %v; want = 1", fd_pos.column)
    }
    if fd_pos.line != 5 {
        t.common.errorf("invalid fdPos.Line = %v; want = 5", fd_pos.line)
    }
}
