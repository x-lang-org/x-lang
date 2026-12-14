// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/branches.go
module syntax

import fmt

// check_branches checks correct use of labels and branch
// statements (break, continue, fallthrough, goto) in a function body.
// It catches:
// - misplaced breaks, continues, and fallthroughs
// - bad labeled breaks and continues
// - invalid, unused, duplicate, and missing labels
// - gotos jumping over variable declarations and into blocks
function check_branches(mutable body: &BlockStmt, errh: ErrorHandler) {
    if body == nil {
        return
    }
    let mutable ls = &LabelScope { errh: errh }
    let fwd_gotos = ls.block_branches(nil, Targets {}, nil, body.stmt.node.pos(), body.list)
    for fwd in fwd_gotos {
        let name = fwd.label.value
        {
            let mutable l = ls.labels[name]
            if l != nil {
                l.used = true
                ls.errf(fwd.label.expr.node.pos(), "goto %s jumps into block starting at %s", name, l.parent.start)
            } else {
                ls.errf(fwd.label.expr.node.pos(), "label %s not defined", name)
            }
        }
    }
    for l in ls.labels.values() {
        if not l.used {
            let mutable l = l.lstmt.label
            ls.errf(l.expr.node.pos(), "label %s defined and not used", l.value)
        }
    }
}

struct LabelScope {
    errh: ErrorHandler,
    labels: {string: &Label},
}

struct Label {
    parent: &Block,
    lstmt: &LabeledStmt,
    used: boolean,
}

struct Block {
    parent: &Block,
    start: Pos,
    lstmt: &LabeledStmt,
}

function (ls: &LabelScope).errf(pos: Pos, format: string, args: [any]...) {
    ls.errh(ErrorValue { pos: pos, msg: fmt::sprintf(format, args...) })
}

// LabelScope.declare declares the label introduced by s in block b and returns
// the new label. If the label was already declared, declare reports
// and error and the existing label is returned instead.
function (mutable ls: &LabelScope).declare(b: &Block, mutable s: &LabeledStmt) -> &Label {
    let name = s.label.value
    let mutable labels = ls.labels
    if labels == nil {
        labels = ({string: &Label})::new()
        ls.labels = labels
    } else {
        {
            let mutable alt = labels[name]
            if alt != nil {
                ls.errf(s.label.expr.node.pos(), "label %s already defined at %s", name, alt.lstmt.label.expr.node.pos().string())
                return alt
            }
        }
    }
    let l = &Label { parent: b, lstmt: s, used: false }
    labels[name] = l
    return l
}

// LabelScope.goto_target returns the labeled statement matching the given name and
// declared in block b or any of its enclosing blocks. The result is nil
// if the label is not defined, or doesn't match a valid labeled statement.
function (ls: &LabelScope).goto_target(mutable b: &Block, name: string) -> &LabeledStmt {
    {
        let mutable l = ls.labels[name]
        if l != nil {
            l.used = true
            while b != nil {
                if l.parent == b {
                    return l.lstmt
                }
                b = b.parent
            }
        }
    }
    return nil
}

let invalid = &LabeledStmt {}

// LabelScope.enclosing_target returns the innermost enclosing labeled statement matching
// the given name. The result is nil if the label is not defined, and invalid
// if the label is defined but doesn't label a valid labeled statement.
function (ls: &LabelScope).enclosing_target(mutable b: &Block, name: string) -> &LabeledStmt {
    {
        let mutable l = ls.labels[name]
        if l != nil {
            l.used = true
            while b != nil {
                if l.lstmt == b.lstmt {
                    return l.lstmt
                }
                b = b.parent
            }
            return invalid
        }
    }
    return nil
}

// Targets describes the target statements within which break
// or continue statements are valid.
struct Targets {
    breaks: Stmt,
    continues: &ForStmt,
    case_index: integer,
}

// LabelScope.block_branches processes a block's body starting at start and returns the
// list of unresolved (forward) gotos. parent is the immediately enclosing
// block (or nil), ctxt provides information about the enclosing statements,
// and lstmt is the labeled statement associated with this block, or nil.
function (mutable ls: &LabelScope).block_branches(parent: &Block, ctxt: Targets, mutable lstmt: &LabeledStmt, start: Pos, body: [Stmt]) -> [&BranchStmt] {
    let b = &Block { parent: parent, start: start, lstmt: lstmt }
    let mutable var_pos = Pos {}
    let mutable var_name: Expr = nil
    let mutable fwd_gotos: [&BranchStmt] = nil
    let mutable bad_gotos: [&BranchStmt] = nil
    let record_var_decl = function(pos: Pos, name: Expr) {
        var_pos = pos
        var_name = name
        bad_gotos = bad_gotos[..<0].extend(fwd_gotos)
    }
    let jumps_over_var_decl = function(fwd: &BranchStmt) -> boolean {
        if var_pos.is_known() {
            for bad in bad_gotos {
                if fwd == bad {
                    return true
                }
            }
        }
        return false
    }
    let inner_block = function(ctxt: Targets, start: Pos, body: [Stmt]) {
        fwd_gotos = fwd_gotos.extend(ls.block_branches(b, ctxt, lstmt, start, body))
    }
    let stmt_list = trim_trailing_empty_stmts(body)
    for (stmt_index, stmt) in stmt_list {
        lstmt = nil
        label 'l:
        when stmt is {
            &DeclStmt as s => {
                for d in s.decl_list {
                    {
                        let (mutable v, ok) = try_as<&VarDecl>(d)
                        if ok {
                            record_var_decl(v.decl.node.pos(), v.name_list[0])
                            break
                        }
                    }
                }
            }
            &LabeledStmt as s => {
                {
                    let name = s.label.value
                    if name != "_" {
                        let mutable l = ls.declare(b, s)
                        let mutable i = 0
                        for fwd in fwd_gotos {
                            if fwd.label.value == name {
                                fwd.target = s
                                l.used = true
                                if jumps_over_var_decl(fwd) {
                                    ls.errf(fwd.label.expr.node.pos(), "goto %s jumps over declaration of %s at %s", name, string_val(var_name), var_pos)
                                }
                            } else {
                                fwd_gotos[i] = fwd
                                i += 1
                            }
                        }
                        fwd_gotos = fwd_gotos[..<i]
                        lstmt = s
                    }
                }
                stmt = s.stmt
                jump 'l
            }
            &BranchStmt as s => {
                if s.label == nil {
                    when s.tok is {
                        BREAK_inner => {
                            {
                                let t = ctxt.breaks
                                if t != nil {
                                    s.target = t
                                } else {
                                    ls.errf(s.stmt.node.pos(), "break is not in a loop, switch, or select")
                                }
                            }
                        }
                        CONTINUE_inner => {
                            {
                                let t = ctxt.continues
                                if t != nil {
                                    s.target = t
                                } else {
                                    ls.errf(s.stmt.node.pos(), "continue is not in a loop")
                                }
                            }
                        }
                        FALLTHROUGH_inner => {
                            let mutable msg = "fallthrough statement out of place"
                            {
                                let (t, _) = try_as<&SwitchStmt>(ctxt.breaks)
                                if t != nil {
                                    {
                                        let (_, ok) = try_as<&TypeSwitchGuard>(t.tag)
                                        if ok {
                                            msg = "cannot fallthrough in type switch"
                                        } else if ctxt.case_index < 0 or stmt_index + 1 < stmt_list.length() {
                                        } else if ctxt.case_index + 1 == t.body.length() {
                                            msg = "cannot fallthrough final case in switch"
                                        } else {
                                            break
                                        }
                                    }
                                }
                            }
                            ls.errf(s.stmt.node.pos(), "%s", msg)
                        }
                        GOTO_inner => {
                            panic("invalid BranchStmt")
                        }
                        _ => {
                            panic("invalid BranchStmt")
                        }
                    }
                    break
                }
                let name = s.label.value
                when s.tok is {
                    BREAK_inner => {
                        {
                            let t = ls.enclosing_target(b, name)
                            if t != nil {
                                when t.stmt is {
                                    &SwitchStmt | &SelectStmt | &ForStmt as t => {
                                        s.target = t
                                    }
                                    _ => {
                                        ls.errf(s.label.expr.node.pos(), "invalid break label %s", name)
                                    }
                                }
                            } else {
                                ls.errf(s.label.expr.node.pos(), "break label not defined: %s", name)
                            }
                        }
                    }
                    CONTINUE_inner => {
                        {
                            let t = ls.enclosing_target(b, name)
                            if t != nil {
                                {
                                    let (t, ok) = try_as<&ForStmt>(t.stmt)
                                    if ok {
                                        s.target = t
                                    } else {
                                        ls.errf(s.label.expr.node.pos(), "invalid continue label %s", name)
                                    }
                                }
                            } else {
                                ls.errf(s.label.expr.node.pos(), "continue label not defined: %s", name)
                            }
                        }
                    }
                    GOTO_inner => {
                        {
                            let t = ls.goto_target(b, name)
                            if t != nil {
                                s.target = t
                            } else {
                                fwd_gotos = fwd_gotos.appending(s)
                            }
                        }
                    }
                    FALLTHROUGH_inner => {
                        panic("invalid BranchStmt")
                    }
                    _ => {
                        panic("invalid BranchStmt")
                    }
                }
            }
            &AssignStmt as s => {
                if s.op == DEF {
                    record_var_decl(s.simple_stmt.stmt.node.pos(), s.lhs)
                }
            }
            &BlockStmt as s => {
                let inner = Targets { breaks: ctxt.breaks, continues: ctxt.continues, case_index: -1 }
                inner_block(inner, s.stmt.node.pos(), s.list)
            }
            &IfStmt as s => {
                let inner = Targets { breaks: ctxt.breaks, continues: ctxt.continues, case_index: -1 }
                inner_block(inner, s.then.stmt.node.pos(), s.then.list)
                if s.else != nil {
                    inner_block(inner, s.else.pos(), [s.else])
                }
            }
            &ForStmt as s => {
                let inner = Targets { breaks: s, continues: s, case_index: -1 }
                inner_block(inner, s.body.stmt.node.pos(), s.body.list)
            }
            &SwitchStmt as s => {
                let mutable inner = Targets { breaks: s, continues: ctxt.continues, case_index: -1 }
                for (i, cc) in s.body {
                    inner.case_index = i
                    inner_block(inner, cc.node.pos(), cc.body)
                }
            }
            &SelectStmt as s => {
                let inner = Targets { breaks: s, continues: ctxt.continues, case_index: -1 }
                for cc in s.body {
                    inner_block(inner, cc.node.pos(), cc.body)
                }
            }
        }
    }
    return fwd_gotos
}

function trim_trailing_empty_stmts(list: [Stmt]) -> [Stmt] {
    {
        let mutable i = list.length()
        while i > 0 {
            {
                let (_, ok) = try_as<&EmptyStmt>(list[i - 1])
                if not ok {
                    return list[..<i]
                }
            }
            i -= 1
        }
    }
    return nil
}
