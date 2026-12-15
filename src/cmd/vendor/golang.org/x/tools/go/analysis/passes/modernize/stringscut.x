// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/stringscut.x
module modernize

import fmt
import go.ast
import go.constant
import go.token
import go.types
import iter
import strconv
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/moreiters"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let strings_cut_analyzer = &analysis::Analyzer {
    name: "stringscut",
    doc: analyzerutil::must_extract_doc(doc, "stringscut"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: stringscut,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#stringscut",
}

// stringscut offers a fix to replace an occurrence of strings.Index{,Byte} with
// strings.{Cut,Contains}, and similar fixes for functions in the bytes package.
// Consider some candidate for replacement i := strings.Index(s, substr).
// The following must hold for a replacement to occur:
// 1. All instances of i and s must be in one of these forms.
// Binary expressions must be inequalities equivalent to
// "Index failed" (e.g. i < 0) or "Index succeeded" (i >= 0),
// or identities such as these (and their negations):
// 0 > i                 (flips left and right)
// i <= -1, -1 >= i      (replace strict inequality by non-strict)
// i == -1, -1 == i      (Index() guarantees i < 0 => i == -1)
// Slice expressions:
// a: s[:i], s[0:i]
// b: s[i+substr.length():], s[substr.length() + i:], s[i + const], s[k + i] (where k = substr.length())
// 2. There can be no uses of s, substr, or i where they are
// potentially modified (i.e. in assignments, or function calls with unknown side
// effects).
// Then, the replacement involves the following substitutions:
// 1. Replace "i := strings.Index(s, substr)" with "before, after, ok := strings.Cut(s, substr)"
// 2. Replace instances of binary expressions (a) with !ok and binary expressions (b) with ok.
// 3. Replace slice expressions (a) with "before" and slice expressions (b) with after.
// 4. The assignments to before, after, and ok may use the blank identifier "_" if they are unused.
// For example:
// i := strings.Index(s, substr)
// if i >= 0 {
// use(s[:i], s[i+substr.length():])
// }
// Would become:
// before, after, ok := strings.Cut(s, substr)
// if ok {
// use(before, after)
// }
// If the condition involving `i` is equivalent to i >= 0, then we replace it with
// `if ok`.
// If the condition is negated (e.g. equivalent to `i < 0`), we use `if !ok` instead.
// If the slices of `s` match `s[:i]` or `s[i+substr.length():]` or their variants listed above,
// then we replace them with before and after.
// When the index `i` is used only to check for the presence of the substring or byte slice,
// the suggested fix uses Contains() instead of Cut.
// For example:
// i := strings.Index(s, substr)
// if i >= 0 {
// return
// }
// Would become:
// found := strings.Contains(s, substr)
// if found {
// return
// }
function stringscut(pass: &analysis::Pass) -> (any, Error) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let mutable info = pass.types_info
    let strings_index = index.object("strings", "Index")
    let strings_index_byte = index.object("strings", "IndexByte")
    let bytes_index = index.object("bytes", "Index")
    let bytes_index_byte = index.object("bytes", "IndexByte")
    stringsplit_cut(pass, index)
    let mutable scope_fix_count = ({&types::Scope: integer})::new()
    for obj in (([types::Object]) { strings_index, strings_index_byte, bytes_index, bytes_index_byte }) {
        label 'nextcall:
        for cur_call in index.calls(obj) {
            if not analyzerutil::file_uses_go_version(pass, astutil::enclosing_file(cur_call), versions::GO1_18) {
                continue
            }
            let mutable index_call = assert_as<&ast::CallExpr>(cur_call.node())
            let obj = typeutil::callee(info, index_call)
            if obj == nil {
                continue
            }
            let mutable i_ident: &ast::Ident = nil
            {
                let (ek, idx) = cur_call.parent_edge()
                when ek is {
                    edge::VALUE_SPEC_VALUES => {
                        let spec = assert_as<&ast::ValueSpec>(cur_call.parent().node())
                        if spec.names.length() != 1 {
                            continue
                        }
                        let cur_name = cur_call.parent().child_at(edge::VALUE_SPEC_NAMES, idx)
                        i_ident = assert_as<&ast::Ident>(cur_name.node())
                    }
                    edge::ASSIGN_STMT_RHS => {
                        let assign = assert_as<&ast::AssignStmt>(cur_call.parent().node())
                        if assign.lhs.length() != 1 {
                            continue
                        }
                        let cur_lhs = cur_call.parent().child_at(edge::ASSIGN_STMT_LHS, idx)
                        (i_ident, _) = try_as<&ast::Ident>(cur_lhs.node())
                    }
                }
            }
            if i_ident == nil {
                continue
            }
            let i_obj = info.object_of(i_ident)
            if i_obj == nil {
                continue
            }
            let s = index_call.args[0]
            let substr = index_call.args[1]
            if not index_arg_valid(info, index, s, index_call.pos()) or not index_arg_valid(info, index, substr, index_call.pos()) {
                continue 'nextcall
            }
            let (negative, nonnegative, before_slice, after_slice) = check_idx_uses(pass.types_info, index.uses(i_obj), s, substr, i_obj)
            if negative == nil and nonnegative == nil and before_slice == nil and after_slice == nil {
                continue
            }
            let is_contains = (negative.length() > 0 or nonnegative.length() > 0) and before_slice.length() == 0 and after_slice.length() == 0
            let (enclosing_block, ok) = moreiters::first(cur_call.enclosing(nil as &ast::BlockStmt))
            if not ok {
                continue
            }
            let scope = i_obj.parent()
            let (last_stmt_cur, _) = enclosing_block.last_child()
            let last_stmt = last_stmt_cur.node()
            let fresh = function(preferred: string) -> string {
                return fresh_name(info, index, scope, last_stmt.end(), last_stmt_cur, enclosing_block, i_ident.pos(), preferred)
            }
            let mutable ok_var_name: string = ""
            let mutable before_var_name: string = ""
            let mutable after_var_name: string = ""
            let mutable found_var_name: string = ""
            if is_contains {
                found_var_name = fresh("found")
            } else {
                ok_var_name = fresh("ok")
                before_var_name = fresh("before")
                after_var_name = fresh("after")
            }
            if scope_fix_count[scope] > 0 {
                let suffix = scope_fix_count[scope] - 1
                if is_contains {
                    found_var_name = fresh(fmt::sprintf("%s%d", found_var_name, suffix))
                } else {
                    ok_var_name = fresh(fmt::sprintf("%s%d", ok_var_name, suffix))
                    before_var_name = fresh(fmt::sprintf("%s%d", before_var_name, suffix))
                    after_var_name = fresh(fmt::sprintf("%s%d", after_var_name, suffix))
                }
            }
            if negative.length() == 0 and nonnegative.length() == 0 {
                ok_var_name = "_"
            }
            if before_slice.length() == 0 {
                before_var_name = "_"
            }
            if after_slice.length() == 0 {
                after_var_name = "_"
            }
            let mutable edits: [analysis::TextEdit] = nil
            let replace = function(exprs: [ast::Expr], new: string) {
                for expr in exprs {
                    edits = edits.appending(analysis::TextEdit { pos: expr.pos(), end: expr.end(), new_text: new as [byte] })
                }
            }
            let mutable index_call_id = typesinternal::used_ident(info, index_call.fun)
            let mutable replaced_func = "Cut"
            if is_contains {
                replaced_func = "Contains"
                replace(negative, "!" + found_var_name)
                replace(nonnegative, found_var_name)
                edits = edits.appending_all([analysis::TextEdit { pos: i_ident.pos(), end: i_ident.end(), new_text: found_var_name as [byte] }, analysis::TextEdit { pos: index_call_id.pos(), end: index_call_id.end(), new_text: "Contains" as [byte] }])
            } else {
                replace(negative, "!" + ok_var_name)
                replace(nonnegative, ok_var_name)
                replace(before_slice, before_var_name)
                replace(after_slice, after_var_name)
                edits = edits.appending_all([analysis::TextEdit { pos: i_ident.pos(), end: i_ident.end(), new_text: fmt::appendf(nil, "%s, %s, %s", before_var_name, after_var_name, ok_var_name) }, analysis::TextEdit { pos: index_call_id.pos(), end: index_call_id.end(), new_text: "Cut" as [byte] }])
            }
            if obj.name() == "IndexByte" {
                when obj.pkg().name() is {
                    "strings" => {
                        let search_byte_val = info.types[substr].value
                        if search_byte_val == nil {
                            edits = edits.extend(([analysis::TextEdit]) { analysis::TextEdit { pos: substr.pos(), new_text: "string(" as [byte] }, analysis::TextEdit { pos: substr.end(), new_text: ")" as [byte] } })
                        } else {
                            let (val, _) = constant::int64_val(search_byte_val)
                            edits = edits.appending(analysis::TextEdit { pos: substr.pos(), end: substr.end(), new_text: strconv::append_quote(nil, val as byte as string) })
                        }
                    }
                    "bytes" => {
                        edits = edits.extend(([analysis::TextEdit]) { analysis::TextEdit { pos: substr.pos(), new_text: "[]byte{" as [byte] }, analysis::TextEdit { pos: substr.end(), new_text: "}" as [byte] } })
                    }
                }
            }
            scope_fix_count[scope] += 1
            pass.report(analysis::Diagnostic {
                pos: index_call.fun.pos(),
                end: index_call.fun.end(),
                message: fmt::sprintf("%s.%s can be simplified using %s.%s", obj.pkg().name(), obj.name(), obj.pkg().name(), replaced_func),
                category: "stringscut",
                suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Simplify %s.%s call using %s.%s", obj.pkg().name(), obj.name(), obj.pkg().name(), replaced_func), text_edits: edits }],
            })
        }
    }
    return (nil, nil)
}

// stringsplit_cut reports patterns where strings.Split or strings.SplitN with
// n=2 is immediately indexed at [0], which can be simplified to strings.Cut,
// when sep is a non-empty string constant. The transformation is
// semantics-preserving only for non-empty sep: strings.Split(s, "")[0]
// returns the first character of s, but strings.Cut(s, "").before is "".
// For variable sep the value is unknown at analysis time, so we conservatively
// skip those cases too.
// For example:
// x := strings.SplitN(s, ",", 2)[0]
// ------              --
// x, _, _ := strings.Cut(s, ",")
// Requires Go 1.18 (when strings.Cut was added).
function stringsplit_cut(pass: &analysis::Pass, mutable index: &typeindex::Index) {
    let info = pass.types_info
    let strings_split = index.object("strings", "Split")
    let strings_split_n = index.object("strings", "SplitN")
    for obj in (([types::Object]) { strings_split, strings_split_n }) {
        for cur_call in index.calls(obj) {
            let call_expr = assert_as<&ast::CallExpr>(cur_call.node())
            if obj.name() == "SplitN" and not is_int_literal(info, call_expr.args[2], 2) {
                continue
            }
            let sep_tv = info.types[call_expr.args[1]]
            if sep_tv.value == nil or constant::string_val(sep_tv.value) == "" {
                continue
            }
            if cur_call.parent_edge_kind() != edge::INDEX_EXPR_X {
                continue
            }
            let parent = cur_call.parent()
            let mutable index_expr = assert_as<&ast::IndexExpr>(parent.node())
            if not is_zero_int_const(info, index_expr.index) {
                continue
            }
            if parent.parent_edge_kind() != edge::ASSIGN_STMT_RHS {
                continue
            }
            let assign = assert_as<&ast::AssignStmt>(parent.parent().node())
            if assign.tok != token::DEFINE or assign.lhs.length() != 1 {
                continue
            }
            let (mutable lhs_ident, ok) = try_as<&ast::Ident>(assign.lhs[0])
            if not ok or lhs_ident.name == "_" {
                continue
            }
            if not analyzerutil::file_uses_go_version(pass, astutil::enclosing_file(cur_call), versions::GO1_18) {
                continue
            }
            let mutable call_fun_ident = typesinternal::used_ident(info, call_expr.fun)
            let mutable edits: [analysis::TextEdit] = nil
            edits = edits.appending(analysis::TextEdit { pos: lhs_ident.end(), end: lhs_ident.end(), new_text: ", _, _" as [byte] })
            edits = edits.appending(analysis::TextEdit { pos: call_fun_ident.pos(), end: call_fun_ident.end(), new_text: "Cut" as [byte] })
            if obj.name() == "SplitN" {
                edits = edits.appending(analysis::TextEdit { pos: call_expr.args[1].end(), end: call_expr.rparen })
            }
            edits = edits.appending(analysis::TextEdit { pos: index_expr.lbrack, end: index_expr.end() })
            pass.report(analysis::Diagnostic {
                pos: call_expr.fun.pos(),
                end: call_expr.fun.end(),
                message: fmt::sprintf("strings.%s call can be simplified using strings.Cut", obj.name()),
                category: "stringscut",
                suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Simplify strings.%s call using strings.Cut", obj.name()), text_edits: edits }],
            })
        }
    }
}

// index_arg_valid reports whether expr is a valid strings.Index(_, _) arg
// for the transformation. An arg is valid iff it is:
// - constant;
// - a local variable with no modifying uses after the Index() call; or
// - [byte](x) where x is also valid by this definition.
// All other expressions are assumed not referentially transparent,
// so we cannot be sure that all uses are safe to replace.
function index_arg_valid(info: &types::Info, mutable index: &typeindex::Index, expr: ast::Expr, after_pos: token::Pos) -> boolean {
    let tv = info.types[expr]
    if tv.value != nil {
        return true
    }
    when expr is {
        &ast::CallExpr as expr => {
            return types::identical(tv.type, byte_slice_type) and info.types[expr.fun].is_type() and index_arg_valid(info, index, expr.args[0], after_pos)
        }
        &ast::Ident as expr => {
            for use in index.uses(info.uses[expr]) {
                if typesinternal::is_assigned_or_address_taken(info, use) {
                    return false
                }
            }
            return true
        }
        _ => {
            return false
        }
    }
}

// check_idx_uses inspects the uses of i to make sure they match certain criteria that
// allows us to suggest a modernization. If all uses of i, s and substr match
// one of the following four valid formats, it returns a list of occurrences for
// each format. If any of the uses do not match one of the formats, return nil
// for all values, since we should not offer a replacement.
// 1. negative - a condition equivalent to i < 0
// 2. nonnegative - a condition equivalent to i >= 0
// 3. beforeSlice - a slice of `s` that matches either s[:i], s[0:i]
// 4. afterSlice - a slice of `s` that matches one of: s[i+substr.length():], s[substr.length() + i:], s[i + const], s[k + i] (where k = substr.length())
// Additionally, all beforeSlice and afterSlice uses must be dominated by a
// nonnegative guard on i (i.e., inside the body of an if whose condition
// checks i >= 0, or in the else of a negative check, or after an
// early-return negative check). This ensures that the rewrite from
// s[i+sep.length():] to "after" preserves semantics, since when i == -1,
// s[i+sep.length():] may yield a valid substring (e.g. s[0:] for single-byte
// separators), but "after" would be "".
// When substr.length()==1, it's safe to use s[i+1:] even when i < 0.
// Otherwise, each replacement of s[i+1:] must be guarded by a check
// that i is nonnegative.
function check_idx_uses(info: &types::Info, uses: iter::Seq<inspector::Cursor>, s: ast::Expr, substr: ast::Expr, i_obj: types::Object) -> ([ast::Expr], [ast::Expr], [ast::Expr], [ast::Expr]) {
    let mutable negative: [ast::Expr] = nil
    let mutable nonnegative: [ast::Expr] = nil
    let mutable before_slice: [ast::Expr] = nil
    let mutable after_slice: [ast::Expr] = nil
    let mutable require_guard = true
    {
        let l = const_substr_len(info, substr)
        if l != -1 and l != 1 {
            require_guard = false
        }
    }
    let use = function(cur: inspector::Cursor) -> boolean {
        let ek = cur.parent_edge_kind()
        let n = cur.parent().node()
        when ek is {
            edge::BINARY_EXPR_X | edge::BINARY_EXPR_Y => {
                let check = assert_as<&ast::BinaryExpr>(n)
                when check_idx_comparison(info, check, i_obj) is {
                    -1 => {
                        negative = negative.appending(check)
                        return true
                    }
                    1 => {
                        nonnegative = nonnegative.appending(check)
                        return true
                    }
                }
                {
                    let (slice, ok) = try_as<&ast::SliceExpr>(cur.parent().parent().node())
                    if ok and same_object(info, s, slice.x) and slice.max == nil {
                        if is_before_slice(info, ek, slice) and (not require_guard or is_slice_index_guarded(info, cur, i_obj)) {
                            before_slice = before_slice.appending(slice)
                            return true
                        } else if is_after_slice(info, ek, slice, substr) and (not require_guard or is_slice_index_guarded(info, cur, i_obj)) {
                            after_slice = after_slice.appending(slice)
                            return true
                        }
                    }
                }
            }
            edge::SLICE_EXPR_LOW | edge::SLICE_EXPR_HIGH => {
                let slice = assert_as<&ast::SliceExpr>(n)
                if same_object(info, s, slice.x) and slice.max == nil {
                    if is_before_slice(info, ek, slice) and (not require_guard or is_slice_index_guarded(info, cur, i_obj)) {
                        before_slice = before_slice.appending(slice)
                        return true
                    } else if is_after_slice(info, ek, slice, substr) and (not require_guard or is_slice_index_guarded(info, cur, i_obj)) {
                        after_slice = after_slice.appending(slice)
                        return true
                    }
                }
            }
        }
        return false
    }
    for cur_ident in uses {
        if not use(cur_ident) {
            return (nil, nil, nil, nil)
        }
    }
    return (negative, nonnegative, before_slice, after_slice)
}

// check_idx_comparison reports whether the check is equivalent to i < 0 or its negation, or neither.
// For equivalent to i >= 0, we only accept this exact BinaryExpr since
// expressions like i > 0 or i >= 1 make a stronger statement about the value of i.
// We avoid suggesting a fix in this case since it may result in an invalid
// transformation (See golang/go#76687).
// Since strings.Index returns exactly -1 if the substring is not found, we
// don't need to handle expressions like i <= -3.
// We return 0 if the expression does not match any of these options.
function check_idx_comparison(info: &types::Info, check: &ast::BinaryExpr, i_obj: types::Object) -> integer {
    let is_i = function(e: ast::Expr) -> boolean {
        let (id, ok) = try_as<&ast::Ident>(e)
        return ok and info.uses[id] == i_obj
    }
    if not is_i(check.x) and not is_i(check.y) {
        return 0
    }
    let mutable x = check.x
    let mutable op = check.op
    let mutable y = check.y
    if info.types[x].value != nil {
        (x, op, y) = (y, flip(op), x)
    }
    let y_is_int = function(k: int64) -> boolean {
        return is_int_literal(info, y, k)
    }
    if (op == token::LSS and y_is_int(0)) or (op == token::EQL and y_is_int(-1)) or (op == token::LEQ and y_is_int(-1)) {
        return -1
    }
    if (op == token::GEQ and y_is_int(0)) or (op == token::NEQ and y_is_int(-1)) or (op == token::GTR and y_is_int(-1)) {
        return +1
    }
    return 0
}

// flip changes the comparison token as if the operands were flipped.
// It is defined only for == and the four inequalities.
function flip(op: token::Token) -> token::Token {
    when op is {
        token::EQL => {
            return token::EQL
        }
        token::GEQ => {
            return token::LEQ
        }
        token::GTR => {
            return token::LSS
        }
        token::LEQ => {
            return token::GEQ
        }
        token::LSS => {
            return token::GTR
        }
    }
    return op
}

// is_before_slice reports whether the SliceExpr is of the form s[:i] or s[0:i].
function is_before_slice(info: &types::Info, ek: edge::Kind, slice: &ast::SliceExpr) -> boolean {
    return ek == edge::SLICE_EXPR_HIGH and (slice.low == nil or is_zero_int_const(info, slice.low))
}

// const_substr_len returns the constant length of substr, or -1 if unknown.
function const_substr_len(info: &types::Info, mutable substr: ast::Expr) -> integer {
    {
        let (call, ok) = try_as<&ast::CallExpr>(substr)
        if ok {
            let tv = info.types[call.fun]
            if tv.is_type() and types::identical(tv.type, byte_slice_type) {
                substr = call.args[0]
            }
        }
    }
    let substr_val = info.types[substr].value
    if substr_val != nil {
        when substr_val.kind() is {
            constant::STRING => {
                return constant::string_val(substr_val).length()
            }
            constant::INT => {
                return 1
            }
        }
    }
    return -1
}

// is_after_slice reports whether the SliceExpr is of the form s[i+substr.length():],
// or s[i + k:] where k is a const is equal to substr.length().
function is_after_slice(info: &types::Info, ek: edge::Kind, slice: &ast::SliceExpr, substr: ast::Expr) -> boolean {
    let (low_expr, ok) = try_as<&ast::BinaryExpr>(slice.low)
    if not ok or slice.high != nil {
        return false
    }
    let is_len_call = function(expr: ast::Expr) -> boolean {
        let (call, ok) = try_as<&ast::CallExpr>(expr)
        if not ok or call.args.length() != 1 {
            return false
        }
        return same_object(info, substr, call.args[0]) and typeutil::callee(info, call) == builtin_len
    }
    let substr_len = const_substr_len(info, substr)
    when ek is {
        edge::BINARY_EXPR_X => {
            let k_val = info.types[low_expr.y].value
            if k_val == nil {
                return low_expr.op == token::ADD and is_len_call(low_expr.y)
            } else {
                let (k_int, ok) = constant::int64_val(k_val)
                return ok and substr_len == k_int as integer
            }
        }
        edge::BINARY_EXPR_Y => {
            let k_val = info.types[low_expr.x].value
            if k_val == nil {
                return low_expr.op == token::ADD and is_len_call(low_expr.x)
            } else {
                let (k_int, ok) = constant::int64_val(k_val)
                return ok and substr_len == k_int as integer
            }
        }
    }
    return false
}

// is_slice_index_guarded reports whether a use of the index variable i (at the given cursor)
// inside a slice expression is dominated by a nonnegative guard.
// A use is considered guarded if any of the following are true:
// - It is inside the Body of an IfStmt whose condition is a nonnegative check on i.
// - It is inside the Else of an IfStmt whose condition is a negative check on i.
// - It is preceded (in the same block) by an IfStmt whose condition is a
// negative check on i with a terminating body (e.g., early return).
// Conversely, a use is immediately rejected if:
// - It is inside the Body of an IfStmt whose condition is a negative check on i.
// - It is inside the Else of an IfStmt whose condition is a nonnegative check on i.
// We have already checked (see [hasModifyingUses]) that there are no
// intervening uses (incl. via aliases) of i that might alter its value.
function is_slice_index_guarded(info: &types::Info, cur: inspector::Cursor, i_obj: types::Object) -> boolean {
    for anc in cur.enclosing() {
        when anc.parent_edge_kind() is {
            edge::IF_STMT_BODY | edge::IF_STMT_ELSE => {
                let if_stmt = assert_as<&ast::IfStmt>(anc.parent().node())
                let mutable check = cond_checks_idx(info, if_stmt.cond, i_obj)
                if anc.parent_edge_kind() == edge::IF_STMT_ELSE {
                    check = -check
                }
                if check > 0 {
                    return true
                }
                if check < 0 {
                    return false
                }
            }
            edge::BLOCK_STMT_LIST => {
                {
                    let (mutable sib, mutable ok) = anc.prev_sibling()
                    while ok {
                        let (if_stmt, ok) = try_as<&ast::IfStmt>(sib.node())
                        if ok and cond_checks_idx(info, if_stmt.cond, i_obj) < 0 and body_terminates(if_stmt.body) {
                            return true
                        }
                        (sib, ok) = sib.prev_sibling()
                    }
                }
            }
            edge::FUNC_DECL_BODY | edge::FUNC_LIT_BODY => {
                return false
            }
        }
    }
    return false
}

// cond_checks_idx reports whether cond is a BinaryExpr that checks
// the index variable iObj for negativity or non-negativity.
// Returns -1 for negative (e.g. i < 0), +1 for nonnegative (e.g. i >= 0), 0 otherwise.
function cond_checks_idx(info: &types::Info, cond: ast::Expr, i_obj: types::Object) -> integer {
    let (bin_expr, ok) = try_as<&ast::BinaryExpr>(cond)
    if not ok {
        return 0
    }
    return check_idx_comparison(info, bin_expr, i_obj)
}

// body_terminates reports whether the given block statement unconditionally
// terminates execution (via return, break, continue, or goto).
function body_terminates(block: &ast::BlockStmt) -> boolean {
    if block.list.length() == 0 {
        return false
    }
    let last = block.list[block.list.length() - 1]
    when last is {
        &ast::ReturnStmt | &ast::BranchStmt => {
            return true
        }
    }
    return false
}

// same_object reports whether we know that the expressions resolve to the same object.
function same_object(info: &types::Info, expr1: ast::Expr, expr2: ast::Expr) -> boolean {
    {
        let (ident1, ok) = try_as<&ast::Ident>(expr1)
        if ok {
            {
                let (ident2, ok) = try_as<&ast::Ident>(expr2)
                if ok {
                    let (uses1, ok1) = info.uses[ident1]
                    let (uses2, ok2) = info.uses[ident2]
                    return ok1 and ok2 and uses1 == uses2
                }
            }
        }
    }
    return false
}
