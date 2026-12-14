// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/forvar.go
module modernize

import go.ast
import go.token
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/versions"

export let for_var_analyzer = &analysis::Analyzer {
    name: "forvar",
    doc: analyzerutil::must_extract_doc(doc, "forvar"),
    requires: [inspect::analyzer],
    run: forvar,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#forvar",
}

// forvar offers to fix unnecessary copying of a for variable
// for _, x := range foo {
// x := x // offer to remove this superfluous assignment
// }
// Prerequisites:
// First statement in a range loop has to be <ident> := <ident>
// where the two idents are the same,
// and the ident is defined (:=) as a variable in the for statement.
// (Note that this 'fix' does not work for three clause loops
// because the Go spec says "The variable used by each subsequent iteration
// is declared implicitly before executing the post statement and initialized to the
// value of the previous iteration's variable at that moment.")
// Variant: same thing in an IfStmt.Init, when the IfStmt is the sole
// loop body statement:
// for _, x := range foo {
// if x := x; cond { ... }
// }
// (The restriction is necessary to avoid potential problems arising
// from merging two distinct variables.)
// This analyzer is synergistic with stditerators,
// which may create redundant "x := x" statements.
function forvar(mutable pass: &analysis::Pass) -> (any, Error) {
    for cur_file in files_using_go_version(pass, versions::GO1_22) {
        for cur_loop in cur_file.preorder(nil as &ast::RangeStmt) {
            let loop_count = assert_as<&ast::RangeStmt>(cur_loop.node())
            if loop_count.tok != token::DEFINE {
                continue
            }
            let is_loop_var_redecl = function(stmt: ast::Stmt) -> boolean {
                {
                    let (assign, ok) = try_as<&ast::AssignStmt>(stmt)
                    if ok and assign.tok == token::DEFINE and assign.lhs.length() == assign.rhs.length() {
                        for (i, lhs) in assign.lhs {
                            if not (astutil::equal_syntax(lhs, assign.rhs[i]) and (astutil::equal_syntax(lhs, loop_count.key) or astutil::equal_syntax(lhs, loop_count.value))) {
                                return false
                            }
                        }
                        return true
                    }
                }
                return false
            }
            for stmt in loop_count.body.list {
                if is_loop_var_redecl(stmt) {
                } else {
                    {
                        let (ifstmt, ok) = try_as<&ast::IfStmt>(stmt)
                        if ok and ifstmt.init != nil and loop_count.body.list.length() == 1 and is_loop_var_redecl(ifstmt.init) {
                            stmt = ifstmt.init
                        } else {
                            break
                        }
                    }
                }
                let (cur_stmt, _) = cur_loop.find_node(stmt)
                let edits = refactor::delete_stmt(pass.fset.file(stmt.pos()), cur_stmt)
                if edits.length() > 0 {
                    pass.report(analysis::Diagnostic {
                        pos: stmt.pos(),
                        end: stmt.end(),
                        message: "copying variable is unneeded",
                        suggested_fixes: [analysis::SuggestedFix { message: "Remove unneeded redeclaration", text_edits: edits }],
                    })
                }
            }
        }
    }
    return (nil, nil)
}
