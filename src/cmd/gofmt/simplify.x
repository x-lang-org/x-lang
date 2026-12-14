// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/gofmt/simplify.go
module main

import go.ast
import go.token
import reflect

struct Simplifier {}

export function (s: Simplifier).visit(node: ast::Node) -> ast::Visitor {
    when node is {
        &ast::CompositeLit as n => {
            let mutable outer = n
            let mutable key_type: ast::Expr = nil
            let mutable elt_type: ast::Expr = nil
            when outer.type is {
                &ast::ArrayType as typ => {
                    elt_type = typ.elt
                }
                &ast::MapType as typ => {
                    key_type = typ.key
                    elt_type = typ.value
                }
            }
            if elt_type != nil {
                let mutable ktyp = reflect::Value {}
                if key_type != nil {
                    ktyp = reflect::value_of(key_type)
                }
                let typ = reflect::value_of(elt_type)
                for (i, x) in outer.elts {
                    let mutable px = &outer.elts[i]
                    {
                        let (mutable t, ok) = try_as<&ast::KeyValueExpr>(x)
                        if ok {
                            if key_type != nil {
                                s.simplify_literal(ktyp, key_type, t.key, &t.key)
                            }
                            x = t.value
                            px = &t.value
                        }
                    }
                    s.simplify_literal(typ, elt_type, x, px)
                }
                return nil
            }
        }
        &ast::SliceExpr as n => {
            if n.max != nil {
                break
            }
            {
                let (s, _) = try_as<&ast::Ident>(n.x)
                if s != nil {
                    {
                        let (call, _) = try_as<&ast::CallExpr>(n.high)
                        if call != nil and call.args.length() == 1 and not call.ellipsis.is_valid() {
                            {
                                let (fun, _) = try_as<&ast::Ident>(call.fun)
                                if fun != nil and fun.name == "len" {
                                    {
                                        let (arg, _) = try_as<&ast::Ident>(call.args[0])
                                        if arg != nil and arg.name == s.name {
                                            n.high = nil
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        &ast::RangeStmt as n => {
            if is_blank(n.value) {
                n.value = nil
            }
            if is_blank(n.key) and n.value == nil {
                n.key = nil
            }
        }
    }
    return s
}

function (s: Simplifier).simplify_literal(typ: reflect::Value, ast_type: ast::Expr, x: ast::Expr, mutable px: &ast::Expr) {
    ast::walk(s, x)
    {
        let (mutable inner, ok) = try_as<&ast::CompositeLit>(x)
        if ok {
            if match(nil, typ, reflect::value_of(inner.type)) {
                inner.type = nil
            }
        }
    }
    {
        let (ptr, ok) = try_as<&ast::StarExpr>(ast_type)
        if ok {
            {
                let (addr, ok) = try_as<&ast::UnaryExpr>(x)
                if ok and addr.op == token::AND {
                    {
                        let (mutable inner, ok) = try_as<&ast::CompositeLit>(addr.x)
                        if ok {
                            if match(nil, reflect::value_of(ptr.x), reflect::value_of(inner.type)) {
                                inner.type = nil
                                *px = inner
                            }
                        }
                    }
                }
            }
        }
    }
}

function is_blank(x: ast::Expr) -> boolean {
    let (ident, ok) = try_as<&ast::Ident>(x)
    return ok and ident.name == "_"
}

function simplify(f: &ast::File) {
    remove_empty_decl_groups(f)
    let s = Simplifier {}
    ast::walk(s, f)
}

function remove_empty_decl_groups(mutable f: &ast::File) {
    let mutable i = 0
    for d in f.decls {
        {
            let (g, ok) = try_as<&ast::GenDecl>(d)
            if not ok or not is_empty(f, g) {
                f.decls[i] = d
                i += 1
            }
        }
    }
    f.decls = f.decls[..<i]
}

function is_empty(f: &ast::File, mutable g: &ast::GenDecl) -> boolean {
    if g.doc != nil or g.specs != nil {
        return false
    }
    for c in f.comments {
        if g.pos() <= c.pos() and c.end() <= g.end() {
            return false
        }
    }
    return true
}
