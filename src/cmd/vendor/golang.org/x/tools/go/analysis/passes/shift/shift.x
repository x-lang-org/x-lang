// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package shift defines an Analyzer that checks for shifts that exceed
// the width of an integer.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/shift/shift.go
module shift

import go.ast
import go.constant
import go.token
import go.types
import math
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typeparams"

export const DOC = "check for shifts that equal or exceed the width of the integer"

export let analyzer = &analysis::Analyzer {
    name: "shift",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/shift",
    requires: [inspect::analyzer],
    run: run,
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let dead = ({ast::Node: boolean})::new()
    let mutable node_filter: [ast::Node] = [nil as &ast::IfStmt, nil as &ast::SwitchStmt]
    inspect.preorder(node_filter, function(n: ast::Node) {
        update_dead(pass.types_info, dead, n)
    })
    node_filter = [nil as &ast::AssignStmt, nil as &ast::BinaryExpr]
    inspect.preorder(node_filter, function(node: ast::Node) {
        if dead[node] {
            return
        }
        when node is {
            &ast::BinaryExpr as node => {
                if node.op == token::SHL or node.op == token::SHR {
                    check_long_shift(pass, node, node.x, node.y)
                }
            }
            &ast::AssignStmt as node => {
                if node.lhs.length() != 1 or node.rhs.length() != 1 {
                    return
                }
                if node.tok == token::SHL_ASSIGN or node.tok == token::SHR_ASSIGN {
                    check_long_shift(pass, node, node.lhs[0], node.rhs[0])
                }
            }
        }
    })
    return (nil, nil)
}

// check_long_shift checks if shift or shift-assign operations shift by more than
// the length of the underlying variable.
function check_long_shift(mutable pass: &analysis::Pass, node: ast::Node, x: ast::Expr, y: ast::Expr) {
    if pass.types_info.types[x].value != nil {
        return
    }
    let v = pass.types_info.types[y].value
    if v == nil {
        return
    }
    let u = constant::to_int(v)
    let (amt, ok) = constant::int64_val(u)
    if not ok {
        return
    }
    let t = pass.types_info.types[x].type
    if t == nil {
        return
    }
    let mutable structural_types: [types::Type] = nil
    {
        let t = types::unalias(t)
        when t is {
            &types::TypeParam as t => {
                let (terms, err) = typeparams::structural_terms(t)
                if err != nil {
                    return
                }
                for term in terms {
                    structural_types = structural_types.appending(term.type())
                }
            }
            _ => {
                structural_types = structural_types.appending(t)
            }
        }
    }
    let mutable sizes = ({int64: struct {}})::new()
    for t in structural_types {
        let size = 8 * pass.types_sizes.sizeof(t)
        sizes[size] = struct {}
    }
    let mutable min_size = math::MAX_INT64 as int64
    for size in sizes.keys() {
        if size < min_size {
            min_size = size
        }
    }
    if amt >= min_size {
        let ident = astutil::format(pass.fset, x)
        let mutable qualifier = ""
        if sizes.length() > 1 {
            qualifier = "may be "
        }
        pass.report_rangef(node, "%s (%s%d bits) too small for shift of %d", ident, qualifier, min_size, amt)
    }
}
