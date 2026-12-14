// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements syntax tree walking.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/walk.go
module syntax

import fmt

// inspect traverses an AST in pre-order: it starts by calling f(root);
// root must not be nil. If f returns true, Inspect invokes f recursively
// for each of the non-nil children of root, followed by a call of f(nil).
// See Walk for caveats about shared nodes.
export function inspect(root: Node, f: (Node) -> boolean) {
    walk(root, f as Inspector)
}

type Inspector = (Node) -> boolean

export function (v: Inspector).visit(node: Node) -> Visitor {
    if v(node) {
        return v
    }
    return nil
}

// walk traverses an AST in pre-order: It starts by calling
// v.Visit(node); node must not be nil. If the visitor w returned by
// v.Visit(node) is not nil, Walk is invoked recursively with visitor
// w for each of the non-nil children of node, followed by a call of
// w.Visit(nil).
// Some nodes may be shared among multiple parent nodes (e.g., types in
// field lists such as type T in "a, b, c T"). Such shared nodes are
// walked multiple times.
// TODO(gri) Revisit this design. It may make sense to walk those nodes
// only once. A place where this matters is types2.TestResolveIdents.
export function walk(root: Node, v: Visitor) {
    Walker { v: v }.node(root)
}

// A Visitor's Visit method is invoked for each node encountered by Walk.
// If the result visitor w is not nil, Walk visits each of the children
// of node with the visitor w, followed by a call of w.Visit(nil).
export interface Visitor {
    function visit(node: Node) -> Visitor
}

struct Walker {
    v: Visitor,
}

function (mutable w: Walker).node(n: Node) {
    if n == nil {
        panic("nil node")
    }
    w.v = w.v.visit(n)
    if w.v == nil {
        return
    }
    {
        let n = n
        when n is {
            &File as n => {
                w.node(n.pkg_name)
                w.decl_list(n.decl_list)
            }
            &ImportDecl as n => {
                if n.local_pkg_name != nil {
                    w.node(n.local_pkg_name)
                }
                w.node(n.path)
            }
            &ConstDecl as n => {
                w.name_list(n.name_list)
                if n.type != nil {
                    w.node(n.type)
                }
                if n.values != nil {
                    w.node(n.values)
                }
            }
            &TypeDecl as n => {
                w.node(n.name)
                w.field_list(n.t_param_list)
                w.node(n.type)
            }
            &VarDecl as n => {
                w.name_list(n.name_list)
                if n.type != nil {
                    w.node(n.type)
                }
                if n.values != nil {
                    w.node(n.values)
                }
            }
            &FuncDecl as n => {
                if n.recv != nil {
                    w.node(n.recv)
                }
                w.node(n.name)
                w.field_list(n.t_param_list)
                w.node(n.type)
                if n.body != nil {
                    w.node(n.body)
                }
            }
            &BadExpr => {
            }
            &Name => {
            }
            &BasicLit => {
            }
            &CompositeLit as n => {
                if n.type != nil {
                    w.node(n.type)
                }
                w.expr_list(n.elem_list)
            }
            &KeyValueExpr as n => {
                w.node(n.key)
                w.node(n.value)
            }
            &FuncLit as n => {
                w.node(n.type)
                w.node(n.body)
            }
            &ParenExpr as n => {
                w.node(n.x)
            }
            &SelectorExpr as n => {
                w.node(n.x)
                w.node(n.sel)
            }
            &IndexExpr as n => {
                w.node(n.x)
                w.node(n.index)
            }
            &SliceExpr as n => {
                w.node(n.x)
                for x in n.index {
                    if x != nil {
                        w.node(x)
                    }
                }
            }
            &AssertExpr as n => {
                w.node(n.x)
                w.node(n.type)
            }
            &TypeSwitchGuard as n => {
                if n.lhs != nil {
                    w.node(n.lhs)
                }
                w.node(n.x)
            }
            &Operation as n => {
                w.node(n.x)
                if n.y != nil {
                    w.node(n.y)
                }
            }
            &CallExpr as n => {
                w.node(n.fun)
                w.expr_list(n.arg_list)
            }
            &ListExpr as n => {
                w.expr_list(n.elem_list)
            }
            &ArrayType as n => {
                if n.len != nil {
                    w.node(n.len)
                }
                w.node(n.elem)
            }
            &SliceType as n => {
                w.node(n.elem)
            }
            &DotsType as n => {
                w.node(n.elem)
            }
            &StructType as n => {
                w.field_list(n.field_list)
                for t in n.tag_list {
                    if t != nil {
                        w.node(t)
                    }
                }
            }
            &Field as n => {
                if n.name != nil {
                    w.node(n.name)
                }
                w.node(n.type)
            }
            &InterfaceType as n => {
                w.field_list(n.method_list)
            }
            &FuncType as n => {
                w.field_list(n.param_list)
                w.field_list(n.result_list)
            }
            &MapType as n => {
                w.node(n.key)
                w.node(n.value)
            }
            &ChanType as n => {
                w.node(n.elem)
            }
            &EmptyStmt => {
            }
            &LabeledStmt as n => {
                w.node(n.label)
                w.node(n.stmt)
            }
            &BlockStmt as n => {
                w.stmt_list(n.list)
            }
            &ExprStmt as n => {
                w.node(n.x)
            }
            &SendStmt as n => {
                w.node(n.chan)
                w.node(n.value)
            }
            &DeclStmt as n => {
                w.decl_list(n.decl_list)
            }
            &AssignStmt as n => {
                w.node(n.lhs)
                if n.rhs != nil {
                    w.node(n.rhs)
                }
            }
            &BranchStmt as n => {
                if n.label != nil {
                    w.node(n.label)
                }
            }
            &CallStmt as n => {
                w.node(n.call)
            }
            &ReturnStmt as n => {
                if n.results != nil {
                    w.node(n.results)
                }
            }
            &IfStmt as n => {
                if n.init != nil {
                    w.node(n.init)
                }
                w.node(n.cond)
                w.node(n.then)
                if n.else != nil {
                    w.node(n.else)
                }
            }
            &ForStmt as n => {
                if n.init != nil {
                    w.node(n.init)
                }
                if n.cond != nil {
                    w.node(n.cond)
                }
                if n.post != nil {
                    w.node(n.post)
                }
                w.node(n.body)
            }
            &SwitchStmt as n => {
                if n.init != nil {
                    w.node(n.init)
                }
                if n.tag != nil {
                    w.node(n.tag)
                }
                for s in n.body {
                    w.node(s)
                }
            }
            &SelectStmt as n => {
                for s in n.body {
                    w.node(s)
                }
            }
            &RangeClause as n => {
                if n.lhs != nil {
                    w.node(n.lhs)
                }
                w.node(n.x)
            }
            &CaseClause as n => {
                if n.cases != nil {
                    w.node(n.cases)
                }
                w.stmt_list(n.body)
            }
            &CommClause as n => {
                if n.comm != nil {
                    w.node(n.comm)
                }
                w.stmt_list(n.body)
            }
            _ => {
                panic(fmt::sprintf("internal error: unknown node type %T", n))
            }
        }
    }
    w.v.visit(nil)
}

function (w: Walker).decl_list(list: [Decl]) {
    for n in list {
        w.node(n)
    }
}

function (w: Walker).expr_list(list: [Expr]) {
    for n in list {
        w.node(n)
    }
}

function (w: Walker).stmt_list(list: [Stmt]) {
    for n in list {
        w.node(n)
    }
}

function (w: Walker).name_list(list: [&Name]) {
    for n in list {
        w.node(n)
    }
}

function (w: Walker).field_list(list: [&Field]) {
    for n in list {
        w.node(n)
    }
}
