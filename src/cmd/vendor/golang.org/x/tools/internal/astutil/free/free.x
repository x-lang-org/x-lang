// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package free defines utilities for computing the free variables of
// a syntax tree without type information. This is inherently
// heuristic because of the T{f: x} ambiguity, in which f may or may
// not be a lexical reference depending on whether T is a struct type.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/astutil/free/free.go
module free

import go.ast
import go.token

// names computes an approximation to the set of free names of the AST
// at node n based solely on syntax.
// In the absence of composite literals, the set of free names is exact. Composite
// literals introduce an ambiguity that can only be resolved with type information:
// whether F is a field name or a value in `T{F: ...}`.
// If includeComplitIdents is true, this function conservatively assumes
// T is not a struct type, so freeishNames overapproximates: the resulting
// set may contain spurious entries that are not free lexical references
// but are references to struct fields.
// If includeComplitIdents is false, this function assumes that T *is*
// a struct type, so freeishNames underapproximates: the resulting set
// may omit names that are free lexical references.
// TODO(adonovan): includeComplitIdents is a crude hammer: the caller
// may have partial or heuristic information about whether a given T
// is struct type. Replace includeComplitIdents with a hook to query
// the caller.
// The code is based on go/parser.resolveFile, but heavily simplified. Crucial
// differences are:
// - Instead of resolving names to their objects, this function merely records
// whether they are free.
// - Labels are ignored: they do not refer to values.
// - This is never called on ImportSpecs, so the function panics if it sees one.
export function names(n: ast::Node, include_complit_idents: boolean) -> {string: boolean} {
    let mutable v = &FreeVisitor { free: ({string: boolean})::new(), include_complit_idents: include_complit_idents }
    v.open_scope()
    ast::walk(v, n)
    v.close_scope()
    if v.scope != nil {
        panic("unbalanced scopes")
    }
    return v.free
}

// A freeVisitor holds state for a free-name analysis.
struct FreeVisitor {
    scope: &Scope,
    free: {string: boolean},
    include_complit_idents: boolean,
}

// Scope contains all the names defined in a lexical scope.
// It is like ast.Scope, but without deprecation warnings.
struct Scope {
    names: {string: boolean},
    outer: &Scope,
}

function (mutable s: &Scope).defined(name: string) -> boolean {
    while s != nil {
        if s.names[name] {
            return true
        }
        s = s.outer
    }
    return false
}

export function (mutable v: &FreeVisitor).visit(n: ast::Node) -> ast::Visitor {
    when n is {
        &ast::Ident as n => {
            v.use(n)
        }
        &ast::FuncLit as n => {
            v.open_scope()
            defer v.close_scope()
            v.walk_func_type(nil, n.type)
            v.walk_body(n.body)
        }
        &ast::SelectorExpr as n => {
            v.walk(n.x)
        }
        &ast::StructType as n => {
            v.open_scope()
            defer v.close_scope()
            v.walk_field_list(n.fields)
        }
        &ast::FuncType as n => {
            v.open_scope()
            defer v.close_scope()
            v.walk_func_type(nil, n)
        }
        &ast::CompositeLit as n => {
            v.walk(n.type)
            for e in n.elts {
                {
                    let (kv, _) = try_as<&ast::KeyValueExpr>(e)
                    if kv != nil {
                        {
                            let (ident, _) = try_as<&ast::Ident>(kv.key)
                            if ident != nil {
                                if v.include_complit_idents {
                                    v.use(ident)
                                }
                            } else {
                                v.walk(kv.key)
                            }
                        }
                        v.walk(kv.value)
                    } else {
                        v.walk(e)
                    }
                }
            }
        }
        &ast::InterfaceType as n => {
            v.open_scope()
            defer v.close_scope()
            v.walk_field_list(n.methods)
        }
        &ast::AssignStmt as n => {
            walk_slice(v, n.rhs)
            if n.tok == token::DEFINE {
                v.short_var_decl(n.lhs)
            } else {
                walk_slice(v, n.lhs)
            }
        }
        &ast::LabeledStmt as n => {
            v.walk(n.stmt)
        }
        &ast::BranchStmt => {
        }
        &ast::BlockStmt as n => {
            v.open_scope()
            defer v.close_scope()
            walk_slice(v, n.list)
        }
        &ast::IfStmt as n => {
            v.open_scope()
            defer v.close_scope()
            v.walk(n.init)
            v.walk(n.cond)
            v.walk(n.body)
            v.walk(n.else)
        }
        &ast::CaseClause as n => {
            walk_slice(v, n.list)
            v.open_scope()
            defer v.close_scope()
            walk_slice(v, n.body)
        }
        &ast::SwitchStmt as n => {
            v.open_scope()
            defer v.close_scope()
            v.walk(n.init)
            v.walk(n.tag)
            v.walk_body(n.body)
        }
        &ast::TypeSwitchStmt as n => {
            v.open_scope()
            defer v.close_scope()
            if n.init != nil {
                v.walk(n.init)
            }
            v.walk(n.assign)
            v.walk_body(n.body)
        }
        &ast::CommClause as n => {
            v.open_scope()
            defer v.close_scope()
            v.walk(n.comm)
            walk_slice(v, n.body)
        }
        &ast::SelectStmt as n => {
            v.walk_body(n.body)
        }
        &ast::ForStmt as n => {
            v.open_scope()
            defer v.close_scope()
            v.walk(n.init)
            v.walk(n.cond)
            v.walk(n.post)
            v.walk(n.body)
        }
        &ast::RangeStmt as n => {
            v.open_scope()
            defer v.close_scope()
            v.walk(n.x)
            let mutable lhs: [ast::Expr] = nil
            if n.key != nil {
                lhs = lhs.appending(n.key)
            }
            if n.value != nil {
                lhs = lhs.appending(n.value)
            }
            if lhs.length() > 0 {
                if n.tok == token::DEFINE {
                    v.short_var_decl(lhs)
                } else {
                    walk_slice(v, lhs)
                }
            }
            v.walk(n.body)
        }
        &ast::GenDecl as n => {
            when n.tok is {
                token::CONST | token::VAR => {
                    for spec in n.specs {
                        let spec = assert_as<&ast::ValueSpec>(spec)
                        walk_slice(v, spec.values)
                        v.walk(spec.type)
                        v.declare(spec.names...)
                    }
                }
                token::TYPE => {
                    for spec in n.specs {
                        let spec = assert_as<&ast::TypeSpec>(spec)
                        v.declare(spec.name)
                        if spec.type_params != nil {
                            v.open_scope()
                            defer v.close_scope()
                            v.walk_type_params(spec.type_params)
                        }
                        v.walk(spec.type)
                    }
                }
                token::IMPORT => {
                    panic("encountered import declaration in free analysis")
                }
            }
        }
        &ast::FuncDecl as n => {
            if n.recv == nil and n.name.name != "init" {
                v.declare(n.name)
            }
            v.open_scope()
            defer v.close_scope()
            v.walk_type_params(n.type.type_params)
            v.walk_func_type(n.recv, n.type)
            v.walk_body(n.body)
        }
        _ => {
            return v
        }
    }
    return nil
}

function (mutable v: &FreeVisitor).open_scope() {
    v.scope = &Scope { names: ({string: boolean})::new(), outer: v.scope }
}

function (mutable v: &FreeVisitor).close_scope() {
    v.scope = v.scope.outer
}

function (v: &FreeVisitor).walk(n: ast::Node) {
    if n != nil {
        ast::walk(v, n)
    }
}

function (mutable v: &FreeVisitor).walk_func_type(recv: &ast::FieldList, typ: &ast::FuncType) {
    v.walk_recv_field_type(recv)
    v.walk_field_types(typ.params)
    v.walk_field_types(typ.results)
    v.declare_field_names(recv)
    v.declare_field_names(typ.params)
    v.declare_field_names(typ.results)
}

// A receiver field is not like a param or result field because
// "func (recv R[T]) method()" uses R but declares T.
function (mutable v: &FreeVisitor).walk_recv_field_type(list: &ast::FieldList) {
    if list == nil {
        return
    }
    for f in list.list {
        let mutable typ = f.type
        {
            let (ptr, ok) = try_as<&ast::StarExpr>(typ)
            if ok {
                typ = ptr.x
            }
        }
        let mutable base: ast::Expr = nil
        let mutable indices: [ast::Expr] = nil
        {
            let typ = typ
            when typ is {
                &ast::IndexExpr as typ => {
                    (base, indices) = (typ.x, [typ.index])
                }
                &ast::IndexListExpr as typ => {
                    (base, indices) = (typ.x, typ.indices)
                }
                _ => {
                    base = typ
                }
            }
        }
        for expr in indices {
            {
                let (id, ok) = try_as<&ast::Ident>(expr)
                if ok {
                    v.declare(id)
                }
            }
        }
        v.walk(base)
    }
}

// FreeVisitor.walk_type_params is like walkFieldList, but declares type parameters eagerly so
// that they may be resolved in the constraint expressions held in the field
// Type.
function (mutable v: &FreeVisitor).walk_type_params(list: &ast::FieldList) {
    v.declare_field_names(list)
    v.walk_field_types(list)
}

function (v: &FreeVisitor).walk_body(body: &ast::BlockStmt) {
    if body == nil {
        return
    }
    walk_slice(v, body.list)
}

function (mutable v: &FreeVisitor).walk_field_list(list: &ast::FieldList) {
    if list == nil {
        return
    }
    v.walk_field_types(list)
    v.declare_field_names(list)
}

function (mutable v: &FreeVisitor).short_var_decl(lhs: [ast::Expr]) {
    for x in lhs {
        {
            let (id, ok) = try_as<&ast::Ident>(x)
            if ok {
                v.declare(id)
            }
        }
    }
}

function walk_slice<S: [E], E: ast::Node>(mutable r: &FreeVisitor, list: S) {
    for e in list {
        r.walk(e)
    }
}

// FreeVisitor.walk_field_types resolves the types of the walkFieldTypes in list.
// The companion method declareFieldList declares the names of the walkFieldTypes.
function (mutable v: &FreeVisitor).walk_field_types(list: &ast::FieldList) {
    if list != nil {
        for f in list.list {
            v.walk(f.type)
        }
    }
}

// FreeVisitor.declare_field_names declares the names of the fields in list.
// (Names in a FieldList always establish new bindings.)
// The companion method resolveFieldList resolves the types of the fields.
function (mutable v: &FreeVisitor).declare_field_names(list: &ast::FieldList) {
    if list != nil {
        for f in list.list {
            v.declare(f.names...)
        }
    }
}

// FreeVisitor.use marks ident as free if it is not in scope.
function (mutable v: &FreeVisitor).use(ident: &ast::Ident) {
    {
        let s = ident.name
        if s != "_" and not v.scope.defined(s) {
            v.free[s] = true
        }
    }
}

// FreeVisitor.declare adds each non-blank ident to the current scope.
function (mutable v: &FreeVisitor).declare(idents: [&ast::Ident]...) {
    for id in idents {
        if id.name != "_" {
            v.scope.names[id.name] = true
        }
    }
}
