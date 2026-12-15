// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/types/labels.x
module types

import go.ast
import go.token
import internal.types.errors as .
import slices

// Checker.labels checks correct label use in body.
function (mutable check: &Checker).labels(mutable body: &ast::BlockStmt) {
    let mutable all = new_scope(nil, body.pos(), body.end(), "label")
    let fwd_jumps = check.block_branches(all, nil, nil, body.list)
    for jmp in fwd_jumps {
        let mutable msg: string = ""
        let mutable code: Code = 0
        let name = jmp.label.name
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
                check.soft_errorf(lbl, UNUSED_LABEL, "label %s declared and not used", lbl.object.name_field)
            }
        }
    }
}

// A block tracks label declarations in a block and its enclosing blocks.
struct Block {
    parent: &Block,
    lstmt: &ast::LabeledStmt,
    labels: {string: &ast::LabeledStmt},
}

// Block.insert_inner records a new label declaration for the current block.
// The label must not have been declared before in any block.
function (mutable b: &Block).insert_inner(s: &ast::LabeledStmt) {
    let name = s.label.name
    if DEBUG {
        assert(b.goto_target(name) == nil)
    }
    let mutable labels = b.labels
    if labels == nil {
        labels = ({string: &ast::LabeledStmt})::new()
        b.labels = labels
    }
    labels[name] = s
}

// Block.goto_target returns the labeled statement in the current
// or an enclosing block with the given label name, or nil.
function (b: &Block).goto_target(name: string) -> &ast::LabeledStmt {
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
function (b: &Block).enclosing_target(name: string) -> &ast::LabeledStmt {
    {
        let mutable s = b
        while s != nil {
            {
                let t = s.lstmt
                if t != nil and t.label.name == name {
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
function (mutable check: &Checker).block_branches(mutable all: &Scope, parent: &Block, lstmt: &ast::LabeledStmt, list: [ast::Stmt]) -> [&ast::BranchStmt] {
    let mutable b = &Block { parent: parent, lstmt: lstmt }
    let mutable var_decl_pos: token::Pos = 0
    let mutable fwd_jumps: [&ast::BranchStmt] = nil
    let mutable bad_jumps: [&ast::BranchStmt] = nil
    let record_var_decl = function(pos: token::Pos) {
        var_decl_pos = pos
        bad_jumps = bad_jumps[..<0].extend(fwd_jumps)
    }
    let jumps_over_var_decl = function(jmp: &ast::BranchStmt) -> boolean {
        return var_decl_pos.is_valid() and slices::contains(bad_jumps, jmp)
    }
    let block_branches = function(lstmt: &ast::LabeledStmt, list: [ast::Stmt]) {
        fwd_jumps = fwd_jumps.extend(check.block_branches(all, b, lstmt, list))
    }
    let mutable stmt_branches: (&ast::LabeledStmt, ast::Stmt) -> unit = nil
    stmt_branches = function(mutable lstmt: &ast::LabeledStmt, s: ast::Stmt) {
        when s is {
            &ast::DeclStmt as s => {
                {
                    let (mutable d, _) = try_as<&ast::GenDecl>(s.decl)
                    if d != nil and d.tok == token::VAR {
                        record_var_decl(d.pos())
                    }
                }
            }
            &ast::LabeledStmt as s => {
                {
                    let name = s.label.name
                    if name != "_" {
                        let mutable lbl = new_label(s.label.pos(), check.pkg, name)
                        {
                            let alt = all.insert(lbl)
                            if alt != nil {
                                let mutable err = check.new_error(DUPLICATE_LABEL)
                                err.soft = true
                                err.addf(lbl, "label %s already declared", name)
                                err.add_alt_decl(alt)
                                err.report()
                            } else {
                                b.insert_inner(s)
                                check.record_def(s.label, lbl)
                            }
                        }
                        let mutable i = 0
                        for jmp in fwd_jumps {
                            if jmp.label.name == name {
                                lbl.used = true
                                check.record_use(jmp.label, lbl)
                                if jumps_over_var_decl(jmp) {
                                    check.soft_errorf(jmp.label, JUMP_OVER_DECL, "goto %s jumps over variable declaration at line %d", name, check.fset.position(var_decl_pos).line)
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
            &ast::BranchStmt as s => {
                if s.label == nil {
                    return
                }
                let name = s.label.name
                when s.tok is {
                    token::BREAK => {
                        let mutable valid = false
                        {
                            let t = b.enclosing_target(name)
                            if t != nil {
                                when t.stmt is {
                                    &ast::SwitchStmt | &ast::TypeSwitchStmt | &ast::SelectStmt | &ast::ForStmt | &ast::RangeStmt => {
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
                    token::CONTINUE => {
                        let mutable valid = false
                        {
                            let t = b.enclosing_target(name)
                            if t != nil {
                                when t.stmt is {
                                    &ast::ForStmt | &ast::RangeStmt => {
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
                    token::GOTO => {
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
            &ast::AssignStmt as s => {
                if s.tok == token::DEFINE {
                    record_var_decl(s.pos())
                }
            }
            &ast::BlockStmt as s => {
                block_branches(lstmt, s.list)
            }
            &ast::IfStmt as s => {
                stmt_branches(lstmt, s.body)
                if s.else != nil {
                    stmt_branches(lstmt, s.else)
                }
            }
            &ast::CaseClause as s => {
                block_branches(nil, s.body)
            }
            &ast::SwitchStmt as s => {
                stmt_branches(lstmt, s.body)
            }
            &ast::TypeSwitchStmt as s => {
                stmt_branches(lstmt, s.body)
            }
            &ast::CommClause as s => {
                block_branches(nil, s.body)
            }
            &ast::SelectStmt as s => {
                stmt_branches(lstmt, s.body)
            }
            &ast::ForStmt as s => {
                stmt_branches(lstmt, s.body)
            }
            &ast::RangeStmt as s => {
                stmt_branches(lstmt, s.body)
            }
        }
    }
    for s in list {
        stmt_branches(nil, s)
    }
    return fwd_jumps
}
