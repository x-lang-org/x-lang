// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/minmax.go
module modernize

import fmt
import go.ast
import go.token
import go.types
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typeparams"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let min_max_analyzer = &analysis::Analyzer {
    name: "minmax",
    doc: analyzerutil::must_extract_doc(doc, "minmax"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: minmax,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#minmax",
}

// The minmax pass replaces if/else statements with calls to min or max,
// and removes user-defined min/max functions that are equivalent to built-ins.
// If/else replacement patterns:
// 1. if a < b { x = a } else { x = b }        =>      x = min(a, b)
// 2. x = a; if a < b { x = b }                =>      x = max(a, b)
// Pattern 1 requires that a is not NaN, and pattern 2 requires that b
// is not Nan. Since this is hard to prove, we reject floating-point
// numbers.
// Function removal:
// User-defined min/max functions are suggested for removal if they may
// be safely replaced by their built-in namesake.
// Variants:
// - all four ordered comparisons
// - "x := a" or "x = a" or "var x = a" in pattern 2
// - "x < b" or "a < b" in pattern 2
function minmax(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let mutable info = pass.types_info
    check_user_defined_min_max(pass)
    let check = function(file: &ast::File, cur_if_stmt: inspector::Cursor, mutable compare: &ast::BinaryExpr) {
        let mutable if_stmt = assert_as<&ast::IfStmt>(cur_if_stmt.node())
        let tassign = assert_as<&ast::AssignStmt>(if_stmt.body.list[0])
        let mutable a = compare.x
        let mutable b = compare.y
        let lhs = tassign.lhs[0]
        let rhs = tassign.rhs[0]
        let mutable sign = is_inequality(compare.op)
        let call_arg = function(arg: ast::Expr, start: token::Pos, end: token::Pos) -> string {
            let comments = all_comments(file, start, end)
            return cond(arg == b, ", ", "") + cond(comments != "", "\n", "") + comments + astutil::format(pass.fset, arg)
        }
        {
            let (fblock, ok) = try_as<&ast::BlockStmt>(if_stmt.else)
            if ok and is_assign_block(fblock) {
                let fassign = assert_as<&ast::AssignStmt>(fblock.list[0])
                let lhs2 = fassign.lhs[0]
                let rhs2 = fassign.rhs[0]
                if astutil::equal_syntax(lhs, lhs2) {
                    if astutil::equal_syntax(rhs, a) and astutil::equal_syntax(rhs2, b) {
                        sign = +sign
                    } else if astutil::equal_syntax(rhs2, a) and astutil::equal_syntax(rhs, b) {
                        sign = -sign
                    } else {
                        return
                    }
                    let sym = cond(sign < 0, "min", "max")
                    if not is<&types::Builtin>(lookup(pass.types_info, cur_if_stmt, sym)) {
                        return
                    }
                    if not analyzerutil::file_uses_go_version(pass, file, versions::GO1_21) {
                        return
                    }
                    pass.report(analysis::Diagnostic {
                        pos: compare.pos(),
                        end: compare.end(),
                        message: fmt::sprintf("if/else statement can be modernized using %s", sym),
                        suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Replace if statement with %s", sym), text_edits: [analysis::TextEdit { pos: if_stmt.pos(), end: if_stmt.end(), new_text: fmt::appendf(nil, "%s = %s(%s%s)", astutil::format(pass.fset, lhs), sym, call_arg(a, if_stmt.pos(), if_stmt.else.pos()), call_arg(b, if_stmt.else.pos(), if_stmt.end())) }] }],
                    })
                }
            } else {
                {
                    let (prev, ok) = cur_if_stmt.prev_sibling()
                    if ok and is_simple_assign(prev.node()) and if_stmt.else == nil {
                        let mutable fassign = assert_as<&ast::AssignStmt>(prev.node())
                        let lhs0 = fassign.lhs[0]
                        let rhs0 = fassign.rhs[0]
                        if prev.parent_edge_kind() == edge::COMM_CLAUSE_COMM {
                            return
                        }
                        if astutil::equal_syntax(lhs, lhs0) {
                            if astutil::equal_syntax(rhs, a) and (astutil::equal_syntax(rhs0, b) or astutil::equal_syntax(lhs0, b)) {
                                sign = +sign
                            } else if (astutil::equal_syntax(rhs0, a) or astutil::equal_syntax(lhs0, a)) and astutil::equal_syntax(rhs, b) {
                                sign = -sign
                            } else {
                                return
                            }
                            let sym = cond(sign < 0, "min", "max")
                            if not is<&types::Builtin>(lookup(pass.types_info, cur_if_stmt, sym)) {
                                return
                            }
                            if astutil::equal_syntax(lhs0, a) {
                                a = rhs0
                            } else if astutil::equal_syntax(lhs0, b) {
                                b = rhs0
                            }
                            if not analyzerutil::file_uses_go_version(pass, file, versions::GO1_21) {
                                return
                            }
                            pass.report(analysis::Diagnostic {
                                pos: compare.pos(),
                                end: compare.end(),
                                message: fmt::sprintf("if statement can be modernized using %s", sym),
                                suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Replace if/else with %s", sym), text_edits: [analysis::TextEdit { pos: fassign.pos(), end: if_stmt.end(), new_text: fmt::appendf(nil, "%s %s %s(%s%s)", astutil::format(pass.fset, lhs), fassign.tok.string(), sym, call_arg(a, fassign.pos(), if_stmt.pos()), call_arg(b, if_stmt.pos(), if_stmt.end())) }] }],
                            })
                        }
                    }
                }
            }
        }
    }
    for cur_if_stmt in inspect.root().preorder(nil as &ast::IfStmt) {
        let if_stmt = assert_as<&ast::IfStmt>(cur_if_stmt.node())
        if cur_if_stmt.parent_edge_kind() == edge::IF_STMT_ELSE {
            continue
        }
        {
            let (compare, ok) = try_as<&ast::BinaryExpr>(if_stmt.cond)
            if ok and if_stmt.init == nil and is_inequality(compare.op) != 0 and typesinternal::no_effects(info, compare) and is_assign_block(if_stmt.body) {
                {
                    let t_lhs = info.type_of((assert_as<&ast::AssignStmt>(if_stmt.body.list[0])).lhs[0])
                    if t_lhs != nil and not maybe_nan(t_lhs) {
                        check(astutil::enclosing_file(cur_if_stmt), cur_if_stmt, compare)
                    }
                }
            }
        }
    }
    return (nil, nil)
}

// all_comments collects all the comments from start to end.
function all_comments(file: &ast::File, start: token::Pos, end: token::Pos) -> string {
    let mutable buf = strings::Builder {}
    for co in astutil::comments(file, start, end) {
        (_, _) = fmt::fprintf(&buf, "%s\n", co.text)
    }
    return buf.string()
}

// is_inequality reports non-zero if tok is one of < <= => >:
// +1 for > and -1 for <.
function is_inequality(tok: token::Token) -> integer {
    when tok is {
        token::LEQ | token::LSS => {
            return -1
        }
        token::GEQ | token::GTR => {
            return +1
        }
    }
    return 0
}

// is_assign_block reports whether b is a block of the form { lhs = rhs }.
function is_assign_block(b: &ast::BlockStmt) -> boolean {
    if b.list.length() != 1 {
        return false
    }
    return is_simple_assign(b.list[0])
}

// is_simple_assign reports whether n has the form "lhs = rhs" or "lhs := rhs".
function is_simple_assign(n: ast::Node) -> boolean {
    let (assign, ok) = try_as<&ast::AssignStmt>(n)
    return ok and (assign.tok == token::ASSIGN or assign.tok == token::DEFINE) and assign.lhs.length() == 1 and assign.rhs.length() == 1
}

// maybe_nan reports whether t is (or may be) a floating-point type.
function maybe_nan(mutable t: types::Type) -> boolean {
    t = typeparams::core_type(t)
    if t == nil {
        return true
    }
    {
        let (mutable basic, ok) = try_as<&types::Basic>(t)
        if ok and basic.info() & types::IS_FLOAT != 0 {
            return true
        }
    }
    return false
}

// check_user_defined_min_max looks for user-defined min/max functions that are
// equivalent to the built-in functions and suggests removing them.
function check_user_defined_min_max(mutable pass: &analysis::Pass) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    for func_name in ["min", "max"] {
        {
            let (fn, ok) = try_as<&types::Func>(pass.pkg.scope().lookup(func_name))
            if ok {
                {
                    let (def, ok) = index.def(fn)
                    if ok {
                        let mutable decl = assert_as<&ast::FuncDecl>(def.parent().node())
                        if can_use_builtin_min_max(fn, decl.body) and analyzerutil::file_uses_go_version(pass, astutil::enclosing_file(def), versions::GO1_21) {
                            let mutable pos = decl.pos()
                            {
                                let mutable docs = astutil::doc_comment(decl)
                                if docs != nil {
                                    pos = docs.pos()
                                }
                            }
                            pass.report(analysis::Diagnostic {
                                pos: decl.pos(),
                                end: decl.end(),
                                message: fmt::sprintf("user-defined %s function is equivalent to built-in %s and can be removed", func_name, func_name),
                                suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Remove user-defined %s function", func_name), text_edits: [analysis::TextEdit { pos: pos, end: decl.end() }] }],
                            })
                        }
                    }
                }
            }
        }
    }
}

// can_use_builtin_min_max reports whether it is safe to replace a call
// to this min or max function by its built-in namesake.
function can_use_builtin_min_max(mutable fn: &types::Func, body: &ast::BlockStmt) -> boolean {
    let mutable sig = assert_as<&types::Signature>(fn.object.type())
    if sig.params().len() != 2 {
        return false
    }
    for param in sig.params().variables() {
        if maybe_nan(param.object.type()) {
            return false
        }
    }
    if sig.results().len() != 1 {
        return false
    }
    if body == nil {
        return false
    }
    return has_min_max_logic(body, fn.object.name(), sig.params().at(0).object.name(), sig.params().at(1).object.name())
}

// has_min_max_logic checks if the function body implements simple min/max logic.
function has_min_max_logic(body: &ast::BlockStmt, func_name: string, param0: string, param1: string) -> boolean {
    if body.list.length() == 1 {
        {
            let (if_stmt, ok) = try_as<&ast::IfStmt>(body.list[0])
            if ok {
                {
                    let (else_block, ok) = try_as<&ast::BlockStmt>(if_stmt.else)
                    if ok and else_block.list.length() == 1 {
                        {
                            let (else_ret, ok) = try_as<&ast::ReturnStmt>(else_block.list[0])
                            if ok and else_ret.results.length() == 1 {
                                return check_min_max_pattern(if_stmt, else_ret.results[0], func_name, param0, param1)
                            }
                        }
                    }
                }
            }
        }
    }
    if body.list.length() == 2 {
        {
            let (if_stmt, ok) = try_as<&ast::IfStmt>(body.list[0])
            if ok and if_stmt.else == nil {
                {
                    let (ret_stmt, ok) = try_as<&ast::ReturnStmt>(body.list[1])
                    if ok and ret_stmt.results.length() == 1 {
                        return check_min_max_pattern(if_stmt, ret_stmt.results[0], func_name, param0, param1)
                    }
                }
            }
        }
    }
    return false
}

// check_min_max_pattern checks if an if statement implements min/max logic.
// ifStmt: the if statement to check
// falseResult: the expression returned when the condition is false
// funcName: "min" or "max"
// param0, param1: the two parameter names for the function.
function check_min_max_pattern(if_stmt: &ast::IfStmt, false_result: ast::Expr, func_name: string, param0: string, param1: string) -> boolean {
    let (cmp, mutable ok) = try_as<&ast::BinaryExpr>(if_stmt.cond)
    if not ok {
        return false
    }
    if if_stmt.body.list.length() != 1 {
        return false
    }
    let mutable then_ret: &ast::ReturnStmt = nil
    (then_ret, ok) = try_as<&ast::ReturnStmt>(if_stmt.body.list[0])
    if not ok or then_ret.results.length() != 1 {
        return false
    }
    let mutable sign = is_inequality(cmp.op)
    if sign == 0 {
        return false
    }
    let t = then_ret.results[0]
    let f = false_result
    let mutable x: &ast::Ident = nil
    (x, ok) = try_as<&ast::Ident>(cmp.x)
    if not ok {
        return false
    }
    let mutable y: &ast::Ident = nil
    (y, ok) = try_as<&ast::Ident>(cmp.y)
    if not ok {
        return false
    }
    if not ((param0 == x.name and param1 == y.name) or (param0 == y.name and param1 == x.name)) {
        return false
    }
    if astutil::equal_syntax(t, x) and astutil::equal_syntax(f, y) {
        sign = +sign
    } else if astutil::equal_syntax(t, y) and astutil::equal_syntax(f, x) {
        sign = -sign
    } else {
        return false
    }
    return cond(sign < 0, "min", "max") == func_name
}
