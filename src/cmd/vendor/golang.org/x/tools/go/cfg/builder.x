// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/cfg/builder.go
module cfg

import fmt
import go.ast
import go.token

struct Builder {
    blocks: [&Block],
    may_return: (&ast::CallExpr) -> boolean,
    current: &Block,
    lblocks: {string: &Lblock},
    targets: &Targets,
}

function (mutable b: &Builder).stmt(mutable s: ast::Stmt) {
    let mutable label: &Lblock = nil
    label 'start:
    {
        let s = s
        when s is {
            &ast::BadStmt | &ast::SendStmt | &ast::IncDecStmt | &ast::GoStmt | &ast::EmptyStmt | &ast::AssignStmt as s => {
                b.add(s)
            }
            &ast::DeferStmt as s => {
                b.add(s)
                b.current.returns = true
            }
            &ast::ExprStmt as s => {
                b.add(s)
                {
                    let (call, ok) = try_as<&ast::CallExpr>(s.x)
                    if ok and not b.may_return(call) {
                        b.current = b.new_block(KIND_UNREACHABLE, s)
                    }
                }
            }
            &ast::DeclStmt as s => {
                let d = assert_as<&ast::GenDecl>(s.decl)
                if d.tok == token::VAR {
                    for spec in d.specs {
                        {
                            let (spec, ok) = try_as<&ast::ValueSpec>(spec)
                            if ok {
                                b.add(spec)
                            }
                        }
                    }
                }
            }
            &ast::LabeledStmt as s => {
                label = b.labeled_block(s.label, s)
                b.jump(label.goto)
                b.current = label.goto
                s = s.stmt
                jump 'start
            }
            &ast::ReturnStmt as s => {
                b.current.returns = true
                b.add(s)
                b.current = b.new_block(KIND_UNREACHABLE, s)
            }
            &ast::BranchStmt as s => {
                b.branch_stmt(s)
            }
            &ast::BlockStmt as s => {
                b.stmt_list(s.list)
            }
            &ast::IfStmt as s => {
                if s.init != nil {
                    b.stmt(s.init)
                }
                let then = b.new_block(KIND_IF_THEN, s)
                let done = b.new_block(KIND_IF_DONE, s)
                let mutable else_branch = done
                if s.else != nil {
                    else_branch = b.new_block(KIND_IF_ELSE, s)
                }
                b.add(s.cond)
                b.ifelse(then, else_branch)
                b.current = then
                b.stmt(s.body)
                b.jump(done)
                if s.else != nil {
                    b.current = else_branch
                    b.stmt(s.else)
                    b.jump(done)
                }
                b.current = done
            }
            &ast::SwitchStmt as s => {
                b.switch_stmt(s, label)
            }
            &ast::TypeSwitchStmt as s => {
                b.type_switch_stmt(s, label)
            }
            &ast::SelectStmt as s => {
                b.select_stmt(s, label)
            }
            &ast::ForStmt as s => {
                b.for_stmt(s, label)
            }
            &ast::RangeStmt as s => {
                b.range_stmt(s, label)
            }
            _ => {
                panic(fmt::sprintf("unexpected statement kind: %T", s))
            }
        }
    }
}

function (mutable b: &Builder).stmt_list(list: [ast::Stmt]) {
    for s in list {
        b.stmt(s)
    }
}

function (mutable b: &Builder).branch_stmt(s: &ast::BranchStmt) {
    let mutable block: &Block = nil
    when s.tok is {
        token::BREAK => {
            if s.label != nil {
                {
                    let lb = b.labeled_block(s.label, nil)
                    if lb != nil {
                        block = lb.break
                    }
                }
            } else {
                {
                    let mutable t = b.targets
                    while t != nil and block == nil {
                        block = t.break
                        t = t.tail
                    }
                }
            }
        }
        token::CONTINUE => {
            if s.label != nil {
                {
                    let lb = b.labeled_block(s.label, nil)
                    if lb != nil {
                        block = lb.continue
                    }
                }
            } else {
                {
                    let mutable t = b.targets
                    while t != nil and block == nil {
                        block = t.continue
                        t = t.tail
                    }
                }
            }
        }
        token::FALLTHROUGH => {
            {
                let mutable t = b.targets
                while t != nil and block == nil {
                    block = t.fallthrough
                    t = t.tail
                }
            }
        }
        token::GOTO => {
            if s.label != nil {
                block = b.labeled_block(s.label, nil).goto
            }
        }
    }
    if block == nil {
        block = b.new_block(KIND_UNREACHABLE, s)
    }
    b.jump(block)
    b.current = b.new_block(KIND_UNREACHABLE, s)
}

function (mutable b: &Builder).switch_stmt(s: &ast::SwitchStmt, mutable label: &Lblock) {
    if s.init != nil {
        b.stmt(s.init)
    }
    if s.tag != nil {
        b.add(s.tag)
    }
    let done = b.new_block(KIND_SWITCH_DONE, s)
    if label != nil {
        label.break = done
    }
    let mutable default_body: &[ast::Stmt] = nil
    let mutable default_fallthrough: &Block = nil
    let mutable fallthru: &Block = nil
    let mutable default_block: &Block = nil
    let ncases = s.body.list.length()
    for (i, clause) in s.body.list {
        let mutable body = fallthru
        if body == nil {
            body = b.new_block(KIND_SWITCH_CASE_BODY, clause)
        }
        fallthru = done
        if i + 1 < ncases {
            fallthru = b.new_block(KIND_SWITCH_CASE_BODY, s.body.list[i + 1])
        }
        let mutable cc = assert_as<&ast::CaseClause>(clause)
        if cc.list == nil {
            default_body = &cc.body
            default_fallthrough = fallthru
            default_block = body
            continue
        }
        let mutable next_cond: &Block = nil
        for cond in cc.list {
            next_cond = b.new_block(KIND_SWITCH_NEXT_CASE, cc)
            b.add(cond)
            b.ifelse(body, next_cond)
            b.current = next_cond
        }
        b.current = body
        b.targets = &Targets { tail: b.targets, break: done, fallthrough: fallthru }
        b.stmt_list(cc.body)
        b.targets = b.targets.tail
        b.jump(done)
        b.current = next_cond
    }
    if default_block != nil {
        b.jump(default_block)
        b.current = default_block
        b.targets = &Targets { tail: b.targets, break: done, fallthrough: default_fallthrough }
        b.stmt_list(*default_body)
        b.targets = b.targets.tail
    }
    b.jump(done)
    b.current = done
}

function (mutable b: &Builder).type_switch_stmt(s: &ast::TypeSwitchStmt, mutable label: &Lblock) {
    if s.init != nil {
        b.stmt(s.init)
    }
    if s.assign != nil {
        b.add(s.assign)
    }
    let done = b.new_block(KIND_SWITCH_DONE, s)
    if label != nil {
        label.break = done
    }
    let mutable default_: &ast::CaseClause = nil
    for clause in s.body.list {
        let cc = assert_as<&ast::CaseClause>(clause)
        if cc.list == nil {
            default_ = cc
            continue
        }
        let body = b.new_block(KIND_SWITCH_CASE_BODY, cc)
        let mutable next: &Block = nil
        for casetype in cc.list {
            next = b.new_block(KIND_SWITCH_NEXT_CASE, cc)
            _ = casetype
            b.ifelse(body, next)
            b.current = next
        }
        b.current = body
        b.type_case_body(cc, done)
        b.current = next
    }
    if default_ != nil {
        b.type_case_body(default_, done)
    } else {
        b.jump(done)
    }
    b.current = done
}

function (mutable b: &Builder).type_case_body(cc: &ast::CaseClause, done: &Block) {
    b.targets = &Targets { tail: b.targets, break: done }
    b.stmt_list(cc.body)
    b.targets = b.targets.tail
    b.jump(done)
}

function (mutable b: &Builder).select_stmt(s: &ast::SelectStmt, mutable label: &Lblock) {
    for clause in s.body.list {
        {
            let comm = (assert_as<&ast::CommClause>(clause)).comm
            if comm != nil {
                b.stmt(comm)
            }
        }
    }
    let done = b.new_block(KIND_SELECT_DONE, s)
    if label != nil {
        label.break = done
    }
    let mutable default_body: &[ast::Stmt] = nil
    for cc in s.body.list {
        let mutable clause = assert_as<&ast::CommClause>(cc)
        if clause.comm == nil {
            default_body = &clause.body
            continue
        }
        let body = b.new_block(KIND_SELECT_CASE_BODY, clause)
        let next = b.new_block(KIND_SELECT_AFTER_CASE, clause)
        b.ifelse(body, next)
        b.current = body
        b.targets = &Targets { tail: b.targets, break: done }
        when clause.comm is {
            &ast::ExprStmt => {
            }
            &ast::AssignStmt as comm => {
                b.add(comm.lhs[0])
            }
        }
        b.stmt_list(clause.body)
        b.targets = b.targets.tail
        b.jump(done)
        b.current = next
    }
    if default_body != nil {
        b.targets = &Targets { tail: b.targets, break: done }
        b.stmt_list(*default_body)
        b.targets = b.targets.tail
        b.jump(done)
    }
    b.current = done
}

function (mutable b: &Builder).for_stmt(s: &ast::ForStmt, mutable label: &Lblock) {
    if s.init != nil {
        b.stmt(s.init)
    }
    let body = b.new_block(KIND_FOR_BODY, s)
    let done = b.new_block(KIND_FOR_DONE, s)
    let mutable loop_count = body
    if s.cond != nil {
        loop_count = b.new_block(KIND_FOR_LOOP, s)
    }
    let mutable cont = loop_count
    if s.post != nil {
        cont = b.new_block(KIND_FOR_POST, s)
    }
    if label != nil {
        label.break = done
        label.continue = cont
    }
    b.jump(loop_count)
    b.current = loop_count
    if loop_count != body {
        b.add(s.cond)
        b.ifelse(body, done)
        b.current = body
    }
    b.targets = &Targets { tail: b.targets, break: done, continue: cont }
    b.stmt(s.body)
    b.targets = b.targets.tail
    b.jump(cont)
    if s.post != nil {
        b.current = cont
        b.stmt(s.post)
        b.jump(loop_count)
    }
    b.current = done
}

function (mutable b: &Builder).range_stmt(s: &ast::RangeStmt, mutable label: &Lblock) {
    b.add(s.x)
    if s.key != nil {
        b.add(s.key)
    }
    if s.value != nil {
        b.add(s.value)
    }
    let loop_count = b.new_block(KIND_RANGE_LOOP, s)
    b.jump(loop_count)
    b.current = loop_count
    let body = b.new_block(KIND_RANGE_BODY, s)
    let done = b.new_block(KIND_RANGE_DONE, s)
    b.ifelse(body, done)
    b.current = body
    if label != nil {
        label.break = done
        label.continue = loop_count
    }
    b.targets = &Targets { tail: b.targets, break: done, continue: loop_count }
    b.stmt(s.body)
    b.targets = b.targets.tail
    b.jump(loop_count)
    b.current = done
}

// Destinations associated with unlabeled for/switch/select stmts.
// We push/pop one of these as we enter/leave each construct and for
// each BranchStmt we scan for the innermost target of the right type.
struct Targets {
    tail: &Targets,
    break: &Block,
    continue: &Block,
    fallthrough: &Block,
}

// Destinations associated with a labeled block.
// We populate these as labels are encountered in forward gotos or
// labeled statements.
struct Lblock {
    goto: &Block,
    break: &Block,
    continue: &Block,
}

// Builder.labeled_block returns the branch target associated with the
// specified label, creating it if needed.
function (mutable b: &Builder).labeled_block(label: &ast::Ident, stmt: &ast::LabeledStmt) -> &Lblock {
    let mutable lb = b.lblocks[label.name]
    if lb == nil {
        lb = &Lblock { goto: b.new_block(KIND_LABEL, nil) }
        if b.lblocks == nil {
            b.lblocks = ({string: &Lblock})::new()
        }
        b.lblocks[label.name] = lb
    }
    if stmt != nil and lb.goto.stmt == nil {
        lb.goto.stmt = stmt
    }
    return lb
}

// Builder.new_block appends a new unconnected basic block to b.cfg's block
// slice and returns it.
// It does not automatically become the current block.
// comment is an optional string for more readable debugging output.
function (mutable b: &Builder).new_block(kind: BlockKind, stmt: ast::Stmt) -> &Block {
    let mutable block = &Block { index: b.blocks.length() as int32, kind: kind, stmt: stmt }
    block.succs = block.succs2[..<0]
    b.blocks = b.blocks.appending(block)
    return block
}

function (mutable b: &Builder).add(n: ast::Node) {
    b.current.nodes = b.current.nodes.appending(n)
}

// Builder.jump adds an edge from the current block to the target block,
// and sets b.current to nil.
function (mutable b: &Builder).jump(target: &Block) {
    b.current.succs = b.current.succs.appending(target)
    b.current = nil
}

// Builder.ifelse emits edges from the current block to the t and f blocks,
// and sets b.current to nil.
function (mutable b: &Builder).ifelse(t: &Block, f: &Block) {
    b.current.succs = b.current.succs.appending_all([t, f])
    b.current = nil
}
