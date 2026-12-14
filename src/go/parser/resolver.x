// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/parser/resolver.go
module parser

import fmt
import go.ast
import go.token
import strings

const DEBUG_RESOLVE = false

// resolve_file walks the given file to resolve identifiers within the file
// scope, updating ast.Ident.Obj fields with declaration information.
// If declErr is non-nil, it is used to report declaration errors during
// resolution. tok is used to format position in error messages.
function resolve_file(mutable file: &ast::File, handle: &token::File, decl_err: (token::Pos, string) -> unit) {
    let pkg_scope = ast::new_scope(nil)
    let mutable r = &Resolver { handle: handle, decl_err: decl_err, top_scope: pkg_scope, pkg_scope: pkg_scope, depth: 1 }
    for decl in file.decls {
        ast::walk(r, decl)
    }
    r.close_scope()
    assert(r.top_scope == nil, "unbalanced scopes")
    assert(r.label_scope == nil, "unbalanced label scopes")
    let mutable i = 0
    for ident in r.unresolved {
        assert(ident.obj == unresolved, "object already resolved")
        ident.obj = r.pkg_scope.lookup(ident.name)
        if ident.obj == nil {
            r.unresolved[i] = ident
            i += 1
        } else if DEBUG_RESOLVE {
            let pos = (assert_as<interface { function pos() -> token::Pos }>(ident.obj.decl)).pos()
            r.trace("resolved %s@%v to package object %v", ident.name, ident.pos(), pos)
        }
    }
    file.scope = r.pkg_scope
    file.unresolved = r.unresolved[0..<i]
}

const MAX_SCOPE_DEPTH: integer = 1e3

struct Resolver {
    handle: &token::File,
    decl_err: (token::Pos, string) -> unit,
    pkg_scope: &ast::Scope,
    top_scope: &ast::Scope,
    unresolved: [&ast::Ident],
    depth: integer,
    label_scope: &ast::Scope,
    target_stack: [[&ast::Ident]],
}

function (mutable r: &Resolver).trace(format: string, args: [any]...) {
    fmt::println(strings::repeat(". ", r.depth) + r.sprintf(format, args...))
}

function (mutable r: &Resolver).sprintf(format: string, mutable args: [any]...) -> string {
    for (i, arg) in args {
        when arg is {
            token::Pos as arg => {
                args[i] = r.handle.position(arg)
            }
        }
    }
    return fmt::sprintf(format, args...)
}

function (mutable r: &Resolver).open_scope(pos: token::Pos) {
    r.depth += 1
    if r.depth > MAX_SCOPE_DEPTH {
        panic(Bailout { pos: pos, msg: "exceeded max scope depth during object resolution" })
    }
    if DEBUG_RESOLVE {
        r.trace("opening scope @%v", pos)
    }
    r.top_scope = ast::new_scope(r.top_scope)
}

function (mutable r: &Resolver).close_scope() {
    r.depth -= 1
    if DEBUG_RESOLVE {
        r.trace("closing scope")
    }
    r.top_scope = r.top_scope.outer
}

function (mutable r: &Resolver).open_label_scope() {
    r.label_scope = ast::new_scope(r.label_scope)
    r.target_stack = r.target_stack.appending(nil)
}

function (mutable r: &Resolver).close_label_scope() {
    let n = r.target_stack.length() - 1
    let mutable scope = r.label_scope
    for ident in r.target_stack[n] {
        ident.obj = scope.lookup(ident.name)
        if ident.obj == nil and r.decl_err != nil {
            r.decl_err(ident.pos(), fmt::sprintf("label %s undefined", ident.name))
        }
    }
    r.target_stack = r.target_stack[0..<n]
    r.label_scope = r.label_scope.outer
}

function (mutable r: &Resolver).declare(decl: any, data: any, mutable scope: &ast::Scope, kind: ast::ObjKind, idents: [&ast::Ident]...) {
    for ident in idents {
        if ident.obj != nil {
            panic(fmt::sprintf("%v: identifier %s already declared or resolved", ident.pos(), ident.name))
        }
        let mutable obj = ast::new_obj(kind, ident.name)
        obj.decl = decl
        obj.data = data
        {
            let (_, ok) = try_as<&ast::Ident>(decl)
            if not ok {
                ident.obj = obj
            }
        }
        if ident.name != "_" {
            if DEBUG_RESOLVE {
                r.trace("declaring %s@%v", ident.name, ident.pos())
            }
            {
                let mutable alt = scope.insert(obj)
                if alt != nil and r.decl_err != nil {
                    let mutable prev_decl = ""
                    {
                        let pos = alt.pos()
                        if pos.is_valid() {
                            prev_decl = r.sprintf("\n\tprevious declaration at %v", pos)
                        }
                    }
                    r.decl_err(ident.pos(), fmt::sprintf("%s redeclared in this block%s", ident.name, prev_decl))
                }
            }
        }
    }
}

function (mutable r: &Resolver).short_var_decl(decl: &ast::AssignStmt) {
    let mutable n = 0
    for x in decl.lhs {
        {
            let (mutable ident, is_ident) = try_as<&ast::Ident>(x)
            if is_ident {
                assert(ident.obj == nil, "identifier already declared or resolved")
                let mutable obj = ast::new_obj(ast::VAR, ident.name)
                obj.decl = decl
                ident.obj = obj
                if ident.name != "_" {
                    if DEBUG_RESOLVE {
                        r.trace("declaring %s@%v", ident.name, ident.pos())
                    }
                    {
                        let alt = r.top_scope.insert(obj)
                        if alt != nil {
                            ident.obj = alt
                        } else {
                            n += 1
                        }
                    }
                }
            }
        }
    }
    if n == 0 and r.decl_err != nil {
        r.decl_err(decl.lhs[0].pos(), "no new variables on left side of :=")
    }
}

// The unresolved object is a sentinel to mark identifiers that have been added
// to the list of unresolved identifiers. The sentinel is only used for verifying
// internal consistency.
let unresolved = &ast::Object {}

// If x is an identifier, resolve attempts to resolve x by looking up
// the object it denotes. If no object is found and collectUnresolved is
// set, x is marked as unresolved and collected in the list of unresolved
// identifiers.
function (mutable r: &Resolver).resolve(mutable ident: &ast::Ident, collect_unresolved: boolean) {
    if ident.obj != nil {
        panic(r.sprintf("%v: identifier %s already declared or resolved", ident.pos(), ident.name))
    }
    if ident.name == "_" {
        return
    }
    {
        let mutable s = r.top_scope
        while s != nil {
            {
                let obj = s.lookup(ident.name)
                if obj != nil {
                    if DEBUG_RESOLVE {
                        r.trace("resolved %v:%s to %v", ident.pos(), ident.name, obj)
                    }
                    assert(obj.name != "", "obj with no name")
                    {
                        let (_, ok) = try_as<&ast::Ident>(obj.decl)
                        if not ok {
                            ident.obj = obj
                        }
                    }
                    return
                }
            }
            s = s.outer
        }
    }
    if collect_unresolved {
        ident.obj = unresolved
        r.unresolved = r.unresolved.appending(ident)
    }
}

function (r: &Resolver).walk_exprs(list: [ast::Expr]) {
    for node in list {
        ast::walk(r, node)
    }
}

function (r: &Resolver).walk_lhs(list: [ast::Expr]) {
    for expr in list {
        let expr = ast::unparen(expr)
        {
            let (_, ok) = try_as<&ast::Ident>(expr)
            if not ok and expr != nil {
                ast::walk(r, expr)
            }
        }
    }
}

function (r: &Resolver).walk_stmts(list: [ast::Stmt]) {
    for stmt in list {
        ast::walk(r, stmt)
    }
}

export function (mutable r: &Resolver).visit(node: ast::Node) -> ast::Visitor {
    if DEBUG_RESOLVE and node != nil {
        r.trace("node %T@%v", node, node.pos())
    }
    when node is {
        &ast::Ident as n => {
            r.resolve(n, true)
        }
        &ast::FuncLit as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            r.walk_func_type(n.type)
            r.walk_body(n.body)
        }
        &ast::SelectorExpr as n => {
            ast::walk(r, n.x)
        }
        &ast::StructType as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            r.walk_field_list(n.fields, ast::VAR)
        }
        &ast::FuncType as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            r.walk_func_type(n)
        }
        &ast::CompositeLit as n => {
            if n.type != nil {
                ast::walk(r, n.type)
            }
            for e in n.elts {
                {
                    let (kv, _) = try_as<&ast::KeyValueExpr>(e)
                    if kv != nil {
                        {
                            let (ident, _) = try_as<&ast::Ident>(kv.key)
                            if ident != nil {
                                r.resolve(ident, false)
                            } else {
                                ast::walk(r, kv.key)
                            }
                        }
                        ast::walk(r, kv.value)
                    } else {
                        ast::walk(r, e)
                    }
                }
            }
        }
        &ast::InterfaceType as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            r.walk_field_list(n.methods, ast::FUN)
        }
        &ast::LabeledStmt as n => {
            r.declare(n, nil, r.label_scope, ast::LBL, n.label)
            ast::walk(r, n.stmt)
        }
        &ast::AssignStmt as n => {
            r.walk_exprs(n.rhs)
            if n.tok == token::DEFINE {
                r.short_var_decl(n)
            } else {
                r.walk_exprs(n.lhs)
            }
        }
        &ast::BranchStmt as n => {
            if n.tok != token::FALLTHROUGH and n.label != nil {
                let depth = r.target_stack.length() - 1
                r.target_stack[depth] = r.target_stack[depth].appending(n.label)
            }
        }
        &ast::BlockStmt as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            r.walk_stmts(n.list)
        }
        &ast::IfStmt as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            if n.init != nil {
                ast::walk(r, n.init)
            }
            ast::walk(r, n.cond)
            ast::walk(r, n.body)
            if n.else != nil {
                ast::walk(r, n.else)
            }
        }
        &ast::CaseClause as n => {
            r.walk_exprs(n.list)
            r.open_scope(n.pos())
            defer r.close_scope()
            r.walk_stmts(n.body)
        }
        &ast::SwitchStmt as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            if n.init != nil {
                ast::walk(r, n.init)
            }
            if n.tag != nil {
                if n.init != nil {
                    r.open_scope(n.tag.pos())
                    defer r.close_scope()
                }
                ast::walk(r, n.tag)
            }
            if n.body != nil {
                r.walk_stmts(n.body.list)
            }
        }
        &ast::TypeSwitchStmt as n => {
            if n.init != nil {
                r.open_scope(n.pos())
                defer r.close_scope()
                ast::walk(r, n.init)
            }
            r.open_scope(n.assign.pos())
            defer r.close_scope()
            ast::walk(r, n.assign)
            if n.body != nil {
                r.walk_stmts(n.body.list)
            }
        }
        &ast::CommClause as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            if n.comm != nil {
                ast::walk(r, n.comm)
            }
            r.walk_stmts(n.body)
        }
        &ast::SelectStmt as n => {
            if n.body != nil {
                r.walk_stmts(n.body.list)
            }
        }
        &ast::ForStmt as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            if n.init != nil {
                ast::walk(r, n.init)
            }
            if n.cond != nil {
                ast::walk(r, n.cond)
            }
            if n.post != nil {
                ast::walk(r, n.post)
            }
            ast::walk(r, n.body)
        }
        &ast::RangeStmt as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            ast::walk(r, n.x)
            let mutable lhs: [ast::Expr] = nil
            if n.key != nil {
                lhs = lhs.appending(n.key)
            }
            if n.value != nil {
                lhs = lhs.appending(n.value)
            }
            if lhs.length() > 0 {
                if n.tok == token::DEFINE {
                    let as = &ast::AssignStmt {
                        lhs: lhs,
                        tok: token::DEFINE,
                        tok_pos: n.tok_pos,
                        rhs: [&ast::UnaryExpr { op: token::RANGE, x: n.x }],
                    }
                    r.walk_lhs(lhs)
                    r.short_var_decl(as)
                } else {
                    r.walk_exprs(lhs)
                }
            }
            ast::walk(r, n.body)
        }
        &ast::GenDecl as n => {
            when n.tok is {
                token::CONST | token::VAR => {
                    for (i, spec) in n.specs {
                        let spec = assert_as<&ast::ValueSpec>(spec)
                        let mutable kind = ast::CON
                        if n.tok == token::VAR {
                            kind = ast::VAR
                        }
                        r.walk_exprs(spec.values)
                        if spec.type != nil {
                            ast::walk(r, spec.type)
                        }
                        r.declare(spec, i, r.top_scope, kind, spec.names...)
                    }
                }
                token::TYPE => {
                    for spec in n.specs {
                        let mutable spec = assert_as<&ast::TypeSpec>(spec)
                        r.declare(spec, nil, r.top_scope, ast::TYP, spec.name)
                        if spec.type_params != nil {
                            r.open_scope(spec.pos())
                            defer r.close_scope()
                            r.walk_t_params(spec.type_params)
                        }
                        ast::walk(r, spec.type)
                    }
                }
            }
        }
        &ast::FuncDecl as n => {
            r.open_scope(n.pos())
            defer r.close_scope()
            r.walk_recv(n.recv)
            if n.type.type_params != nil {
                r.walk_t_params(n.type.type_params)
            }
            r.resolve_list(n.type.params)
            r.resolve_list(n.type.results)
            r.declare_list(n.recv, ast::VAR)
            r.declare_list(n.type.params, ast::VAR)
            r.declare_list(n.type.results, ast::VAR)
            r.walk_body(n.body)
            if n.recv == nil and n.name.name != "init" {
                r.declare(n, nil, r.pkg_scope, ast::FUN, n.name)
            }
        }
        _ => {
            return r
        }
    }
    return nil
}

function (mutable r: &Resolver).walk_func_type(typ: &ast::FuncType) {
    r.resolve_list(typ.params)
    r.resolve_list(typ.results)
    r.declare_list(typ.params, ast::VAR)
    r.declare_list(typ.results, ast::VAR)
}

function (r: &Resolver).resolve_list(list: &ast::FieldList) {
    if list == nil {
        return
    }
    for f in list.list {
        if f.type != nil {
            ast::walk(r, f.type)
        }
    }
}

function (mutable r: &Resolver).declare_list(list: &ast::FieldList, kind: ast::ObjKind) {
    if list == nil {
        return
    }
    for f in list.list {
        r.declare(f, nil, r.top_scope, kind, f.names...)
    }
}

function (mutable r: &Resolver).walk_recv(recv: &ast::FieldList) {
    if recv == nil or recv.list.length() == 0 {
        return
    }
    let mutable typ = recv.list[0].type
    {
        let (ptr, ok) = try_as<&ast::StarExpr>(typ)
        if ok {
            typ = ptr.x
        }
    }
    let mutable declare_exprs: [ast::Expr] = nil
    let mutable resolve_exprs: [ast::Expr] = nil
    {
        let typ = typ
        when typ is {
            &ast::IndexExpr as typ => {
                declare_exprs = [typ.index]
                resolve_exprs = resolve_exprs.appending(typ.x)
            }
            &ast::IndexListExpr as typ => {
                declare_exprs = typ.indices
                resolve_exprs = resolve_exprs.appending(typ.x)
            }
            _ => {
                resolve_exprs = resolve_exprs.appending(typ)
            }
        }
    }
    for expr in declare_exprs {
        {
            let (id, _) = try_as<&ast::Ident>(expr)
            if id != nil {
                r.declare(expr, nil, r.top_scope, ast::TYP, id)
            } else {
                resolve_exprs = resolve_exprs.appending(expr)
            }
        }
    }
    for expr in resolve_exprs {
        if expr != nil {
            ast::walk(r, expr)
        }
    }
    for f in recv.list[1..] {
        if f.type != nil {
            ast::walk(r, f.type)
        }
    }
}

function (mutable r: &Resolver).walk_field_list(list: &ast::FieldList, kind: ast::ObjKind) {
    if list == nil {
        return
    }
    r.resolve_list(list)
    r.declare_list(list, kind)
}

// Resolver.walk_t_params is like walkFieldList, but declares type parameters eagerly so
// that they may be resolved in the constraint expressions held in the field
// Type.
function (mutable r: &Resolver).walk_t_params(list: &ast::FieldList) {
    r.declare_list(list, ast::TYP)
    r.resolve_list(list)
}

function (mutable r: &Resolver).walk_body(body: &ast::BlockStmt) {
    if body == nil {
        return
    }
    r.open_label_scope()
    defer r.close_label_scope()
    r.walk_stmts(body.list)
}
