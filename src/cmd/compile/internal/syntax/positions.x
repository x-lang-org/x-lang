// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements helper functions for scope position computations.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/positions.go
module syntax

// start_pos returns the start position of n.
export function start_pos(n: Node) -> Pos {
    {
        let mutable m = n
        loop {
            {
                let n = m
                when n is {
                    nil => {
                        panic("nil node")
                    }
                    &File as n => {
                        return make_pos(n.node.pos().base(), 1, 1)
                    }
                    &CompositeLit as n => {
                        if n.type != nil {
                            m = n.type
                            continue
                        }
                        return n.expr.node.pos()
                    }
                    &KeyValueExpr as n => {
                        m = n.key
                    }
                    &SelectorExpr as n => {
                        m = n.x
                    }
                    &IndexExpr as n => {
                        m = n.x
                    }
                    &AssertExpr as n => {
                        m = n.x
                    }
                    &TypeSwitchGuard as n => {
                        if n.lhs != nil {
                            m = n.lhs
                            continue
                        }
                        m = n.x
                    }
                    &Operation as n => {
                        if n.y != nil {
                            m = n.x
                            continue
                        }
                        return n.expr.node.pos()
                    }
                    &CallExpr as n => {
                        m = n.fun
                    }
                    &ListExpr as n => {
                        if n.elem_list.length() > 0 {
                            m = n.elem_list[0]
                            continue
                        }
                        return n.expr.node.pos()
                    }
                    &SendStmt as n => {
                        m = n.chan
                    }
                    &AssignStmt as n => {
                        m = n.lhs
                    }
                    &RangeClause as n => {
                        if n.lhs != nil {
                            m = n.lhs
                            continue
                        }
                        m = n.x
                    }
                    _ => {
                        return n.pos()
                    }
                }
            }
        }
    }
}

// end_pos returns the approximate end position of n in the source.
// For some nodes (*Name, *BasicLit) it returns the position immediately
// following the node; for others (*BlockStmt, *SwitchStmt, etc.) it
// returns the position of the closing '}'; and for some (*ParenExpr)
// the returned position is the end position of the last enclosed
// expression.
// Thus, EndPos should not be used for exact demarcation of the
// end of a node in the source; it is mostly useful to determine
// scope ranges where there is some leeway.
export function end_pos(n: Node) -> Pos {
    {
        let mutable m = n
        loop {
            {
                let n = m
                when n is {
                    nil => {
                        panic("nil node")
                    }
                    &File as n => {
                        return n.eof
                    }
                    &ImportDecl as n => {
                        m = n.path
                    }
                    &ConstDecl as n => {
                        if n.values != nil {
                            m = n.values
                            continue
                        }
                        if n.type != nil {
                            m = n.type
                            continue
                        }
                        {
                            let l = n.name_list.length()
                            if l > 0 {
                                m = n.name_list[l - 1]
                                continue
                            }
                        }
                        return n.decl.node.pos()
                    }
                    &TypeDecl as n => {
                        m = n.type
                    }
                    &VarDecl as n => {
                        if n.values != nil {
                            m = n.values
                            continue
                        }
                        if n.type != nil {
                            m = n.type
                            continue
                        }
                        {
                            let l = n.name_list.length()
                            if l > 0 {
                                m = n.name_list[l - 1]
                                continue
                            }
                        }
                        return n.decl.node.pos()
                    }
                    &FuncDecl as n => {
                        if n.body != nil {
                            m = n.body
                            continue
                        }
                        m = n.type
                    }
                    &BadExpr as n => {
                        return n.expr.node.pos()
                    }
                    &Name as n => {
                        let p = n.expr.node.pos()
                        return make_pos(p.base(), p.line(), p.col() + (n.value.length() as uint))
                    }
                    &BasicLit as n => {
                        let p = n.expr.node.pos()
                        return make_pos(p.base(), p.line(), p.col() + (n.value.length() as uint))
                    }
                    &CompositeLit as n => {
                        return n.rbrace
                    }
                    &KeyValueExpr as n => {
                        m = n.value
                    }
                    &FuncLit as n => {
                        m = n.body
                    }
                    &ParenExpr as n => {
                        m = n.x
                    }
                    &SelectorExpr as n => {
                        m = n.sel
                    }
                    &IndexExpr as n => {
                        m = n.index
                    }
                    &SliceExpr as n => {
                        {
                            let mutable i = n.index.length() - 1
                            while i >= 0 {
                                {
                                    let x = n.index[i]
                                    if x != nil {
                                        m = x
                                        i -= 1
                                        continue
                                    }
                                }
                                i -= 1
                            }
                        }
                        m = n.x
                    }
                    &AssertExpr as n => {
                        m = n.type
                    }
                    &TypeSwitchGuard as n => {
                        m = n.x
                    }
                    &Operation as n => {
                        if n.y != nil {
                            m = n.y
                            continue
                        }
                        m = n.x
                    }
                    &CallExpr as n => {
                        {
                            let l = last_expr(n.arg_list)
                            if l != nil {
                                m = l
                                continue
                            }
                        }
                        m = n.fun
                    }
                    &ListExpr as n => {
                        {
                            let l = last_expr(n.elem_list)
                            if l != nil {
                                m = l
                                continue
                            }
                        }
                        return n.expr.node.pos()
                    }
                    &ArrayType as n => {
                        m = n.elem
                    }
                    &SliceType as n => {
                        m = n.elem
                    }
                    &DotsType as n => {
                        m = n.elem
                    }
                    &StructType as n => {
                        {
                            let l = last_field(n.field_list)
                            if l != nil {
                                m = l
                                continue
                            }
                        }
                        return n.expr.node.pos()
                    }
                    &Field as n => {
                        if n.type != nil {
                            m = n.type
                            continue
                        }
                        m = n.name
                    }
                    &InterfaceType as n => {
                        {
                            let l = last_field(n.method_list)
                            if l != nil {
                                m = l
                                continue
                            }
                        }
                        return n.expr.node.pos()
                    }
                    &FuncType as n => {
                        {
                            let l = last_field(n.result_list)
                            if l != nil {
                                m = l
                                continue
                            }
                        }
                        {
                            let l = last_field(n.param_list)
                            if l != nil {
                                m = l
                                continue
                            }
                        }
                        return n.expr.node.pos()
                    }
                    &MapType as n => {
                        m = n.value
                    }
                    &ChanType as n => {
                        m = n.elem
                    }
                    &EmptyStmt as n => {
                        return n.simple_stmt.stmt.node.pos()
                    }
                    &LabeledStmt as n => {
                        m = n.stmt
                    }
                    &BlockStmt as n => {
                        return n.rbrace
                    }
                    &ExprStmt as n => {
                        m = n.x
                    }
                    &SendStmt as n => {
                        m = n.value
                    }
                    &DeclStmt as n => {
                        {
                            let l = last_decl(n.decl_list)
                            if l != nil {
                                m = l
                                continue
                            }
                        }
                        return n.stmt.node.pos()
                    }
                    &AssignStmt as n => {
                        m = n.rhs
                        if m == nil {
                            let p = end_pos(n.lhs)
                            return make_pos(p.base(), p.line(), p.col() + 2)
                        }
                    }
                    &BranchStmt as n => {
                        if n.label != nil {
                            m = n.label
                            continue
                        }
                        return n.stmt.node.pos()
                    }
                    &CallStmt as n => {
                        m = n.call
                    }
                    &ReturnStmt as n => {
                        if n.results != nil {
                            m = n.results
                            continue
                        }
                        return n.stmt.node.pos()
                    }
                    &IfStmt as n => {
                        if n.else != nil {
                            m = n.else
                            continue
                        }
                        m = n.then
                    }
                    &ForStmt as n => {
                        m = n.body
                    }
                    &SwitchStmt as n => {
                        return n.rbrace
                    }
                    &SelectStmt as n => {
                        return n.rbrace
                    }
                    &RangeClause as n => {
                        m = n.x
                    }
                    &CaseClause as n => {
                        {
                            let l = last_stmt(n.body)
                            if l != nil {
                                m = l
                                continue
                            }
                        }
                        return n.colon
                    }
                    &CommClause as n => {
                        {
                            let l = last_stmt(n.body)
                            if l != nil {
                                m = l
                                continue
                            }
                        }
                        return n.colon
                    }
                    _ => {
                        return n.pos()
                    }
                }
            }
        }
    }
}

function last_decl(list: [Decl]) -> Decl {
    {
        let l = list.length()
        if l > 0 {
            return list[l - 1]
        }
    }
    return nil
}

function last_expr(list: [Expr]) -> Expr {
    {
        let l = list.length()
        if l > 0 {
            return list[l - 1]
        }
    }
    return nil
}

function last_stmt(list: [Stmt]) -> Stmt {
    {
        let l = list.length()
        if l > 0 {
            return list[l - 1]
        }
    }
    return nil
}

function last_field(list: [&Field]) -> &Field {
    {
        let l = list.length()
        if l > 0 {
            return list[l - 1]
        }
    }
    return nil
}
