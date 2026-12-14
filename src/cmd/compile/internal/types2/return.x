// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements isTerminating.

// Translated from go1.27.5 src/cmd/compile/internal/types2/return.go
module types2

import cmd.compile.internal.syntax

// Checker.is_terminating reports if s is a terminating statement.
// If s is labeled, label is the label name; otherwise s
// is "".
function (mutable check: &Checker).is_terminating(s: syntax::Stmt, label: string) -> boolean {
    when s is {
        _ => {
            panic("unreachable")
        }
        &syntax::DeclStmt | &syntax::EmptyStmt | &syntax::SendStmt | &syntax::AssignStmt | &syntax::CallStmt => {
        }
        &syntax::LabeledStmt as s => {
            return check.is_terminating(s.stmt, s.label.value)
        }
        &syntax::ExprStmt as s => {
            {
                let (call, ok) = try_as<&syntax::CallExpr>(syntax::unparen(s.x))
                if ok and check.environment.is_panic[call] {
                    return true
                }
            }
        }
        &syntax::ReturnStmt => {
            return true
        }
        &syntax::BranchStmt as s => {
            if s.tok == syntax::GOTO or s.tok == syntax::FALLTHROUGH {
                return true
            }
        }
        &syntax::BlockStmt as s => {
            return check.is_terminating_list(s.list, "")
        }
        &syntax::IfStmt as s => {
            if s.else != nil and check.is_terminating(s.then, "") and check.is_terminating(s.else, "") {
                return true
            }
        }
        &syntax::SwitchStmt as s => {
            return check.is_terminating_switch(s.body, label)
        }
        &syntax::SelectStmt as s => {
            for cc in s.body {
                if not check.is_terminating_list(cc.body, "") or has_break_list(cc.body, label, true) {
                    return false
                }
            }
            return true
        }
        &syntax::ForStmt as s => {
            {
                let (_, ok) = try_as<&syntax::RangeClause>(s.init)
                if ok {
                    break
                }
            }
            if s.cond == nil and not has_break(s.body, label, true) {
                return true
            }
        }
    }
    return false
}

function (mutable check: &Checker).is_terminating_list(list: [syntax::Stmt], label: string) -> boolean {
    {
        let mutable i = list.length() - 1
        while i >= 0 {
            {
                let (_, ok) = try_as<&syntax::EmptyStmt>(list[i])
                if not ok {
                    return check.is_terminating(list[i], label)
                }
            }
            i -= 1
        }
    }
    return false
}

function (mutable check: &Checker).is_terminating_switch(body: [&syntax::CaseClause], label: string) -> boolean {
    let mutable has_default = false
    for cc in body {
        if cc.cases == nil {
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
function has_break(s: syntax::Stmt, label: string, implicit: boolean) -> boolean {
    when s is {
        _ => {
            panic("unreachable")
        }
        &syntax::DeclStmt | &syntax::EmptyStmt | &syntax::ExprStmt | &syntax::SendStmt | &syntax::AssignStmt | &syntax::CallStmt | &syntax::ReturnStmt => {
        }
        &syntax::LabeledStmt as s => {
            return has_break(s.stmt, label, implicit)
        }
        &syntax::BranchStmt as s => {
            if s.tok == syntax::BREAK {
                if s.label == nil {
                    return implicit
                }
                if s.label.value == label {
                    return true
                }
            }
        }
        &syntax::BlockStmt as s => {
            return has_break_list(s.list, label, implicit)
        }
        &syntax::IfStmt as s => {
            if has_break(s.then, label, implicit) or (s.else != nil and has_break(s.else, label, implicit)) {
                return true
            }
        }
        &syntax::SwitchStmt as s => {
            if label != "" and has_break_case_list(s.body, label, false) {
                return true
            }
        }
        &syntax::SelectStmt as s => {
            if label != "" and has_break_comm_list(s.body, label, false) {
                return true
            }
        }
        &syntax::ForStmt as s => {
            if label != "" and has_break(s.body, label, false) {
                return true
            }
        }
    }
    return false
}

function has_break_list(list: [syntax::Stmt], label: string, implicit: boolean) -> boolean {
    for s in list {
        if has_break(s, label, implicit) {
            return true
        }
    }
    return false
}

function has_break_case_list(list: [&syntax::CaseClause], label: string, implicit: boolean) -> boolean {
    for s in list {
        if has_break_list(s.body, label, implicit) {
            return true
        }
    }
    return false
}

function has_break_comm_list(list: [&syntax::CommClause], label: string, implicit: boolean) -> boolean {
    for s in list {
        if has_break_list(s.body, label, implicit) {
            return true
        }
    }
    return false
}
