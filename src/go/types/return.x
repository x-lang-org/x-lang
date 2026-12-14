// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements isTerminating.

// Translated from go1.27.5 src/go/types/return.go
module types

import go.ast
import go.token

// Checker.is_terminating reports if s is a terminating statement.
// If s is labeled, label is the label name; otherwise s
// is "".
function (mutable check: &Checker).is_terminating(s: ast::Stmt, label: string) -> boolean {
    when s is {
        _ => {
            panic("unreachable")
        }
        &ast::BadStmt | &ast::DeclStmt | &ast::EmptyStmt | &ast::SendStmt | &ast::IncDecStmt | &ast::AssignStmt | &ast::GoStmt | &ast::DeferStmt | &ast::RangeStmt => {
        }
        &ast::LabeledStmt as s => {
            return check.is_terminating(s.stmt, s.label.name)
        }
        &ast::ExprStmt as s => {
            {
                let (call, ok) = try_as<&ast::CallExpr>(ast::unparen(s.x))
                if ok and check.environment.is_panic[call] {
                    return true
                }
            }
        }
        &ast::ReturnStmt => {
            return true
        }
        &ast::BranchStmt as s => {
            if s.tok == token::GOTO or s.tok == token::FALLTHROUGH {
                return true
            }
        }
        &ast::BlockStmt as s => {
            return check.is_terminating_list(s.list, "")
        }
        &ast::IfStmt as s => {
            if s.else != nil and check.is_terminating(s.body, "") and check.is_terminating(s.else, "") {
                return true
            }
        }
        &ast::SwitchStmt as s => {
            return check.is_terminating_switch(s.body, label)
        }
        &ast::TypeSwitchStmt as s => {
            return check.is_terminating_switch(s.body, label)
        }
        &ast::SelectStmt as s => {
            for s in s.body.list {
                let cc = assert_as<&ast::CommClause>(s)
                if not check.is_terminating_list(cc.body, "") or has_break_list(cc.body, label, true) {
                    return false
                }
            }
            return true
        }
        &ast::ForStmt as s => {
            if s.cond == nil and not has_break(s.body, label, true) {
                return true
            }
        }
    }
    return false
}

function (mutable check: &Checker).is_terminating_list(list: [ast::Stmt], label: string) -> boolean {
    {
        let mutable i = list.length() - 1
        while i >= 0 {
            {
                let (_, ok) = try_as<&ast::EmptyStmt>(list[i])
                if not ok {
                    return check.is_terminating(list[i], label)
                }
            }
            i -= 1
        }
    }
    return false
}

function (mutable check: &Checker).is_terminating_switch(body: &ast::BlockStmt, label: string) -> boolean {
    let mutable has_default = false
    for s in body.list {
        let cc = assert_as<&ast::CaseClause>(s)
        if cc.list == nil {
            has_default = true
        }
        if not check.is_terminating_list(cc.body, "") or has_break_list(cc.body, label, true) {
            return false
        }
    }
    return has_default
}

// has_break reports if s is or contains a break statement
// referring to the label-ed statement or implicit-ly the
// closest outer breakable statement.
function has_break(s: ast::Stmt, label: string, implicit: boolean) -> boolean {
    when s is {
        _ => {
            panic("unreachable")
        }
        &ast::BadStmt | &ast::DeclStmt | &ast::EmptyStmt | &ast::ExprStmt | &ast::SendStmt | &ast::IncDecStmt | &ast::AssignStmt | &ast::GoStmt | &ast::DeferStmt | &ast::ReturnStmt => {
        }
        &ast::LabeledStmt as s => {
            return has_break(s.stmt, label, implicit)
        }
        &ast::BranchStmt as s => {
            if s.tok == token::BREAK {
                if s.label == nil {
                    return implicit
                }
                if s.label.name == label {
                    return true
                }
            }
        }
        &ast::BlockStmt as s => {
            return has_break_list(s.list, label, implicit)
        }
        &ast::IfStmt as s => {
            if has_break(s.body, label, implicit) or (s.else != nil and has_break(s.else, label, implicit)) {
                return true
            }
        }
        &ast::CaseClause as s => {
            return has_break_list(s.body, label, implicit)
        }
        &ast::SwitchStmt as s => {
            if label != "" and has_break(s.body, label, false) {
                return true
            }
        }
        &ast::TypeSwitchStmt as s => {
            if label != "" and has_break(s.body, label, false) {
                return true
            }
        }
        &ast::CommClause as s => {
            return has_break_list(s.body, label, implicit)
        }
        &ast::SelectStmt as s => {
            if label != "" and has_break(s.body, label, false) {
                return true
            }
        }
        &ast::ForStmt as s => {
            if label != "" and has_break(s.body, label, false) {
                return true
            }
        }
        &ast::RangeStmt as s => {
            if label != "" and has_break(s.body, label, false) {
                return true
            }
        }
    }
    return false
}

function has_break_list(list: [ast::Stmt], label: string, implicit: boolean) -> boolean {
    for s in list {
        if has_break(s, label, implicit) {
            return true
        }
    }
    return false
}
