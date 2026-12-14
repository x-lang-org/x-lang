// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/labels.go
module types2

import cmd.compile.internal.syntax
import internal.types.errors as .
import slices

// Checker.labels checks correct label use in body.
function (mutable check: &Checker).labels(mutable body: &syntax::BlockStmt) {
    let mutable all = new_scope(nil, body.stmt.node.pos(), syntax::end_pos(body), "label")
    let fwd_jumps = check.block_branches(all, nil, nil, body.list)
    for jmp in fwd_jumps {
        let mutable msg: string = ""
        let mutable code: Code = 0
        let name = jmp.label.value
        {
            let alt = all.lookup(name)
            if alt != nil {
                msg = "goto %s jumps into block"
                code = JUMP_INTO_BLOCK
                (assert_as<&Label>(alt)).used = true
            } else {
                msg = "label %s not declared"
                code = UNDECLARED_LABEL
            }
        }
        check.errorf(jmp.label, code, msg, name)
    }
    for (name, obj) in all.elems {
        obj = resolve(name, obj)
        {
            let lbl = assert_as<&Label>(obj)
            if not lbl.used {
                check.soft_errorf(lbl.object.pos_field, UNUSED_LABEL, "label %s declared and not used", lbl.object.name_field)
            }
        }
    }
}

// A block tracks label declarations in a block and its enclosing blocks.
struct Block {
    parent: &Block,
    lstmt: &syntax::LabeledStmt,
    labels: {string: &syntax::LabeledStmt},
}

// Block.insert records a new label declaration for the current block.
// The label must not have been declared before in any block.
function (mutable b: &Block).insert(s: &syntax::LabeledStmt) {
    let name = s.label.value
    if DEBUG {
        assert(b.goto_target(name) == nil)
    }
    let mutable labels = b.labels
    if labels == nil {
        labels = ({string: &syntax::LabeledStmt})::new()
        b.labels = labels
    }
    labels[name] = s
}

// Block.goto_target returns the labeled statement in the current
// or an enclosing block with the given label name, or nil.
function (b: &Block).goto_target(name: string) -> &syntax::LabeledStmt {
    {
        let mutable s = b
        while s != nil {
            {
                let t = s.labels[name]
                if t != nil {
                    return t
                }
            }
            s = s.parent
        }
    }
    return nil
}

// Block.enclosing_target returns the innermost enclosing labeled
// statement with the given label name, or nil.
function (b: &Block).enclosing_target(name: string) -> &syntax::LabeledStmt {
    {
        let mutable s = b
        while s != nil {
            {
                let t = s.lstmt
                if t != nil and t.label.value == name {
                    return t
                }
            }
            s = s.parent
        }
    }
    return nil
}

// Checker.block_branches processes a block's statement list and returns the set of outgoing forward jumps.
// all is the scope of all declared labels, parent the set of labels declared in the immediately
// enclosing block, and lstmt is the labeled statement this block is associated with (or nil).
function (mutable check: &Checker).block_branches(mutable all: &Scope, parent: &Block, lstmt: &syntax::LabeledStmt, list: [syntax::Stmt]) -> [&syntax::BranchStmt] {
    let mutable b = &Block { parent: parent, lstmt: lstmt, labels: nil }
    let mutable var_decl_pos = syntax::Pos {}
    let mutable fwd_jumps: [&syntax::BranchStmt] = nil
    let mutable bad_jumps: [&syntax::BranchStmt] = nil
    let record_var_decl = function(pos: syntax::Pos) {
        var_decl_pos = pos
        bad_jumps = bad_jumps[..<0].extend(fwd_jumps)
    }
    let jumps_over_var_decl = function(jmp: &syntax::BranchStmt) -> boolean {
        return var_decl_pos.is_known() and slices::contains(bad_jumps, jmp)
    }
    let mutable stmt_branches: (&syntax::LabeledStmt, syntax::Stmt) -> unit = nil
    stmt_branches = function(mutable lstmt: &syntax::LabeledStmt, s: syntax::Stmt) {
        when s is {
            &syntax::DeclStmt as s => {
                for d in s.decl_list {
                    {
                        let (mutable d, _) = try_as<&syntax::VarDecl>(d)
                        if d != nil {
                            record_var_decl(d.decl.node.pos())
                        }
                    }
                }
            }
            &syntax::LabeledStmt as s => {
                {
                    let name = s.label.value
                    if name != "_" {
                        let mutable lbl = new_label(s.label.expr.node.pos(), check.pkg, name)
                        {
                            let alt = all.insert(lbl)
                            if alt != nil {
                                let mutable err = check.new_error(DUPLICATE_LABEL)
                                err.soft = true
                                err.addf(lbl.object.pos_field, "label %s already declared", name)
                                err.add_alt_decl(alt)
                                err.report()
                            } else {
                                b.insert(s)
                                check.record_def(s.label, lbl)
                            }
                        }
                        let mutable i = 0
                        for jmp in fwd_jumps {
                            if jmp.label.value == name {
                                lbl.used = true
                                check.record_use(jmp.label, lbl)
                                if jumps_over_var_decl(jmp) {
                                    check.soft_errorf(jmp.label, JUMP_OVER_DECL, "goto %s jumps over variable declaration at line %d", name, var_decl_pos.line())
                                }
                            } else {
                                fwd_jumps[i] = jmp
                                i += 1
                            }
                        }
                        fwd_jumps = fwd_jumps[..<i]
                        lstmt = s
                    }
                }
                stmt_branches(lstmt, s.stmt)
            }
            &syntax::BranchStmt as s => {
                if s.label == nil {
                    return
                }
                let name = s.label.value
                when s.tok is {
                    syntax::BREAK => {
                        let mutable valid = false
                        {
                            let t = b.enclosing_target(name)
                            if t != nil {
                                when t.stmt is {
                                    &syntax::SwitchStmt | &syntax::SelectStmt | &syntax::ForStmt => {
                                        valid = true
                                    }
                                }
                            }
                        }
                        if not valid {
                            check.errorf(s.label, MISPLACED_LABEL, "invalid break label %s", name)
                            return
                        }
                    }
                    syntax::CONTINUE => {
                        let mutable valid = false
                        {
                            let t = b.enclosing_target(name)
                            if t != nil {
                                when t.stmt is {
                                    &syntax::ForStmt => {
                                        valid = true
                                    }
                                }
                            }
                        }
                        if not valid {
                            check.errorf(s.label, MISPLACED_LABEL, "invalid continue label %s", name)
                            return
                        }
                    }
                    syntax::GOTO => {
                        if b.goto_target(name) == nil {
                            fwd_jumps = fwd_jumps.appending(s)
                            return
                        }
                    }
                    _ => {
                        check.errorf(s, INVALID_SYNTAX_TREE, "branch statement: %s %s", s.tok, name)
                        return
                    }
                }
                let obj = all.lookup(name)
                (assert_as<&Label>(obj)).used = true
                check.record_use(s.label, obj)
            }
            &syntax::AssignStmt as s => {
                if s.op == syntax::DEF {
                    record_var_decl(s.simple_stmt.stmt.node.pos())
                }
            }
            &syntax::BlockStmt as s => {
                fwd_jumps = fwd_jumps.extend(check.block_branches(all, b, lstmt, s.list))
            }
            &syntax::IfStmt as s => {
                stmt_branches(lstmt, s.then)
                if s.else != nil {
                    stmt_branches(lstmt, s.else)
                }
            }
            &syntax::SwitchStmt as s => {
                let b = &Block { parent: b, lstmt: lstmt, labels: nil }
                for s in s.body {
                    fwd_jumps = fwd_jumps.extend(check.block_branches(all, b, nil, s.body))
                }
            }
            &syntax::SelectStmt as s => {
                let b = &Block { parent: b, lstmt: lstmt, labels: nil }
                for s in s.body {
                    fwd_jumps = fwd_jumps.extend(check.block_branches(all, b, nil, s.body))
                }
            }
            &syntax::ForStmt as s => {
                stmt_branches(lstmt, s.body)
            }
        }
    }
    for s in list {
        stmt_branches(nil, s)
    }
    return fwd_jumps
}
