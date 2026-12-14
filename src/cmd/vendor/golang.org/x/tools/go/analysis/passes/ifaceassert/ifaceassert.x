// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/ifaceassert/ifaceassert.go
module ifaceassert

import embed as _
import go.ast
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/typeparams"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "ifaceassert",
    doc: analyzerutil::must_extract_doc(doc, "ifaceassert"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/ifaceassert",
    requires: [inspect::analyzer],
    run: run,
}

// assertable_to checks whether interface v can be asserted into t. It returns
// nil on success, or the first conflicting method on failure.
function assertable_to(mutable free: &typeparams::Free, v: types::Type, t: types::Type) -> &types::Func {
    if t == nil or v == nil {
        return nil
    }
    let (v_1, _) = try_as<&types::Interface>(v.underlying())
    let (t_1, _) = try_as<&types::Interface>(t.underlying())
    if v_1 == nil or t_1 == nil {
        return nil
    }
    if free.has(v_1) or free.has(t_1) {
        return nil
    }
    {
        let (f, wrong_type) = types::missing_method(v_1, t_1, false)
        if wrong_type {
            return f
        }
    }
    return nil
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::TypeAssertExpr, nil as &ast::TypeSwitchStmt]
    let mutable free = typeparams::Free {}
    inspect.preorder(node_filter, function(n: ast::Node) {
        let mutable assert: &ast::TypeAssertExpr = nil
        let mutable targets: [ast::Expr] = nil
        when n is {
            &ast::TypeAssertExpr as n => {
                if n.type == nil {
                    return
                }
                assert = n
                targets = targets.appending(n.type)
            }
            &ast::TypeSwitchStmt as n => {
                when n.assign is {
                    &ast::ExprStmt as t => {
                        assert = assert_as<&ast::TypeAssertExpr>(t.x)
                    }
                    &ast::AssignStmt as t => {
                        assert = assert_as<&ast::TypeAssertExpr>(t.rhs[0])
                    }
                }
                for c in n.body.list {
                    targets = targets.extend((assert_as<&ast::CaseClause>(c)).list)
                }
            }
        }
        let v = pass.types_info.type_of(assert.x)
        for target in targets {
            let t = pass.types_info.type_of(target)
            {
                let mutable f = assertable_to(&free, v, t)
                if f != nil {
                    pass.reportf(target.pos(), "impossible type assertion: no type can implement both %v and %v (conflicting types for %v method)", v, t, f.object.name())
                }
            }
        }
    })
    return (nil, nil)
}
