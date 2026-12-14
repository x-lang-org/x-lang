// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/eval.go
module types

import fmt
import go.ast
import go.parser
import go.token

// eval returns the type and, if constant, the value for the
// expression expr, evaluated at position pos of package pkg,
// which must have been derived from type-checking an AST with
// complete position information relative to the provided file
// set.
// The meaning of the parameters fset, pkg, and pos is the
// same as in `check_expr`. An error is returned if expr cannot
// be parsed successfully, or the resulting expr AST cannot be
// type-checked.
export function eval(fset: &token::FileSet, pkg: &Package, pos: token::Pos, expr: string) -> (TypeAndValue, Error) {
    let mutable err: Error = nil
    let mutable node: ast::Expr = nil
    (node, err) = parser::parse_expr_from(fset, "eval", expr, 0)
    if err != nil {
        return (TypeAndValue {}, err)
    }
    let info = &Info { types: ({ast::Expr: TypeAndValue})::new() }
    err = check_expr(fset, pkg, pos, node, info)
    return (info.types[node], err)
}

// check_expr type checks the expression expr as if it had appeared at position
// pos of package pkg. `Type` information about the expression is recorded in
// info. The expression may be an identifier denoting an uninstantiated generic
// function or type.
// If pkg == nil, the `universe` scope is used and the provided
// position pos is ignored. If pkg != nil, and pos is invalid,
// the package scope is used. Otherwise, pos must belong to the
// package.
// An error is returned if pos is not within the package or
// if the node cannot be type-checked.
// Note: `eval` and CheckExpr should not be used instead of running Check
// to compute types and values, but in addition to Check, as these
// functions ignore the context in which an expression is used (e.g., an
// assignment). Thus, top-level untyped constants will return an
// untyped type rather than the respective context-specific type.
export function check_expr(mutable fset: &token::FileSet, pkg: &Package, mutable pos: token::Pos, expr: ast::Expr, info: &Info) -> Error {
    let mutable err: Error = nil
    let mutable scope: &Scope = nil
    if pkg == nil {
        scope = universe
        pos = nopos
    } else if not pos.is_valid() {
        scope = pkg.scope_field
    } else {
        for fscope in pkg.scope_field.children_field {
            {
                scope = fscope.innermost(pos)
                if scope != nil {
                    break
                }
            }
        }
        if scope == nil or DEBUG {
            let mutable s = scope
            while s != nil and s != pkg.scope_field {
                s = s.parent_field
            }
            if s == nil {
                return fmt::errorf("no position %s found in package %s", fset.position(pos), pkg.name_field)
            }
        }
    }
    let mutable check = new_checker(nil, fset, pkg, info)
    check.environment.scope = scope
    check.environment.expr_pos = pos
    defer check.handle_bailout(&err)
    let mutable x = Operand {}
    check.raw_expr(nil, &x, expr, nil, true)
    check.process_delayed(0)
    check.record_untyped()
    return nil
}
