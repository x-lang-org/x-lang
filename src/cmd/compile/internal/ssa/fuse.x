// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/fuse.go
module ssa

import cmd.internal.src
import fmt
import unsafe as _

//go:linkname fuse_early cmd/compile/internal/ssa.fuseEarly
// fuse_early runs fuse(f, fuseTypePlain|fuseTypeIntInRange|fuseTypeNanCheck).
function fuse_early(f: &Func) {
    fuse(f, FUSE_TYPE_PLAIN | FUSE_TYPE_INT_IN_RANGE | FUSE_TYPE_SINGLE_BIT_DIFFERENCE | FUSE_TYPE_NAN_CHECK)
}

//go:linkname fuse_late cmd/compile/internal/ssa.fuseLate
// fuse_late runs fuse(f, fuseTypePlain|fuseTypeIf|fuseTypeBranchRedirect).
function fuse_late(f: &Func) {
    fuse(f, FUSE_TYPE_PLAIN | FUSE_TYPE_IF | FUSE_TYPE_BRANCH_REDIRECT)
}

type FuseType = uint8

const FUSE_TYPE_PLAIN: FuseType = 1

const FUSE_TYPE_IF: FuseType = 2

const FUSE_TYPE_INT_IN_RANGE: FuseType = 4

const FUSE_TYPE_SINGLE_BIT_DIFFERENCE: FuseType = 8

const FUSE_TYPE_NAN_CHECK: FuseType = 16

const FUSE_TYPE_BRANCH_REDIRECT: FuseType = 32

const FUSE_TYPE_SHORT_CIRCUIT: FuseType = 64

// fuse simplifies control flow by joining basic blocks.
function fuse(mutable f: &Func, typ: FuseType) {
    {
        let mutable changed = true
        while changed {
            changed = false
            {
                let mutable i = f.blocks.length() - 1
                while i >= 0 {
                    let b = f.blocks[i]
                    if typ & FUSE_TYPE_IF != 0 {
                        changed = fuse_block_if(b) or changed
                    }
                    if typ & FUSE_TYPE_INT_IN_RANGE != 0 {
                        changed = fuse_int_in_range(b) or changed
                    }
                    if typ & FUSE_TYPE_SINGLE_BIT_DIFFERENCE != 0 {
                        changed = fuse_single_bit_difference(b) or changed
                    }
                    if typ & FUSE_TYPE_NAN_CHECK != 0 {
                        changed = fuse_nan_check(b) or changed
                    }
                    if typ & FUSE_TYPE_PLAIN != 0 {
                        changed = fuse_block_plain(b) or changed
                    }
                    if typ & FUSE_TYPE_SHORT_CIRCUIT != 0 {
                        changed = shortcircuit_block(b) or changed
                    }
                    i -= 1
                }
            }
            if typ & FUSE_TYPE_BRANCH_REDIRECT != 0 {
                changed = fuse_branch_redirect(f) or changed
            }
            if changed {
                f.invalidate_cfg()
            }
        }
    }
}

//go:linkname fuse_block_if cmd/compile/internal/ssa.fuseBlockIf
// fuse_block_if handles the following cases where s0 and s1 are empty blocks.
// b        b           b       b
// \ / \ /    | \  /    \ / |     | |
// s0  s1    |  s1      s0 |     | |
// \ /      | /         \ |     | |
// ss      ss           ss      ss
// If all Phi ops in ss have identical variables for slots corresponding to
// s0, s1 and b then the branch can be dropped.
// This optimization often comes up in switch statements with multiple
// expressions in a case clause:
// switch n {
// case 1,2,3: return 4
// }
// TODO: If ss doesn't contain any OpPhis, are s0 and s1 dead code anyway.
function fuse_block_if(mutable b: &Block) -> boolean {
    if b.kind != BLOCK_IF {
        return false
    }
    let mutable ss0: &Block = nil
    let mutable ss1: &Block = nil
    let mutable s0 = b.succs[0].b
    let mutable i0 = b.succs[0].i
    if s0.kind != BLOCK_PLAIN or not is_empty(s0) {
        (s0, ss0) = (b, s0)
    } else {
        ss0 = s0.succs[0].b
        i0 = s0.succs[0].i
    }
    let mutable s1 = b.succs[1].b
    let mutable i1 = b.succs[1].i
    if s1.kind != BLOCK_PLAIN or not is_empty(s1) {
        (s1, ss1) = (b, s1)
    } else {
        ss1 = s1.succs[0].b
        i1 = s1.succs[0].i
    }
    if ss0 != ss1 {
        if s0.kind == BLOCK_PLAIN and is_empty(s0) and s1.kind == BLOCK_PLAIN and is_empty(s1) {
            if s0 == ss1 {
                (s0, ss0) = (b, ss1)
            } else if ss0 == s1 {
                (s1, ss1) = (b, ss0)
            } else {
                return false
            }
        } else {
            return false
        }
    }
    let ss = ss0
    for v in ss.values {
        if v.op == OP_PHI and v.uses > 0 and v.args[i0] != v.args[i1] {
            return false
        }
    }
    b.remove_edge(0)
    if s0 != b and s0.preds.length() == 0 {
        s0.remove_edge(0)
        for v in s0.values {
            v.block = b
        }
        b.values = b.values.extend(s0.values)
        s0.kind = BLOCK_INVALID
        s0.values = nil
        s0.succs = nil
        s0.preds = nil
    }
    b.kind = BLOCK_PLAIN
    b.likely = BRANCH_UNKNOWN
    b.reset_controls()
    let mutable walk_values: [&Value] = []
    for v in b.values {
        if v.uses == 0 and v.removeable() {
            walk_values = walk_values.appending(v)
        }
    }
    while walk_values.length() != 0 {
        let mutable v = walk_values[walk_values.length() - 1]
        walk_values = walk_values[..<walk_values.length() - 1]
        if v.uses == 0 and v.removeable() {
            walk_values = walk_values.extend(v.args)
            v.reset(OP_INVALID)
        }
    }
    return true
}

//go:linkname is_empty cmd/compile/internal/ssa.isEmpty
// is_empty reports whether b contains any live values.
// There may be false positives.
function is_empty(b: &Block) -> boolean {
    for v in b.values {
        if v.uses > 0 or v.op.is_call() or v.op.has_side_effects() or v.type.is_void() or opcode_table[v.op].nil_check {
            return false
        }
    }
    return true
}

//go:linkname fuse_block_plain cmd/compile/internal/ssa.fuseBlockPlain
// fuse_block_plain handles a run of blocks with length >= 2,
// whose interior has single predecessors and successors,
// b must be BlockPlain, allowing it to be any node except the
// last (multiple successors means not BlockPlain).
// Cycles are handled and merged into b's successor.
function fuse_block_plain(mutable b: &Block) -> boolean {
    if b.kind != BLOCK_PLAIN {
        return false
    }
    let mutable c = b.succs[0].b
    if c.preds.length() != 1 or c == b {
        return false
    }
    while b.preds.length() == 1 and b.preds[0].b != c and b.preds[0].b.kind == BLOCK_PLAIN {
        b = b.preds[0].b
    }
    loop {
        if c.kind != BLOCK_PLAIN {
            break
        }
        let c_next = c.succs[0].b
        if c_next == b {
            break
        }
        if c_next.preds.length() != 1 {
            break
        }
        c = c_next
    }
    let mutable b_next: &Block = nil
    {
        let mutable bx = b
        while bx != c {
            b_next = bx.succs[0].b
            if bx.pos.is_stmt() == src::POS_IS_STMT {
                let mutable l = bx.pos.line()
                let mutable out_of_order = false
                for v in b_next.values {
                    if v.pos.is_stmt() == src::POS_NOT_STMT {
                        continue
                    }
                    if l == v.pos.line() {
                        v.pos = v.pos.with_is_stmt()
                        l = 0
                        break
                    }
                    if l < v.pos.line() {
                        out_of_order = true
                    }
                }
                if l != 0 and not out_of_order and (b_next.pos.line() == l or b_next.pos.is_stmt() != src::POS_IS_STMT) {
                    b_next.pos = bx.pos.with_is_stmt()
                }
            }
            for v in bx.values {
                v.block = c
            }
            bx = b_next
        }
    }
    let mutable total = 0
    let mutable total_before_max = 0
    let mutable max_b = b
    {
        let mutable bx = b
        loop {
            if bx.values.capacity() > max_b.values.capacity() {
                total_before_max = total
                max_b = bx
            }
            total += bx.values.length()
            if bx == c {
                break
            }
            bx = bx.succs[0].b
        }
    }
    let mutable t: [&Value] = nil
    if total <= c.valstorage.length() {
        t = c.valstorage[..<total]
        max_b = c
        total_before_max = total - c.values.length()
        t[total_before_max..].copy_from(c.values)
    } else if total <= max_b.values.capacity() {
        t = max_b.values[0..<total]
        t[total_before_max..].copy_from(max_b.values)
    } else {
        t = ([&Value])::with_length(total)
        max_b = nil
    }
    let mutable copy_to = 0
    {
        let mutable bx = b
        loop {
            if bx != max_b {
                t[copy_to..].copy_from(bx.values)
            } else if copy_to != total_before_max {
                panic(fmt::errorf("totalBeforeMax (%d) != copyTo (%d), max_b=%v, b=%v, c=%v", total_before_max, copy_to, max_b, b, c))
            }
            if bx == c {
                break
            }
            copy_to += bx.values.length()
            bx = bx.succs[0].b
        }
    }
    c.values = t
    c.predstorage[0] = Edge {}
    if b.preds.length() > b.predstorage.length() {
        c.preds = b.preds
    } else {
        c.preds = c.predstorage[..<0].extend(b.preds)
    }
    for (i, e) in c.preds {
        let mutable p = e.b
        p.succs[e.i] = Edge { b: c, i: i }
    }
    let mutable f = b.func
    if f.entry == b {
        f.entry = c
    }
    {
        let mutable bx = b
        while bx != c {
            b_next = bx.succs[0].b
            bx.kind = BLOCK_INVALID
            bx.values = nil
            bx.preds = nil
            bx.succs = nil
            bx = b_next
        }
    }
    return true
}
