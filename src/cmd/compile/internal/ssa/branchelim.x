// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/branchelim.go
module ssa

import cmd.internal.src
import unsafe as _

// branchelim tries to eliminate branches by
// generating CondSelect instructions.
// Search for basic blocks that look like
// bb0            bb0
// | \          /   \
// | bb1  or  bb1   bb2    <- trivial if/else blocks
// | /          \   /
// bb2            bb3
// where the intermediate blocks are mostly empty (with no side-effects);
// rewrite Phis in the postdominator as CondSelects.
function branchelim(mutable f: &Func) {
    if not f.config.have_cond_select {
        return
    }
    let mutable load_addr = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(load_addr)
    for b in f.blocks {
        for v in b.values {
            when v.op is {
                OP_LOAD | OP_ATOMIC_LOAD8 | OP_ATOMIC_LOAD32 | OP_ATOMIC_LOAD64 | OP_ATOMIC_LOAD_PTR | OP_ATOMIC_LOAD_ACQ32 | OP_ATOMIC_LOAD_ACQ64 => {
                    load_addr.add(v.args[0].id)
                }
                OP_MOVE => {
                    load_addr.add(v.args[1].id)
                }
            }
        }
    }
    let po = f.postorder_inner()
    loop {
        let n = load_addr.size()
        for b in po {
            {
                let mutable i = b.values.length() - 1
                while i >= 0 {
                    let v = b.values[i]
                    if not load_addr.contains(v.id) {
                        i -= 1
                        continue
                    }
                    for a in v.args {
                        if a.type.is_integer() or a.type.is_ptr() or a.type.is_unsafe_ptr() {
                            load_addr.add(a.id)
                        }
                    }
                    i -= 1
                }
            }
        }
        if load_addr.size() == n {
            break
        }
    }
    let mutable change = true
    while change {
        change = false
        for b in f.blocks {
            change = elim_if(f, load_addr, b) or elim_if_else(f, load_addr, b) or change
        }
    }
}

//go:linkname can_cond_select cmd/compile/internal/ssa.canCondSelect
function can_cond_select(mutable v: &Value, arch: string, mutable load_addr: &SparseSet) -> boolean {
    if load_addr != nil and load_addr.contains(v.id) {
        return false
    }
    if arch == "loong64" {
        if not (v.args[0].is_generic_int_const() and v.args[0].aux_int == 0) and not (v.args[1].is_generic_int_const() and v.args[1].aux_int == 0) {
            return false
        }
    }
    when {
        v.type.size() > v.block.func.config.reg_size => {
            return false
        }
        v.type.is_ptr_shaped() => {
            return true
        }
        v.type.is_integer() => {
            if arch == "amd64" and v.type.size() < 2 {
                return false
            }
            return true
        }
        _ => {
            return false
        }
    }
}

//go:linkname elim_if cmd/compile/internal/ssa.elimIf
// elim_if converts the one-way branch starting at dom in f to a conditional move if possible.
// loadAddr is a set of values which are used to compute the address of a load.
// Those values are exempt from CMOV generation.
function elim_if(mutable f: &Func, load_addr: &SparseSet, mutable dom: &Block) -> boolean {
    if dom.kind != BLOCK_IF or dom.likely != BRANCH_UNKNOWN {
        return false
    }
    let mutable simple: &Block = nil
    let mutable post: &Block = nil
    for i in 0..<dom.succs.length() {
        let bb = dom.succs[i].block()
        let other = dom.succs[i ^ 1].block()
        if is_leaf_plain(bb) and bb.succs[0].block() == other {
            simple = bb
            post = other
            break
        }
    }
    if simple == nil or post.preds.length() != 2 or post == dom {
        return false
    }
    let mutable hasphis = false
    for v in post.values {
        if v.op == OP_PHI {
            hasphis = true
            if not can_cond_select(v, f.config.arch, load_addr) {
                return false
            }
        }
    }
    if not hasphis {
        return false
    }
    // Pick some upper bound for the number of instructions
    // we'd be willing to execute just to generate a dead
    // argument to CondSelect. In the worst case, this is
    // the number of useless instructions executed.
    const MAXFUSEINSTS = 2
    if simple.values.length() > MAXFUSEINSTS or not can_speculatively_execute(simple) {
        return false
    }
    let swap = (post.preds[0].block() == dom) != (dom.succs[0].block() == post)
    for v in post.values {
        if v.op != OP_PHI {
            continue
        }
        v.op = OP_COND_SELECT
        if swap {
            (v.args[0], v.args[1]) = (v.args[1], v.args[0])
        }
        v.add_arg(dom.controls[0])
    }
    dom.kind = post.kind
    dom.copy_controls(post)
    dom.aux = post.aux
    dom.succs = dom.succs[..<0].extend(post.succs)
    for i in 0..<dom.succs.length() {
        let mutable e = dom.succs[i]
        e.b.preds[e.i].b = dom
    }
    let simple_pos = simple.pos
    let post_pos = post.pos
    let mutable simple_stmt = simple_pos.is_stmt() == src::POS_IS_STMT
    let mutable post_stmt = post_pos.is_stmt() == src::POS_IS_STMT
    for v in simple.values {
        v.block = dom
    }
    for v in post.values {
        v.block = dom
    }
    let find_block_pos = function(b: &Block) -> boolean {
        let pos = b.pos
        for v in b.values {
            if pos.same_file_and_line(v.pos) and v.pos.is_stmt() == src::POS_IS_STMT {
                return true
            }
        }
        return false
    }
    if simple_stmt {
        simple_stmt = not find_block_pos(simple)
        if not simple_stmt and simple_pos.same_file_and_line(post_pos) {
            post_stmt = false
        }
    }
    if post_stmt {
        post_stmt = not find_block_pos(post)
    }
    let set_block_pos = function(b: &Block) -> boolean {
        let pos = b.pos
        for v in b.values {
            if pos.same_file_and_line(v.pos) and not is_poor_statement_op(v.op) {
                v.pos = v.pos.with_is_stmt()
                return true
            }
        }
        return false
    }
    if simple_stmt {
        if set_block_pos(simple) and simple_pos.same_file_and_line(post_pos) {
            post_stmt = false
        }
    }
    if post_stmt {
        post_stmt = not set_block_pos(post)
    }
    if post_stmt {
        if dom.pos.is_stmt() != src::POS_IS_STMT {
            dom.pos = post_pos
        } else {
            if dom.succs.length() == 1 and dom.succs[0].block().preds.length() == 1 {
                let mutable succ = dom.succs[0].block()
                for v in succ.values {
                    if is_poor_statement_op(v.op) {
                        continue
                    }
                    if post_pos.same_file_and_line(v.pos) {
                        v.pos = v.pos.with_is_stmt()
                    }
                    post_stmt = false
                    break
                }
                if post_stmt and succ.pos.is_stmt() != src::POS_IS_STMT {
                    succ.pos = post_pos
                }
            }
        }
    }
    dom.values = dom.values.extend(simple.values)
    dom.values = dom.values.extend(post.values)
    clobber_block(post)
    clobber_block(simple)
    f.invalidate_cfg()
    return true
}

//go:linkname is_leaf_plain cmd/compile/internal/ssa.isLeafPlain
// is this a BlockPlain with one predecessor?
function is_leaf_plain(b: &Block) -> boolean {
    return b.kind == BLOCK_PLAIN and b.preds.length() == 1
}

//go:linkname clobber_block cmd/compile/internal/ssa.clobberBlock
function clobber_block(mutable b: &Block) {
    b.values = nil
    b.preds = nil
    b.succs = nil
    b.aux = nil
    b.reset_controls()
    b.likely = BRANCH_UNKNOWN
    b.kind = BLOCK_INVALID
}

//go:linkname elim_if_else cmd/compile/internal/ssa.elimIfElse
// elim_if_else converts the two-way branch starting at dom in f to a conditional move if possible.
// loadAddr is a set of values which are used to compute the address of a load.
// Those values are exempt from CMOV generation.
function elim_if_else(mutable f: &Func, load_addr: &SparseSet, mutable b: &Block) -> boolean {
    if b.kind != BLOCK_IF or b.likely != BRANCH_UNKNOWN {
        return false
    }
    let mutable yes = b.succs[0].block()
    let mutable no = b.succs[1].block()
    if not is_leaf_plain(yes) or yes.values.length() > 1 or not can_speculatively_execute(yes) {
        return false
    }
    if not is_leaf_plain(no) or no.values.length() > 1 or not can_speculatively_execute(no) {
        return false
    }
    if b.succs[0].block().succs[0].block() != b.succs[1].block().succs[0].block() {
        return false
    }
    let mutable post = b.succs[0].block().succs[0].block()
    if post.preds.length() != 2 or post == b {
        return false
    }
    let mutable hasphis = false
    for v in post.values {
        if v.op == OP_PHI {
            hasphis = true
            if not can_cond_select(v, f.config.arch, load_addr) {
                return false
            }
        }
    }
    if not hasphis {
        return false
    }
    if not should_elim_if_else(no, yes, post, f.config.arch) {
        return false
    }
    let swap = post.preds[0].block() != b.succs[0].block()
    for v in post.values {
        if v.op != OP_PHI {
            continue
        }
        v.op = OP_COND_SELECT
        if swap {
            (v.args[0], v.args[1]) = (v.args[1], v.args[0])
        }
        v.add_arg(b.controls[0])
    }
    b.kind = post.kind
    b.copy_controls(post)
    b.aux = post.aux
    b.succs = b.succs[..<0].extend(post.succs)
    for i in 0..<b.succs.length() {
        let mutable e = b.succs[i]
        e.b.preds[e.i].b = b
    }
    for i in 0..<post.values.length() {
        post.values[i].block = b
    }
    for i in 0..<yes.values.length() {
        yes.values[i].block = b
    }
    for i in 0..<no.values.length() {
        no.values[i].block = b
    }
    b.values = b.values.extend(yes.values)
    b.values = b.values.extend(no.values)
    b.values = b.values.extend(post.values)
    clobber_block(yes)
    clobber_block(no)
    clobber_block(post)
    f.invalidate_cfg()
    return true
}

//go:linkname should_elim_if_else cmd/compile/internal/ssa.shouldElimIfElse
// should_elim_if_else reports whether estimated cost of eliminating branch
// is lower than threshold.
function should_elim_if_else(no: &Block, yes: &Block, post: &Block, arch: string) -> boolean {
    when arch is {
        "amd64" => {
            const MAXCOST = 2
            let mutable phi = 0
            let mutable other = 0
            for v in post.values {
                if v.op == OP_PHI {
                    phi += 1
                }
                for x in v.args {
                    if x.block == no or x.block == yes {
                        other += 1
                    }
                }
            }
            let mutable cost = phi * 1
            if phi > 1 {
                cost += other * 1
            }
            return cost < MAXCOST
        }
        _ => {
            return true
        }
    }
}

//go:linkname can_speculatively_execute cmd/compile/internal/ssa.canSpeculativelyExecute
// can_speculatively_execute reports whether every value in the block can
// be evaluated without causing any observable side effects (memory
// accesses, panics and so on) except for execution time changes. It
// also ensures that the block does not contain any phis which we can't
// speculatively execute.
// Warning: this function cannot currently detect values that represent
// instructions the execution of which need to be guarded with CPU
// hardware feature checks. See issue #34950.
function can_speculatively_execute(b: &Block) -> boolean {
    for v in b.values {
        if v.op == OP_PHI or is_div_mod(v.op) or is_ptr_arithmetic(v.op) or v.type.is_memory() or opcode_table[v.op].has_side_effects {
            return false
        }
        if v.op != OP_INL_MARK and v.memory_arg() != nil {
            return false
        }
    }
    return true
}

//go:linkname is_div_mod cmd/compile/internal/ssa.isDivMod
function is_div_mod(op: Op) -> boolean {
    when op is {
        OP_DIV8 | OP_DIV8U | OP_DIV16 | OP_DIV16U | OP_DIV32 | OP_DIV32U | OP_DIV64 | OP_DIV64U | OP_DIV128U | OP_DIV32_F | OP_DIV64_F | OP_MOD8 | OP_MOD8U | OP_MOD16 | OP_MOD16U | OP_MOD32 | OP_MOD32U | OP_MOD64 | OP_MOD64U => {
            return true
        }
        _ => {
            return false
        }
    }
}

//go:linkname is_ptr_arithmetic cmd/compile/internal/ssa.isPtrArithmetic
function is_ptr_arithmetic(op: Op) -> boolean {
    when op is {
        OP_OFF_PTR | OP_ADD_PTR | OP_SUB_PTR => {
            return true
        }
        _ => {
            return false
        }
    }
}
