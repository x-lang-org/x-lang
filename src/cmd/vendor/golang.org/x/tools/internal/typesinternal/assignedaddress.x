// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/assignedaddress.go
module typesinternal

import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"

// is_assigned_or_address_taken reports whether the expression cur denotes a
// variable and appears in a context that assigns it or that takes its address,
// potentially leading to indirect assignment.
// These examples cause IsAssignedOrAddressTaken on the identifier for x to
// return true:
// x = 1
// x++
// x[i] = 1	   (assume x is an array)
// x.a[i] = 1	 (assume x.a is a non-pointer struct field)
// use(&x)
// whereas these cause it to return false:
// y = x
// f(x)
// use(x.a[i])
// use(*x)
// The expression may itself be a compound, for example:
// use(&(*ptr))  => IsAssignedOrAddressTaken("*ptr") = true
// x.a[i] = 1    => IsAssignedOrAddressTaken("x.a")  = true
// _ = x.a[i]    => IsAssignedOrAddressTaken("x.a")  = false
// A variable's declaration is not considered to be an assignment:
// var x int     => IsAssignedOrAddressTaken(x) = false
// x := 1        => IsAssignedOrAddressTaken(x) = false
// TODO(adonovan): revisit the surprising behavior for declarations.
export function is_assigned_or_address_taken(mutable info: &types::Info, mutable cur: inspector::Cursor) -> boolean {
    label 'outer:
    for _range_k in cur.enclosing() {
        cur = _range_k
        when cur.parent_edge_kind() is {
            edge::PAREN_EXPR_X => {
            }
            edge::SELECTOR_EXPR_X => {
                let sel = assert_as<&ast::SelectorExpr>(cur.parent().node())
                {
                    let (mutable seln, ok) = info.selections[sel]
                    if ok {
                        if seln.indirect() {
                            return false
                        }
                        if seln.kind() == types::METHOD_VAL {
                            let mutable sig = assert_as<&types::Signature>(seln.obj().type())
                            if is<&types::Pointer>(sig.recv().type().underlying()) {
                                let mutable t = seln.recv()
                                for idx in seln.index()[..<seln.index().length() - 1] {
                                    t = (assert_as<&types::Struct>(t.underlying())).field(idx).type()
                                }
                                if not is<&types::Pointer>(t.underlying()) {
                                    return true
                                }
                            }
                            return false
                        }
                    }
                }
            }
            edge::INDEX_EXPR_X | edge::SLICE_EXPR_X => {
                if not is<&types::Array>(info.type_of(assert_as<ast::Expr>(cur.node())).underlying()) {
                    return false
                }
            }
            _ => {
                break 'outer
            }
        }
    }
    when cur.parent_edge_kind() is {
        edge::ASSIGN_STMT_LHS => {
            let assign = assert_as<&ast::AssignStmt>(cur.parent().node())
            if assign.tok != token::DEFINE {
                return true
            }
            let id = assert_as<&ast::Ident>(cur.node())
            {
                let (_, ok) = info.uses[id]
                if ok {
                    return true
                }
            }
        }
        edge::RANGE_STMT_KEY | edge::RANGE_STMT_VALUE => {
            let rng = assert_as<&ast::RangeStmt>(cur.parent().node())
            if rng.tok == token::ASSIGN {
                return true
            }
        }
        edge::INC_DEC_STMT_X => {
            return true
        }
        edge::UNARY_EXPR_X => {
            if (assert_as<&ast::UnaryExpr>(cur.parent().node())).op == token::AND {
                return true
            }
        }
    }
    return false
}

function is<T>(x: any) -> boolean {
    let (_, ok) = try_as<T>(x)
    return ok
}
