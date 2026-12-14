// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/assign/assign.go
module assign

import embed as _
import go.ast
import go.token
import go.types
import reflect
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "assign",
    doc: analyzerutil::must_extract_doc(doc, "assign"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/assign",
    requires: [inspect::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let info = pass.types_info
    for cur_assign in inspect.root().preorder(nil as &ast::AssignStmt) {
        let mutable stmt = assert_as<&ast::AssignStmt>(cur_assign.node())
        if stmt.tok != token::ASSIGN {
            continue
        }
        if stmt.lhs.length() != stmt.rhs.length() {
            continue
        }
        let mutable exprs: [string] = nil
        let mutable edits: [analysis::TextEdit] = nil
        let mutable run_start_lhs: token::Pos = 0
        let mutable run_start_rhs: token::Pos = 0
        for (i, lhs) in stmt.lhs {
            let rhs = stmt.rhs[i]
            let mutable is_self_assign = false
            let mutable le: string = ""
            if typesinternal::no_effects(info, lhs) and typesinternal::no_effects(info, rhs) and not is_map_index(info, lhs) and reflect::type_of(lhs) == reflect::type_of(rhs) {
                le = astutil::format(pass.fset, lhs)
                let re = astutil::format(pass.fset, rhs)
                if le == re {
                    is_self_assign = true
                }
            }
            if is_self_assign {
                exprs = exprs.appending(le)
                if not run_start_lhs.is_valid() {
                    if i > 0 {
                        run_start_lhs = stmt.lhs[i - 1].end()
                        run_start_rhs = stmt.rhs[i - 1].end()
                    } else {
                        run_start_lhs = lhs.pos()
                        run_start_rhs = rhs.pos()
                    }
                }
            } else if run_start_lhs.is_valid() {
                let mutable end_lhs = stmt.lhs[i - 1].end()
                let mutable end_rhs = stmt.rhs[i - 1].end()
                if run_start_lhs == stmt.lhs[0].pos() {
                    (end_lhs, end_rhs) = (lhs.pos(), rhs.pos())
                }
                edits = edits.appending_all([analysis::TextEdit { pos: run_start_lhs, end: end_lhs }, analysis::TextEdit { pos: run_start_rhs, end: end_rhs }])
                (run_start_lhs, run_start_rhs) = (0, 0)
            }
        }
        if run_start_lhs.is_valid() {
            let last = stmt.lhs.length() - 1
            edits = edits.appending_all([analysis::TextEdit { pos: run_start_lhs, end: stmt.lhs[last].end() }, analysis::TextEdit { pos: run_start_rhs, end: stmt.rhs[last].end() }])
        }
        if exprs.length() == 0 {
            continue
        }
        if exprs.length() == stmt.lhs.length() {
            let tok_file = pass.fset.file(stmt.pos())
            edits = refactor::delete_stmt(tok_file, cur_assign)
        }
        pass.report(analysis::Diagnostic { pos: stmt.pos(), message: "self-assignment of " + strings::join(exprs, ", "), suggested_fixes: [analysis::SuggestedFix { message: "Remove self-assignment", text_edits: edits }] })
    }
    return (nil, nil)
}

// is_map_index returns true if e is a map index expression.
function is_map_index(info: &types::Info, e: ast::Expr) -> boolean {
    {
        let (idx, ok) = try_as<&ast::IndexExpr>(ast::unparen(e))
        if ok {
            {
                let typ = info.types[idx.x].type
                if typ != nil {
                    let (_, ok) = try_as<&types::Map>(typ.underlying())
                    return ok
                }
            }
        }
    }
    return false
}
