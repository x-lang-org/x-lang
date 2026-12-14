// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements typechecking of statements.

// Translated from go1.27.5 src/go/types/stmt.go
module types

import go.ast
import go.constant
import go.token
import internal.types.errors as .
import slices

// decl may be nil
function (mutable check: &Checker).func_body(decl: &DeclInfo, name: string, mutable sig: &Signature, mutable body: &ast::BlockStmt, iota: constant::Value) {
    if check.conf.ignore_func_bodies {
        panic("function body not ignored")
    }
    if check.conf.trace {
        check.trace(body.pos(), "-- %s: %s", name, sig)
    }
    defer function(env: Environment, indent: integer) {
        check.environment = env
        check.indent = indent
    }(check.environment, check.indent)
    check.environment = Environment { decl: decl, scope: sig.scope, version: check.environment.version, iota: iota, sig: sig }
    check.indent = 0
    check.stmt_list(0, body.list)
    if check.environment.has_label {
        check.labels(body)
    }
    if sig.results_field.len() > 0 and not check.is_terminating(body, "") {
        check.error(body.rbrace as AtPos, MISSING_RETURN, "missing return")
    }
    check.usage(sig.scope)
}

function (mutable check: &Checker).usage(scope: &Scope) {
    let need_use = function(kind: VarKind) -> boolean {
        return not (kind == RECV_VAR or kind == PARAM_VAR or kind == RESULT_VAR)
    }
    let mutable unused: [&Var] = nil
    for (name, elem) in scope.elems {
        elem = resolve(name, elem)
        {
            let (v, _) = try_as<&Var>(elem)
            if v != nil and need_use(v.kind_field) and not check.used_vars[v] {
                unused = unused.appending(v)
            }
        }
    }
    slices::sort_func(unused, function(a: &Var, b: &Var) -> integer {
        return cmp_pos(a.object.pos_field, b.object.pos_field)
    })
    for v in unused {
        check.soft_errorf(v, UNUSED_VAR, "declared and not used: %s", v.object.name_field)
    }
    for scope in scope.children_field {
        if not scope.is_func {
            check.usage(scope)
        }
    }
}

// StmtContext is a bitset describing which
// control-flow statements are permissible,
// and provides additional context information
// for better error messages.
type StmtContext = uint

// permissible control-flow statements
const BREAK_OK: StmtContext = 1

const CONTINUE_OK: StmtContext = 2

const FALLTHROUGH_OK: StmtContext = 4

// additional context information
const FINAL_SWITCH_CASE: StmtContext = 8

const IN_TYPE_SWITCH: StmtContext = 16

function (mutable check: &Checker).simple_stmt(s: ast::Stmt) {
    if s != nil {
        check.stmt(0, s)
    }
}

function trim_trailing_empty_stmts(list: [ast::Stmt]) -> [ast::Stmt] {
    {
        let mutable i = list.length()
        while i > 0 {
            {
                let (_, ok) = try_as<&ast::EmptyStmt>(list[i - 1])
                if not ok {
                    return list[..<i]
                }
            }
            i -= 1
        }
    }
    return nil
}

function (mutable check: &Checker).stmt_list(ctxt: StmtContext, mutable list: [ast::Stmt]) {
    let ok = ctxt & FALLTHROUGH_OK != 0
    let inner = ctxt & ~(FALLTHROUGH_OK as StmtContext)
    list = trim_trailing_empty_stmts(list)
    for (i, s) in list {
        let mutable inner = inner
        if ok and i + 1 == list.length() {
            inner |= FALLTHROUGH_OK
        }
        check.stmt(inner, s)
    }
}

function (mutable check: &Checker).multiple_defaults(list: [ast::Stmt]) {
    let mutable first: ast::Stmt = nil
    for s in list {
        let mutable d: ast::Stmt = nil
        when s is {
            &ast::CaseClause as c => {
                if c.list.length() == 0 {
                    d = s
                }
            }
            &ast::CommClause as c => {
                if c.comm == nil {
                    d = s
                }
            }
            _ => {
                check.error(s, INVALID_SYNTAX_TREE, "case/communication clause expected")
            }
        }
        if d != nil {
            if first != nil {
                check.errorf(d, DUPLICATE_DEFAULT, "multiple defaults (first at %s)", check.fset.position(first.pos()))
            } else {
                first = d
            }
        }
    }
}

function (mutable check: &Checker).open_scope(node: ast::Node, comment: string) {
    let scope = new_scope(check.environment.scope, node.pos(), node.end(), comment)
    check.record_scope(node, scope)
    check.environment.scope = scope
}

function (mutable check: &Checker).close_scope() {
    check.environment.scope = check.environment.scope.parent()
}

function assign_op(op: token::Token) -> token::Token {
    if token::ADD_ASSIGN <= op and op <= token::AND_NOT_ASSIGN {
        return op + token::ADD - token::ADD_ASSIGN
    }
    return token::ILLEGAL
}

function (mutable check: &Checker).suspended_call(keyword: string, call: &ast::CallExpr) {
    let mutable x = Operand {}
    let mutable msg: string = ""
    let mutable code: Code = 0
    when check.raw_expr(nil, &x, call, nil, false) is {
        CONVERSION => {
            msg = "requires function call, not conversion"
            code = INVALID_DEFER
            if keyword == "go" {
                code = INVALID_GO
            }
        }
        EXPRESSION => {
            msg = "discards result of"
            code = UNUSED_RESULTS
        }
        STATEMENT => {
            return
        }
        _ => {
            panic("unreachable")
        }
    }
    check.errorf(&x, code, "%s %s %s", keyword, msg, &x)
}

// go_val returns the Go value for val, or nil.
function go_val(val: constant::Value) -> any {
    if val == nil {
        return nil
    }
    when val.kind() is {
        constant::INT => {
            {
                let (x, ok) = constant::int64_val(val)
                if ok {
                    return x
                }
            }
            {
                let (x, ok) = constant::uint64_val(val)
                if ok {
                    return x
                }
            }
        }
        constant::FLOAT => {
            {
                let (x, ok) = constant::float64_val(val)
                if ok {
                    return x
                }
            }
        }
        constant::STRING => {
            return constant::string_val(val)
        }
    }
    return nil
}

type ValueMap = {any: [ValueType]}

struct ValueType {
    pos: token::Pos,
    typ: Type,
}

function (mutable check: &Checker).case_values(mutable x: &Operand, values: [ast::Expr], mutable seen: ValueMap) {
    label 'l:
    for e in values {
        let mutable v = Operand {}
        check.expr(nil, &v, e)
        if not x.is_valid() or not v.is_valid() {
            continue 'l
        }
        check.convert_untyped(&v, x.typ())
        if not v.is_valid() {
            continue 'l
        }
        let mutable res = v
        check.comparison(&res, x, token::EQL, true)
        if not res.is_valid() {
            continue 'l
        }
        if v.mode() != CONSTANT_ {
            continue 'l
        }
        {
            let val = go_val(v.val)
            if val != nil {
                for vt in seen[val] {
                    if identical(v.typ(), vt.typ) {
                        let mutable err = check.new_error(DUPLICATE_CASE)
                        err.addf(&v, "duplicate case %s in expression switch", &v)
                        err.addf(vt.pos as AtPos, "previous case")
                        err.report()
                        continue 'l
                    }
                }
                seen[val] = seen[val].appending(ValueType { pos: v.pos(), typ: v.typ() })
            }
        }
    }
}

// Checker.is_nil reports whether the expression e denotes the predeclared value nil.
function (mutable check: &Checker).is_nil(e: ast::Expr) -> boolean {
    {
        let (name, _) = try_as<&ast::Ident>(ast::unparen(e))
        if name != nil {
            let (_, ok) = try_as<&Nil>(check.environment.lookup(name.name))
            return ok
        }
    }
    return false
}

// Checker.case_types typechecks the type expressions of a type case, checks for duplicate types
// using the seen map, and verifies that each type is valid with respect to the type of
// the operand x corresponding to the type switch expression. If that expression is not
// valid, x must be nil.
// switch <x>.(type) {
// case <types>: ...
// ...
// }
// caseTypes returns the case-specific type for a variable v introduced through a short
// variable declaration by the type switch:
// switch v := <x>.(type) {
// case <types>: // T is the type of <v> in this case
// ...
// }
// If there is exactly one type expression, T is the type of that expression. If there
// are multiple type expressions, or if predeclared nil is among the types, the result
// is the type of x. If x is invalid (nil), the result is the invalid type.
function (mutable check: &Checker).case_types(mutable x: &Operand, types: [ast::Expr], mutable seen: {Type: ast::Expr}) -> Type {
    let mutable t_1: Type = nil
    let mutable dummy = Operand {}
    label 'l:
    for e in types {
        if check.is_nil(e) {
            t_1 = nil
            check.expr(nil, &dummy, e)
        } else {
            t_1 = check.var_type(e)
            if not is_valid(t_1) {
                continue 'l
            }
        }
        for (t, other) in seen {
            if (t_1 == nil and t == nil) or (t_1 != nil and t != nil and identical(t_1, t)) {
                let mutable ts = "nil"
                if t_1 != nil {
                    ts = type_string(t_1, check.qualifier)
                }
                let mutable err = check.new_error(DUPLICATE_CASE)
                err.addf(e, "duplicate case %s in type switch", ts)
                err.addf(other, "previous case")
                err.report()
                continue 'l
            }
        }
        seen[t_1] = e
        if x != nil and t_1 != nil {
            check.type_assertion(e, x, t_1, true)
        }
    }
    if types.length() != 1 or t_1 == nil {
        t_1 = typ[INVALID]
        if x != nil {
            t_1 = x.typ()
        }
    }
    assert(t_1 != nil)
    return t_1
}

// TODO(gri) Once we are certain that typeHash is correct in all situations, use this version of caseTypes instead.
// (Currently it may be possible that different types have identical names and import paths due to ImporterFrom.)
function (mutable check: &Checker).case_types_currently_unused(mutable x: &Operand, xtyp: &Interface, types: [ast::Expr], mutable seen: {string: ast::Expr}) -> Type {
    let mutable t: Type = nil
    let mutable dummy = Operand {}
    label 'l:
    for e in types {
        let mutable hash: string = ""
        if check.is_nil(e) {
            check.expr(nil, &dummy, e)
            t = nil
            hash = "<nil>"
        } else {
            t = check.var_type(e)
            if not is_valid(t) {
                continue 'l
            }
            panic("enable typeHash(T, nil)")
        }
        {
            let other = seen[hash]
            if other != nil {
                let mutable ts = "nil"
                if t != nil {
                    ts = type_string(t, check.qualifier)
                }
                let mutable err = check.new_error(DUPLICATE_CASE)
                err.addf(e, "duplicate case %s in type switch", ts)
                err.addf(other, "previous case")
                err.report()
                continue 'l
            }
        }
        seen[hash] = e
        if t != nil {
            check.type_assertion(e, x, t, true)
        }
    }
    if types.length() != 1 or t == nil {
        t = typ[INVALID]
        if x != nil {
            t = x.typ()
        }
    }
    assert(t != nil)
    return t
}

// Checker.stmt typechecks statement s.
function (mutable check: &Checker).stmt(ctxt: StmtContext, s: ast::Stmt) {
    if DEBUG {
        defer function(scope: &Scope) {
            {
                let p = recover()
                if p != nil {
                    panic(p)
                }
            }
            assert(scope == check.environment.scope)
        }(check.environment.scope)
    }
    defer check.process_delayed(check.delayed.length())
    let mutable inner = ctxt & ~((FALLTHROUGH_OK | FINAL_SWITCH_CASE | IN_TYPE_SWITCH) as StmtContext)
    {
        let s = s
        when s is {
            &ast::BadStmt | &ast::EmptyStmt => {
            }
            &ast::DeclStmt as s => {
                check.decl_stmt(s.decl)
            }
            &ast::LabeledStmt as s => {
                check.environment.has_label = true
                check.stmt(ctxt, s.stmt)
            }
            &ast::ExprStmt as s => {
                let mutable x = Operand {}
                let kind = check.raw_expr(nil, &x, s.x, nil, false)
                let mutable msg: string = ""
                let mutable code: Code = 0
                when x.mode() is {
                    BUILTIN => {
                        msg = "must be called"
                        code = UNCALLED_BUILTIN
                    }
                    TYPEXPR => {
                        msg = "is not an expression"
                        code = NOT_AN_EXPR
                    }
                    _ => {
                        if kind == STATEMENT {
                            return
                        }
                        msg = "is not used"
                        code = UNUSED_EXPR
                    }
                }
                check.errorf(&x, code, "%s %s", &x, msg)
            }
            &ast::SendStmt as s => {
                let mutable ch = Operand {}
                let mutable val = Operand {}
                check.expr(nil, &ch, s.chan)
                check.generic_expr(&val, s.value, nil)
                if not ch.is_valid() or not val.is_valid() {
                    return
                }
                {
                    let elem = check.chan_elem(in_node(s, s.arrow), &ch, false)
                    if elem != nil {
                        check.assignment(&val, elem, "send")
                    }
                }
            }
            &ast::IncDecStmt as s => {
                let mutable op: token::Token = 0
                when s.tok is {
                    token::INC => {
                        op = token::ADD
                    }
                    token::DEC => {
                        op = token::SUB
                    }
                    _ => {
                        check.errorf(in_node(s, s.tok_pos), INVALID_SYNTAX_TREE, "unknown inc/dec operation %s", s.tok)
                        return
                    }
                }
                let mutable x = Operand {}
                check.expr(nil, &x, s.x)
                if not x.is_valid() {
                    return
                }
                if not all_numeric(x.typ()) {
                    check.errorf(s.x, NON_NUMERIC_INC_DEC, INVALID_OP + "%s%s (non-numeric type %s)", s.x, s.tok, x.typ())
                    return
                }
                let y = &ast::BasicLit { value_pos: s.x.pos(), kind: token::INT, value: "1" }
                check.binary(&x, nil, s.x, y, op, s.tok_pos)
                if not x.is_valid() {
                    return
                }
                check.assign_var(s.x, nil, &x, "assignment")
            }
            &ast::AssignStmt as s => {
                when s.tok is {
                    token::ASSIGN | token::DEFINE => {
                        if s.lhs.length() == 0 {
                            check.error(s, INVALID_SYNTAX_TREE, "missing lhs in assignment")
                            return
                        }
                        if s.tok == token::DEFINE {
                            check.short_var_decl(in_node(s, s.tok_pos), s.lhs, s.rhs)
                        } else {
                            check.assign_vars(s.lhs, s.rhs)
                        }
                    }
                    _ => {
                        if s.lhs.length() != 1 or s.rhs.length() != 1 {
                            check.errorf(in_node(s, s.tok_pos), MULTI_VAL_ASSIGN_OP, "assignment operation %s requires single-valued expressions", s.tok)
                            return
                        }
                        let op = assign_op(s.tok)
                        if op == token::ILLEGAL {
                            check.errorf(s.tok_pos as AtPos, INVALID_SYNTAX_TREE, "unknown assignment operation %s", s.tok)
                            return
                        }
                        let mutable x = Operand {}
                        check.binary(&x, nil, s.lhs[0], s.rhs[0], op, s.tok_pos)
                        if not x.is_valid() {
                            return
                        }
                        check.assign_var(s.lhs[0], nil, &x, "assignment")
                    }
                }
            }
            &ast::GoStmt as s => {
                check.suspended_call("go", s.call)
            }
            &ast::DeferStmt as s => {
                check.suspended_call("defer", s.call)
            }
            &ast::ReturnStmt as s => {
                let mutable res = check.environment.sig.results_field
                if s.results.length() == 0 and res.len() > 0 and res.vars[0].object.name_field != "" {
                    for obj in res.vars {
                        {
                            let alt = check.environment.lookup(obj.object.name_field)
                            if alt != nil and alt != obj {
                                let mutable err = check.new_error(OUT_OF_SCOPE_RESULT)
                                err.addf(s, "result parameter %s not in scope at return", obj.object.name_field)
                                err.addf(alt, "inner declaration of %s", obj)
                                err.report()
                            }
                        }
                    }
                } else {
                    let mutable lhs: [&Var] = nil
                    if res.len() > 0 {
                        lhs = res.vars
                    }
                    check.init_vars(lhs, s.results, s)
                }
            }
            &ast::BranchStmt as s => {
                if s.label != nil {
                    check.environment.has_label = true
                    return
                }
                when s.tok is {
                    token::BREAK => {
                        if ctxt & BREAK_OK == 0 {
                            check.error(s, MISPLACED_BREAK, "break not in for, switch, or select statement")
                        }
                    }
                    token::CONTINUE => {
                        if ctxt & CONTINUE_OK == 0 {
                            check.error(s, MISPLACED_CONTINUE, "continue not in for statement")
                        }
                    }
                    token::FALLTHROUGH => {
                        if ctxt & FALLTHROUGH_OK == 0 {
                            let mutable msg: string = ""
                            when {
                                ctxt & FINAL_SWITCH_CASE != 0 => {
                                    msg = "cannot fallthrough final case in switch"
                                }
                                ctxt & IN_TYPE_SWITCH != 0 => {
                                    msg = "cannot fallthrough in type switch"
                                }
                                _ => {
                                    msg = "fallthrough statement out of place"
                                }
                            }
                            check.error(s, MISPLACED_FALLTHROUGH, msg)
                        }
                    }
                    _ => {
                        check.errorf(s, INVALID_SYNTAX_TREE, "branch statement: %s", s.tok)
                    }
                }
            }
            &ast::BlockStmt as s => {
                check.open_scope(s, "block")
                defer check.close_scope()
                check.stmt_list(inner, s.list)
            }
            &ast::IfStmt as s => {
                check.open_scope(s, "if")
                defer check.close_scope()
                check.simple_stmt(s.init)
                let mutable x = Operand {}
                check.expr(nil, &x, s.cond)
                if x.is_valid() and not all_boolean(x.typ()) {
                    check.error(s.cond, INVALID_COND, "non-boolean condition in if statement")
                }
                check.stmt(inner, s.body)
                when s.else is {
                    nil | &ast::BadStmt => {
                    }
                    &ast::IfStmt | &ast::BlockStmt => {
                        check.stmt(inner, s.else)
                    }
                    _ => {
                        check.error(s.else, INVALID_SYNTAX_TREE, "invalid else branch in if statement")
                    }
                }
            }
            &ast::SwitchStmt as s => {
                inner |= BREAK_OK
                check.open_scope(s, "switch")
                defer check.close_scope()
                check.simple_stmt(s.init)
                let mutable x = Operand {}
                if s.tag != nil {
                    check.expr(nil, &x, s.tag)
                    check.assignment(&x, nil, "switch expression")
                    if x.is_valid() and not comparable_val(x.typ()) and not has_nil(x.typ()) {
                        check.errorf(&x, INVALID_EXPR_SWITCH, "cannot switch on %s (%s is not comparable)", &x, x.typ())
                        x.invalidate()
                    }
                } else {
                    x.mode_ = CONSTANT_
                    x.typ_ = typ[BOOL]
                    x.val = constant::make_bool(true)
                    x.expr = &ast::Ident { name_pos: s.body.lbrace, name: "true" }
                }
                check.multiple_defaults(s.body.list)
                let seen = ValueMap::new()
                for (i, c) in s.body.list {
                    let (clause, _) = try_as<&ast::CaseClause>(c)
                    if clause == nil {
                        check.error(c, INVALID_SYNTAX_TREE, "incorrect expression switch case")
                        continue
                    }
                    check.case_values(&x, clause.list, seen)
                    check.open_scope(clause, "case")
                    let mutable inner = inner
                    if i + 1 < s.body.list.length() {
                        inner |= FALLTHROUGH_OK
                    } else {
                        inner |= FINAL_SWITCH_CASE
                    }
                    check.stmt_list(inner, clause.body)
                    check.close_scope()
                }
            }
            &ast::TypeSwitchStmt as s => {
                inner |= BREAK_OK | IN_TYPE_SWITCH
                check.open_scope(s, "type switch")
                defer check.close_scope()
                check.simple_stmt(s.init)
                let mutable lhs: &ast::Ident = nil
                let mutable rhs: ast::Expr = nil
                when s.assign is {
                    &ast::ExprStmt as guard => {
                        rhs = guard.x
                    }
                    &ast::AssignStmt as guard => {
                        if guard.lhs.length() != 1 or guard.tok != token::DEFINE or guard.rhs.length() != 1 {
                            check.error(s, INVALID_SYNTAX_TREE, "incorrect form of type switch guard")
                            return
                        }
                        (lhs, _) = try_as<&ast::Ident>(guard.lhs[0])
                        if lhs == nil {
                            check.error(s, INVALID_SYNTAX_TREE, "incorrect form of type switch guard")
                            return
                        }
                        if lhs.name == "_" {
                            check.soft_errorf(lhs, NO_NEW_VAR, "no new variable on left side of :=")
                            lhs = nil
                        } else {
                            check.record_def(lhs, nil)
                        }
                        rhs = guard.rhs[0]
                    }
                    _ => {
                        check.error(s, INVALID_SYNTAX_TREE, "incorrect form of type switch guard")
                        return
                    }
                }
                let (expr, _) = try_as<&ast::TypeAssertExpr>(rhs)
                if expr == nil or expr.type != nil {
                    check.error(s, INVALID_SYNTAX_TREE, "incorrect form of type switch guard")
                    return
                }
                let mutable sx: &Operand = nil
                {
                    let mutable x = Operand {}
                    check.expr(nil, &x, expr.x)
                    if x.is_valid() {
                        if is_type_param(x.typ()) {
                            check.errorf(&x, INVALID_TYPE_SWITCH, "cannot use type switch on type parameter value %s", &x)
                        } else if is_interface(x.typ()) {
                            sx = &x
                        } else {
                            check.errorf(&x, INVALID_TYPE_SWITCH, "%s is not an interface", &x)
                        }
                    }
                }
                check.multiple_defaults(s.body.list)
                let mutable lhs_vars: [&Var] = nil
                let seen = ({Type: ast::Expr})::new()
                for s in s.body.list {
                    let (clause, _) = try_as<&ast::CaseClause>(s)
                    if clause == nil {
                        check.error(s, INVALID_SYNTAX_TREE, "incorrect type switch case")
                        continue
                    }
                    let t = check.case_types(sx, clause.list, seen)
                    check.open_scope(clause, "case")
                    if lhs != nil {
                        let obj = new_var_inner(LOCAL_VAR, lhs.pos(), check.pkg, lhs.name, t)
                        check.declare(check.environment.scope, nil, obj, clause.colon)
                        check.record_implicit(clause, obj)
                        lhs_vars = lhs_vars.appending(obj)
                    }
                    check.stmt_list(inner, clause.body)
                    check.close_scope()
                }
                if lhs != nil {
                    let mutable used: boolean = false
                    for v in lhs_vars {
                        if check.used_vars[v] {
                            used = true
                        }
                        check.used_vars[v] = true
                    }
                    if not used {
                        check.soft_errorf(lhs, UNUSED_VAR, "%s declared and not used", lhs.name)
                    }
                }
            }
            &ast::SelectStmt as s => {
                inner |= BREAK_OK
                check.multiple_defaults(s.body.list)
                for s in s.body.list {
                    let (clause, _) = try_as<&ast::CommClause>(s)
                    if clause == nil {
                        continue
                    }
                    let mutable valid = false
                    let mutable rhs: ast::Expr = nil
                    when clause.comm is {
                        nil | &ast::SendStmt => {
                            valid = true
                        }
                        &ast::AssignStmt as s => {
                            if s.rhs.length() == 1 {
                                rhs = s.rhs[0]
                            }
                        }
                        &ast::ExprStmt as s => {
                            rhs = s.x
                        }
                    }
                    if rhs != nil {
                        {
                            let (x, _) = try_as<&ast::UnaryExpr>(ast::unparen(rhs))
                            if x != nil and x.op == token::ARROW {
                                valid = true
                            }
                        }
                    }
                    if not valid {
                        check.error(clause.comm, INVALID_SELECT_CASE, "select case must be send or receive (possibly with assignment)")
                        continue
                    }
                    check.open_scope(s, "case")
                    if clause.comm != nil {
                        check.stmt(inner, clause.comm)
                    }
                    check.stmt_list(inner, clause.body)
                    check.close_scope()
                }
            }
            &ast::ForStmt as s => {
                inner |= BREAK_OK | CONTINUE_OK
                check.open_scope(s, "for")
                defer check.close_scope()
                check.simple_stmt(s.init)
                if s.cond != nil {
                    let mutable x = Operand {}
                    check.expr(nil, &x, s.cond)
                    if x.is_valid() and not all_boolean(x.typ()) {
                        check.error(s.cond, INVALID_COND, "non-boolean condition in for statement")
                    }
                }
                check.simple_stmt(s.post)
                {
                    let (s, _) = try_as<&ast::AssignStmt>(s.post)
                    if s != nil and s.tok == token::DEFINE {
                        check.soft_errorf(s, INVALID_POST_DECL, "cannot declare in post statement")
                        check.use(s.lhs...)
                    }
                }
                check.stmt(inner, s.body)
            }
            &ast::RangeStmt as s => {
                inner |= BREAK_OK | CONTINUE_OK
                let mutable tok_pos = s.tok_pos
                if not tok_pos.is_valid() {
                    tok_pos = s.for
                }
                check.range_stmt(inner, s, in_node(s, tok_pos), s.key, s.value, nil, s.x, s.tok == token::DEFINE)
            }
            _ => {
                check.error(s, INVALID_SYNTAX_TREE, "invalid statement")
            }
        }
    }
}
