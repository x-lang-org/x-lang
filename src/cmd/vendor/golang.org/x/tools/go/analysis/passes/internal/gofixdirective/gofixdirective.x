// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package gofixdirective searches for and validates go:fix directives. The
// go/analysis/passes/inline package uses findgofix to perform inlining.
// The go/analysis/passes/gofix package uses findgofix to check for problems
// with go:fix directives.
//
// gofixdirective is separate from gofix to avoid depending on refactor/inline,
// which is large.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/internal/gofixdirective/gofixdirective.go
module gofixdirective

import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/astutil" as internalastutil

// A Handler handles language entities with go:fix directives.
export interface Handler {
    function handle_func(_: &ast::FuncDecl)
    function handle_alias(_: &ast::TypeSpec)
    function handle_const(name: &ast::Ident, rhs: &ast::Ident)
}

// find finds functions and constants annotated with an appropriate "//go:fix"
// comment (the syntax proposed by #32816), and calls handler methods for each one.
// h may be nil.
export function find(pass: &analysis::Pass, root: inspector::Cursor, h: Handler) {
    for cur in root.preorder(nil as &ast::FuncDecl, nil as &ast::GenDecl) {
        when cur.node() is {
            &ast::FuncDecl as decl => {
                find_func(decl, h)
            }
            &ast::GenDecl as decl => {
                if decl.tok != token::CONST and decl.tok != token::TYPE {
                    continue
                }
                let decl_inline = has_fix_inline(decl.doc)
                for spec in decl.specs {
                    when spec is {
                        &ast::TypeSpec as spec => {
                            find_alias(pass, spec, decl_inline, h)
                        }
                        &ast::ValueSpec as spec => {
                            find_const(pass, spec, decl_inline, h)
                        }
                    }
                }
            }
        }
    }
}

function find_func(decl: &ast::FuncDecl, h: Handler) {
    if not has_fix_inline(decl.doc) {
        return
    }
    if h != nil {
        h.handle_func(decl)
    }
}

function find_alias(mutable pass: &analysis::Pass, mutable spec: &ast::TypeSpec, decl_inline: boolean, h: Handler) {
    if not decl_inline and not has_fix_inline(spec.doc) {
        return
    }
    if not spec.assign.is_valid() {
        pass.reportf(spec.pos(), "invalid //go:fix inline directive: not a type alias")
        return
    }
    for n in ast::preorder(spec.type) {
        {
            let (ar, ok) = try_as<&ast::ArrayType>(n)
            if ok and ar.len != nil {
                {
                    let (lit, ok) = try_as<&ast::BasicLit>(ast::unparen(ar.len))
                    if ok and lit.kind == token::INT {
                        continue
                    }
                }
                pass.reportf(spec.pos(), "invalid //go:fix inline directive: array types not supported")
                return
            }
        }
    }
    if h != nil {
        h.handle_alias(spec)
    }
}

function find_const(mutable pass: &analysis::Pass, spec: &ast::ValueSpec, decl_inline: boolean, h: Handler) {
    let spec_inline = has_fix_inline(spec.doc)
    if decl_inline or spec_inline {
        for (i, name_ident) in spec.names {
            if i >= spec.values.length() {
                break
            }
            let mutable rhs_ident: &ast::Ident = nil
            {
                let val = spec.values[i]
                when val is {
                    &ast::Ident as val => {
                        if pass.types_info.uses[val] == builtin_iota {
                            pass.reportf(val.pos(), "invalid //go:fix inline directive: const value is iota")
                            return
                        }
                        rhs_ident = val
                    }
                    &ast::SelectorExpr as val => {
                        rhs_ident = val.sel
                    }
                    _ => {
                        pass.reportf(val.pos(), "invalid //go:fix inline directive: const value is not the name of another constant")
                        return
                    }
                }
            }
            if h != nil {
                h.handle_const(name_ident, rhs_ident)
            }
        }
    }
}

// has_fix_inline reports the presence of a "//go:fix inline" directive
// in the comments.
function has_fix_inline(cg: &ast::CommentGroup) -> boolean {
    for d in internalastutil::directives(cg) {
        if d.tool == "go" and d.name == "fix" and d.args == "inline" {
            return true
        }
    }
    return false
}

let builtin_iota = types::universe.lookup("iota")
