// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/ast/walk_test.go
module ast_test

import go.ast
import go.parser
import go.token
import reflect
import slices
import strings
import testing

export function test_preorder_break(t: &testing::T) {
    let src = "package p\ntype T struct {\n\tF int `json:\"f\"` // a field\n}\n"
    let fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, "", src, 0)
    if err != nil {
        panic(err)
    }
    for n in ast::preorder(f) {
        {
            let (id, ok) = try_as<&ast::Ident>(n)
            if ok and id.name == "F" {
                break
            }
        }
    }
}

export function test_preorder_stack(mutable t: &testing::T) {
    const SRC = "package a\nfunc f() {\n\tprint(\"hello\")\n}\nfunc g() {\n\tprint(\"goodbye\")\n\tpanic(\"oops\")\n}\n"
    let fset = token::new_file_set()
    let (f, _) = parser::parse_file(fset, "a.go", SRC, parser::SKIP_OBJECT_RESOLUTION)
    let str = function(n: ast::Node) -> string {
        return strings::trim_prefix(reflect::type_of(n).string(), "*ast.")
    }
    let mutable events: [string] = nil
    let mutable got_stack: [string] = nil
    ast::preorder_stack(f, nil, function(n: ast::Node, stack: [ast::Node]) -> boolean {
        events = events.appending(str(n))
        {
            let (decl, ok) = try_as<&ast::FuncDecl>(n)
            if ok and decl.name.name == "f" {
                return false
            }
        }
        {
            let (lit, ok) = try_as<&ast::BasicLit>(n)
            if ok and lit.value == "\"oops\"" {
                for n in stack {
                    got_stack = got_stack.appending(str(n))
                }
            }
        }
        return true
    })
    let want_events = [
        "File", "Ident", "FuncDecl", "FuncDecl", "Ident", "FuncType", "FieldList", "BlockStmt",
        "ExprStmt", "CallExpr", "Ident", "BasicLit", "ExprStmt", "CallExpr", "Ident", "BasicLit"
    ]
    if not slices::equal(events, want_events) {
        t.common.errorf("PreorderStack events:\ngot:  %s\nwant: %s", events, want_events)
    }
    let want_stack = ["File", "FuncDecl", "BlockStmt", "ExprStmt", "CallExpr"]
    if not slices::equal(got_stack, want_stack) {
        t.common.errorf("PreorderStack stack:\ngot:  %s\nwant: %s", got_stack, want_stack)
    }
}
