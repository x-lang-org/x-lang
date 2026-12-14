// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/atomic/atomic.go
module atomic

import embed as _
import go.ast
import go.token
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "atomic",
    doc: analyzerutil::must_extract_doc(doc, "atomic"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/atomic",
    requires: [inspect::analyzer],
    run_despite_errors: true,
    run: run,
}

function run(pass: &analysis::Pass) -> (any, Error) {
    if not typesinternal::imports(pass.pkg, "sync/atomic") {
        return (nil, nil)
    }
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::AssignStmt]
    inspect.preorder(node_filter, function(node: ast::Node) {
        let n = assert_as<&ast::AssignStmt>(node)
        if n.lhs.length() != n.rhs.length() {
            return
        }
        if n.lhs.length() == 1 and n.tok == token::DEFINE {
            return
        }
        for (i, right) in n.rhs {
            let (call, ok) = try_as<&ast::CallExpr>(right)
            if not ok {
                continue
            }
            let obj = typeutil::callee(pass.types_info, call)
            if typesinternal::is_function_named(obj, "sync/atomic", "AddInt32", "AddInt64", "AddUint32", "AddUint64", "AddUintptr") {
                check_atomic_add_assignment(pass, n.lhs[i], call)
            }
        }
    })
    return (nil, nil)
}

// check_atomic_add_assignment walks the atomic.Add* method calls checking
// for assigning the return value to the same variable being used in the
// operation
function check_atomic_add_assignment(mutable pass: &analysis::Pass, left: ast::Expr, call: &ast::CallExpr) {
    if call.args.length() != 2 {
        return
    }
    let arg = call.args[0]
    let mutable broken = false
    let gofmt = function(e: ast::Expr) -> string {
        return astutil::format(pass.fset, e)
    }
    {
        let (uarg, ok) = try_as<&ast::UnaryExpr>(arg)
        if ok and uarg.op == token::AND {
            broken = gofmt(left) == gofmt(uarg.x)
        } else {
            {
                let (star, ok) = try_as<&ast::StarExpr>(left)
                if ok {
                    broken = gofmt(star.x) == gofmt(arg)
                }
            }
        }
    }
    if broken {
        pass.report_rangef(left, "direct assignment to atomic value")
    }
}
