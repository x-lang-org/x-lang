// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/rangeint.go
module modernize

import fmt
import go.ast
import go.token
import go.types
import log
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typeparams"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let range_int_analyzer = &analysis::Analyzer {
    name: "rangeint",
    doc: analyzerutil::must_extract_doc(doc, "rangeint"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: rangeint,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#rangeint",
}

// rangeint offers a fix to replace a 3-clause 'for' loop:
// for i := 0; i < limit; i++ {}
// by a range loop with an integer operand:
// for i := range limit {}
// Variants:
// - The ':=' may be replaced by '='.
// - The fix may remove "i :=" if it would become unused.
// Restrictions:
// - The variable i must not be assigned or address-taken within the
// loop, because a "for range int" loop does not respect assignments
// to the loop index.
// - The limit must not be b.N, to avoid redundancy with bloop's fixes.
// Caveats:
// The fix causes the limit expression to be evaluated exactly once,
// instead of once per iteration. So, to avoid changing the
// cardinality of side effects, the limit expression must not involve
// function calls (e.g. seq.Len()) or channel receives. Moreover, the
// value of the limit expression must be loop invariant, which in
// practice means it must take one of the following forms:
// - a local variable that is assigned only once and not address-taken;
// - a constant; or
// - s.length(), where s has the above properties.
function rangeint(pass: &analysis::Pass) -> (any, Error) {
    let mutable info = pass.types_info
    let mutable typeindex = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    for cur_file in files_using_go_version(pass, versions::GO1_22) {
        label 'next_loop:
        for cur_loop in cur_file.preorder(nil as &ast::ForStmt) {
            let mutable loop_count = assert_as<&ast::ForStmt>(cur_loop.node())
            {
                let (mutable init, ok) = try_as<&ast::AssignStmt>(loop_count.init)
                if ok and is_simple_assign(init) and is<&ast::Ident>(init.lhs[0]) and is_zero_int_const(info, init.rhs[0]) {
                    let mutable index = assert_as<&ast::Ident>(init.lhs[0])
                    {
                        let (compare, ok) = try_as<&ast::BinaryExpr>(loop_count.cond)
                        if ok and compare.op == token::LSS and astutil::equal_syntax(compare.x, init.lhs[0]) {
                            let mutable limit = compare.y
                            {
                                let (call, ok) = try_as<&ast::CallExpr>(limit)
                                if ok and typeutil::callee(info, call) == builtin_len and is<&types::Slice>(info.type_of(call.args[0]).underlying()) {
                                    limit = call.args[0]
                                }
                            }
                            let mutable limit_ok = false
                            if info.types[limit].value != nil {
                                limit_ok = true
                            } else {
                                {
                                    let (id, ok) = try_as<&ast::Ident>(limit)
                                    if ok {
                                        {
                                            let (mutable v, ok) = try_as<&types::Var>(info.uses[id])
                                            if ok and not (v.object.exported() and typesinternal::is_package_level(v)) {
                                                for cur in typeindex.uses(v) {
                                                    if typesinternal::is_assigned_or_address_taken(info, cur) {
                                                        continue 'next_loop
                                                    }
                                                }
                                                limit_ok = true
                                            }
                                        }
                                    }
                                }
                            }
                            if not limit_ok {
                                continue 'next_loop
                            }
                            let mutable valid_increment = false
                            {
                                let (inc, ok) = try_as<&ast::IncDecStmt>(loop_count.post)
                                if ok and inc.tok == token::INC and astutil::equal_syntax(compare.x, inc.x) {
                                    valid_increment = true
                                } else {
                                    {
                                        let (assign, ok) = try_as<&ast::AssignStmt>(loop_count.post)
                                        if ok and assign.tok == token::ADD_ASSIGN and assign.rhs.length() == 1 and is_int_literal(info, assign.rhs[0], 1) and assign.lhs.length() == 1 and astutil::equal_syntax(compare.x, assign.lhs[0]) {
                                            valid_increment = true
                                        }
                                    }
                                }
                            }
                            if valid_increment {
                                let mutable v = assert_as<&types::Var>(info.object_of(index))
                                when v.kind() is {
                                    types::PACKAGE_VAR => {
                                        continue 'next_loop
                                    }
                                    types::RESULT_VAR => {
                                        continue 'next_loop
                                    }
                                }
                                let mutable used = false
                                for cur_id in cur_loop.child(loop_count.body).preorder(nil as &ast::Ident) {
                                    let id = assert_as<&ast::Ident>(cur_id.node())
                                    if info.uses[id] == v {
                                        used = true
                                        if typesinternal::is_assigned_or_address_taken(info, cur_id) {
                                            continue 'next_loop
                                        }
                                    }
                                }
                                let mutable edits: [analysis::TextEdit] = nil
                                if not used and init.tok == token::DEFINE {
                                    edits = edits.appending(analysis::TextEdit { pos: index.pos(), end: init.rhs[0].pos() })
                                }
                                if init.tok == token::ASSIGN {
                                    let mutable ancestor = cur_loop.parent()
                                    while is<&ast::LabeledStmt>(ancestor.node()) {
                                        ancestor = ancestor.parent()
                                    }
                                    for cur_id in ancestor.preorder(nil as &ast::Ident) {
                                        let mutable id = assert_as<&ast::Ident>(cur_id.node())
                                        if info.uses[id] == v {
                                            if id.pos() > loop_count.end() {
                                                continue 'next_loop
                                            }
                                            for cur_defer in cur_id.enclosing(nil as &ast::DeferStmt) {
                                                if cur_defer.node().pos() > v.object.pos() {
                                                    continue 'next_loop
                                                }
                                            }
                                        }
                                    }
                                }
                                let (mutable terms, err) = typeparams::normal_terms(v.object.type())
                                if err != nil {
                                    log::fatalf("internal error: cannot compute type set of loop var %v: %v", v, err)
                                }
                                if terms.length() != 0 {
                                    let u = terms[0].type().underlying()
                                    if not is_integer(u) {
                                        continue 'next_loop
                                    }
                                    for term in terms[1..] {
                                        if not types::identical(u, term.type().underlying()) {
                                            continue 'next_loop
                                        }
                                    }
                                }
                                {
                                    let (call, ok) = try_as<&ast::CallExpr>(limit)
                                    if ok and typeutil::callee(info, call) == builtin_len and is<&types::Slice>(info.type_of(call.args[0]).underlying()) {
                                        limit = call.args[0]
                                    }
                                }
                                let mutable before_limit: string = ""
                                let mutable after_limit: string = ""
                                {
                                    let v = info.types[limit].value
                                    if v != nil {
                                        let t_var = info.type_of(init.rhs[0])
                                        let file = assert_as<&ast::File>(cur_file.node())
                                        let qual = typesinternal::file_qualifier(file, pass.pkg)
                                        (before_limit, after_limit) = (fmt::sprintf("%s(", types::type_string(t_var, qual)), ")")
                                        let mutable info2 = &types::Info { types: ({ast::Expr: types::TypeAndValue})::new() }
                                        if types::check_expr(pass.fset, pass.pkg, limit.pos(), limit, info2) == nil {
                                            let mutable t_limit = info2.type_of(limit)
                                            if is_integer(t_limit) {
                                                if init.tok != token::ASSIGN {
                                                    t_limit = types::default(t_limit)
                                                }
                                                if types::assignable_to(t_limit, t_var) {
                                                    (before_limit, after_limit) = ("", "")
                                                }
                                            }
                                        }
                                    }
                                }
                                pass.report(analysis::Diagnostic {
                                    pos: init.pos(),
                                    end: loop_count.post.end(),
                                    message: "for loop can be modernized using range over int",
                                    suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Replace for loop with range %s", astutil::format(pass.fset, limit)), text_edits: edits.extend([analysis::TextEdit { pos: init.rhs[0].pos(), end: limit.pos(), new_text: "range " as [byte] }, analysis::TextEdit { pos: limit.pos(), end: limit.pos(), new_text: before_limit as [byte] }, analysis::TextEdit { pos: limit.end(), end: loop_count.post.end() }, analysis::TextEdit { pos: limit.end(), end: limit.end(), new_text: after_limit as [byte] }]) }],
                                })
                            }
                        }
                    }
                }
            }
        }
    }
    return (nil, nil)
}
