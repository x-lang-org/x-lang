// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package bools defines an Analyzer that detects common mistakes
// involving boolean operators.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/bools/bools.go
module bools

import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typesinternal"

export const DOC = "check for common mistakes involving boolean operators"

export let analyzer = &analysis::Analyzer {
    name: "bools",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/bools",
    requires: [inspect::analyzer],
    run: run,
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::BinaryExpr]
    let seen = ({&ast::BinaryExpr: boolean})::new()
    inspect.preorder(node_filter, function(n: ast::Node) {
        let e = assert_as<&ast::BinaryExpr>(n)
        if seen[e] {
            return
        }
        let mutable op = BoolOp {}
        when e.op is {
            token::LOR => {
                op = or_else
            }
            token::LAND => {
                op = and_also
            }
            _ => {
                return
            }
        }
        let comm = op.commutative_sets(pass.types_info, e, seen)
        for exprs in comm {
            op.check_redundant(pass, exprs)
            op.check_suspect(pass, exprs)
        }
    })
    return (nil, nil)
}

struct BoolOp {
    name: string,
    tok: token::Token,
    bad_eq: token::Token,
}

let or_else = BoolOp { name: "or", tok: token::LOR, bad_eq: token::NEQ }

let and_also = BoolOp { name: "and", tok: token::LAND, bad_eq: token::EQL }

// BoolOp.commutative_sets returns all side effect free sets of
// expressions in e that are connected by op.
// For example, given 'a || b || f() || c || d' with the or op,
// commutativeSets returns {{b, a}, {d, c}}.
// commutativeSets adds any expanded BinaryExprs to seen.
function (op: BoolOp).commutative_sets(info: &types::Info, e: &ast::BinaryExpr, seen: {&ast::BinaryExpr: boolean}) -> [[ast::Expr]] {
    let exprs = op.split(e, seen)
    let mutable i = 0
    let mutable sets: [[ast::Expr]] = nil
    {
        let mutable j = 0
        while j <= exprs.length() {
            if j == exprs.length() or not typesinternal::no_effects(info, exprs[j]) {
                if i < j {
                    sets = sets.appending(exprs[i..<j])
                }
                i = j + 1
            }
            j += 1
        }
    }
    return sets
}

// BoolOp.check_redundant checks for expressions of the form
// e && e
// e || e
// Exprs must contain only side effect free expressions.
function (op: BoolOp).check_redundant(mutable pass: &analysis::Pass, exprs: [ast::Expr]) {
    let mutable seen = ({string: boolean})::new()
    for e in exprs {
        let efmt = astutil::format(pass.fset, e)
        if seen[efmt] {
            pass.report_rangef(e, "redundant %s: %s %s %s", op.name, efmt, op.tok, efmt)
        } else {
            seen[efmt] = true
        }
    }
}

// BoolOp.check_suspect checks for expressions of the form
// x != c1 || x != c2
// x == c1 && x == c2
// where c1 and c2 are constant expressions.
// If c1 and c2 are the same then it's redundant;
// if c1 and c2 are different then it's always true or always false.
// Exprs must contain only side effect free expressions.
function (op: BoolOp).check_suspect(mutable pass: &analysis::Pass, exprs: [ast::Expr]) {
    let mutable seen = ({string: string})::new()
    for e in exprs {
        let (bin, ok) = try_as<&ast::BinaryExpr>(e)
        if not ok or bin.op != op.bad_eq {
            continue
        }
        let mutable x: ast::Expr = nil
        when {
            pass.types_info.types[bin.y].value != nil => {
                x = bin.x
            }
            pass.types_info.types[bin.x].value != nil => {
                x = bin.y
            }
            _ => {
                continue
            }
        }
        let xfmt = astutil::format(pass.fset, x)
        let efmt = astutil::format(pass.fset, e)
        {
            let (prev, found) = seen[xfmt]
            if found {
                if efmt != prev {
                    pass.report_rangef(e, "suspect %s: %s %s %s", op.name, efmt, op.tok, prev)
                }
            } else {
                seen[xfmt] = efmt
            }
        }
    }
}

// BoolOp.split returns a slice of all subexpressions in e that are connected by op.
// For example, given 'a || (b || c) || d' with the or op,
// split returns []{d, c, b, a}.
// seen[e] is already true; any newly processed exprs are added to seen.
function (op: BoolOp).split(mutable e: ast::Expr, mutable seen: {&ast::BinaryExpr: boolean}) -> [ast::Expr] {
    let mutable exprs: [ast::Expr] = nil
    loop {
        e = ast::unparen(e)
        {
            let (b, ok) = try_as<&ast::BinaryExpr>(e)
            if ok and b.op == op.tok {
                seen[b] = true
                exprs = exprs.extend(op.split(b.y, seen))
                e = b.x
            } else {
                exprs = exprs.appending(e)
                break
            }
        }
    }
    return exprs
}
