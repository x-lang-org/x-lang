// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/newexpr.go
module modernize

import embed as _
import fmt
import go.ast
import go.token
import go.types
import slices
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/versions"

export let new_expr_analyzer = &analysis::Analyzer {
    name: "newexpr",
    doc: analyzerutil::must_extract_doc(doc, "newexpr"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#newexpr",
    requires: [inspect::analyzer],
    run: run,
    fact_types: [&NewLike {}],
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let mutable info = pass.types_info
    for cur_func_decl in inspect.root().preorder(nil as &ast::FuncDecl) {
        let mutable decl = assert_as<&ast::FuncDecl>(cur_func_decl.node())
        let mutable fn = assert_as<&types::Func>(info.defs[decl.name])
        if decl.body != nil and decl.body.list.length() == 1 {
            {
                let (ret, ok) = try_as<&ast::ReturnStmt>(decl.body.list[0])
                if ok and ret.results.length() == 1 {
                    {
                        let (unary, ok) = try_as<&ast::UnaryExpr>(ret.results[0])
                        if ok and unary.op == token::AND {
                            {
                                let (id, ok) = try_as<&ast::Ident>(unary.x)
                                if ok {
                                    {
                                        let (v, ok) = try_as<&types::Var>(info.uses[id])
                                        if ok {
                                            let mutable sig = fn.signature()
                                            if sig.results().len() == 1 and is<&types::Pointer>(sig.results().at(0).object.type()) and sig.params().len() == 1 and sig.params().at(0) == v {
                                                pass.export_object_fact(fn, &NewLike {})
                                                let file = astutil::enclosing_file(cur_func_decl)
                                                if not analyzerutil::file_uses_go_version(pass, file, versions::GO1_26) {
                                                    continue
                                                }
                                                let mutable edits: [analysis::TextEdit] = nil
                                                let (cur_ret, _) = cur_func_decl.find_node(ret)
                                                if lookup(info, cur_ret, "new") == builtin_new {
                                                    edits = [analysis::TextEdit { pos: unary.op_pos, end: unary.op_pos + ("&".length() as token::Pos), new_text: "new(" as [byte] }, analysis::TextEdit { pos: unary.x.end(), end: unary.x.end(), new_text: ")" as [byte] }]
                                                }
                                                if not slices::contains_func(astutil::directives(decl.doc), function(d: &astutil::Directive) -> boolean {
                                                    return d.tool == "go" and d.name == "fix" and d.args == "inline"
                                                }) {
                                                    edits = edits.appending(analysis::TextEdit { pos: decl.pos(), end: decl.pos(), new_text: "//go:fix inline\n" as [byte] })
                                                }
                                                if edits.length() > 0 {
                                                    pass.report(analysis::Diagnostic {
                                                        pos: decl.name.pos(),
                                                        end: decl.name.end(),
                                                        message: fmt::sprintf("%s can be an inlinable wrapper around new(expr)", decl.name),
                                                        suggested_fixes: [analysis::SuggestedFix { message: "Make %s an inlinable wrapper around new(expr)", text_edits: edits }],
                                                    })
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    for cur_call in inspect.root().preorder(nil as &ast::CallExpr) {
        let mutable call = assert_as<&ast::CallExpr>(cur_call.node())
        let mutable fact = NewLike {}
        {
            let (mutable fn, ok) = try_as<&types::Func>(typeutil::callee(info, call))
            if ok and pass.import_object_fact(fn, &fact) {
                let file = astutil::enclosing_file(cur_call)
                if not analyzerutil::file_uses_go_version(pass, file, versions::GO1_26) {
                    continue
                }
                if lookup(info, cur_call, "new") != builtin_new {
                    continue
                }
                let mutable targ: types::Type = nil
                {
                    let arg = call.args[0]
                    let mutable tvarg = info.types[arg]
                    if tvarg.value != nil {
                        let info2 = &types::Info { types: ({ast::Expr: types::TypeAndValue})::new() }
                        {
                            let err = types::check_expr(token::new_file_set(), pass.pkg, token::NO_POS, arg, info2)
                            if err != nil {
                                continue
                            }
                        }
                        tvarg = info2.types[arg]
                    }
                    targ = types::default(tvarg.type)
                }
                if not types::identical(types::new_pointer(targ), info.type_of(call)) {
                    continue
                }
                pass.report(analysis::Diagnostic {
                    pos: call.pos(),
                    end: call.end(),
                    message: fmt::sprintf("call of %s(x) can be simplified to new(x)", fn.object.name()),
                    suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Simplify %s(x) to new(x)", fn.object.name()), text_edits: [analysis::TextEdit { pos: call.fun.pos(), end: call.fun.end(), new_text: "new" as [byte] }] }],
                })
            }
        }
    }
    return (nil, nil)
}

// A newLike fact records that its associated function is "new-like".
struct NewLike {}

export function (&NewLike).a_fact() {
}

export function (&NewLike).string() -> string {
    return "newlike"
}
