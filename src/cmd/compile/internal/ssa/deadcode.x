// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/ssa/deadcode.x
module ssa

import cmd.internal.src
import unsafe as _

// findlive returns the reachable blocks and live values in f.
// The caller should call f.Cache.freeBoolSlice(live) when it is done with it.
function findlive(mutable f: &Func) -> ([boolean], [boolean]) {
    let mutable reachable: [boolean] = nil
    let mutable live: [boolean] = nil
    reachable = reachable_blocks(f)
    let mutable order: [&Value] = nil
    (live, order) = live_values(f, reachable)
    f.cache.free_value_slice(order)
    return (reachable, live)
}

//x:linkname reachable_blocks cmd/compile/internal/ssa.ReachableBlocks
// reachable_blocks returns the reachable blocks in f.
export function reachable_blocks(mutable f: &Func) -> [boolean] {
    let mutable reachable = ([boolean])::with_length(f.num_blocks())
    reachable[f.entry.id] = true
    let mutable p = ([&Block])::with_capacity(64)
    p = p.appending(f.entry)
    while p.length() > 0 {
        let b = p[p.length() - 1]
        p = p[..<p.length() - 1]
        let mutable s = b.succs
        if b.kind == BLOCK_FIRST {
            s = s[..<1]
        }
        for e in s {
            let c = e.b
            if c.id as integer >= reachable.length() {
                f.fatalf("block %s >= f.NumBlocks()=%d?", c, reachable.length())
            }
            if not reachable[c.id] {
                reachable[c.id] = true
                p = p.appending(c)
            }
        }
    }
    return reachable
}

//x:linkname live_values cmd/compile/internal/ssa.liveValues
// live_values returns the live values in f and a list of values that are eligible
// to be statements in reversed data flow order.
// The second result is used to help conserve statement boundaries for debugging.
// reachable is a map from block ID to whether the block is reachable.
// The caller should call f.Cache.freeBoolSlice(live) and f.Cache.freeValueSlice(liveOrderStmts).
// when they are done with the return values.
function live_values(mutable f: &Func, reachable: [boolean]) -> ([boolean], [&Value]) {
    let mutable live: [boolean] = nil
    let mutable live_order_stmts: [&Value] = nil
    live = f.cache.alloc_bool_slice(f.num_values())
    live_order_stmts = f.cache.alloc_value_slice(f.num_values())[..<0]
    if f.reg_alloc != nil {
        for i in 0..<live.length() {
            live[i] = true
        }
        return (live, live_order_stmts)
    }
    let mutable live_inl_idx: {integer: boolean} = nil
    let mutable pt = f.config.ctxt_field.pos_table
    for b in f.blocks {
        for v in b.values {
            let i = pt.pos(v.pos).base().inlining_index()
            if i < 0 {
                continue
            }
            if live_inl_idx == nil {
                live_inl_idx = ({integer: boolean})::new()
            }
            live_inl_idx[i] = true
        }
        let i = pt.pos(b.pos).base().inlining_index()
        if i < 0 {
            continue
        }
        if live_inl_idx == nil {
            live_inl_idx = ({integer: boolean})::new()
        }
        live_inl_idx[i] = true
    }
    let mutable q = f.cache.alloc_value_slice(f.num_values())[..<0]
    defer f.cache.free_value_slice(q)
    for b in f.blocks {
        if not reachable[b.id] {
            continue
        }
        for v in b.control_values() {
            if not live[v.id] {
                live[v.id] = true
                q = q.appending(v)
                if v.pos.is_stmt() != src::POS_NOT_STMT {
                    live_order_stmts = live_order_stmts.appending(v)
                }
            }
        }
        for v in b.values {
            if (opcode_table[v.op].call or opcode_table[v.op].has_side_effects or opcode_table[v.op].nil_check) and not live[v.id] {
                live[v.id] = true
                q = q.appending(v)
                if v.pos.is_stmt() != src::POS_NOT_STMT {
                    live_order_stmts = live_order_stmts.appending(v)
                }
            }
            if v.op == OP_INL_MARK {
                if not live_inl_idx[v.aux_int as integer] {
                    continue
                }
                live[v.id] = true
                q = q.appending(v)
                if v.pos.is_stmt() != src::POS_NOT_STMT {
                    live_order_stmts = live_order_stmts.appending(v)
                }
            }
        }
    }
    while q.length() > 0 {
        let v = q[q.length() - 1]
        q[q.length() - 1] = nil
        q = q[..<q.length() - 1]
        for (i, x) in v.args {
            if v.op == OP_PHI and not reachable[v.block.preds[i].b.id] {
                continue
            }
            if not live[x.id] {
                live[x.id] = true
                q = q.appending(x)
                if x.pos.is_stmt() != src::POS_NOT_STMT {
                    live_order_stmts = live_order_stmts.appending(x)
                }
            }
        }
    }
    return (live, live_order_stmts)
}

//x:linkname deadcode_inner cmd/compile/internal/ssa.deadcode
// deadcode_inner removes dead code from f.
function deadcode_inner(mutable f: &Func) {
    if f.reg_alloc != nil {
        f.fatalf("deadcode after regalloc")
    }
    let reachable = reachable_blocks(f)
    for b in f.blocks {
        if reachable[b.id] {
            continue
        }
        {
            let mutable i = 0
            while i < b.succs.length() {
                let e = b.succs[i]
                if reachable[e.b.id] {
                    b.remove_edge(i)
                } else {
                    i += 1
                }
            }
        }
    }
    for b in f.blocks {
        if not reachable[b.id] {
            continue
        }
        if b.kind != BLOCK_FIRST {
            continue
        }
        b.remove_edge(1)
        b.kind = BLOCK_PLAIN
        b.likely = BRANCH_UNKNOWN
    }
    copyelim_inner(f)
    let (live, order) = live_values(f, reachable)
    defer function() {
        f.cache.free_bool_slice(live)
    }()
    defer function() {
        f.cache.free_value_slice(order)
    }()
    let mutable s = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(s)
    let mutable i = 0
    for name in f.names {
        let mutable j = 0
        s.clear()
        let mutable values = f.named_values[*name]
        for v in values {
            if live[v.id] and not s.contains(v.id) {
                values[j] = v
                j += 1
                s.add(v.id)
            }
        }
        if j == 0 {
            f.named_values.remove(*name)
        } else {
            f.names[i] = name
            i += 1
            {
                let mutable k = values.length() - 1
                while k >= j {
                    values[k] = nil
                    k -= 1
                }
            }
            f.named_values[*name] = values[..<j]
        }
    }
    f.names[i..].clear()
    f.names = f.names[..<i]
    let mutable pending_lines = f.cached_line_starts
    pending_lines.clear()
    for (i, b) in f.blocks {
        if not reachable[b.id] {
            b.reset_controls()
        }
        for v in b.values {
            if not live[v.id] {
                v.reset_args()
                if v.pos.is_stmt() == src::POS_IS_STMT and reachable[b.id] {
                    pending_lines.set(v.pos, i as int32)
                }
            }
        }
    }
    {
        let mutable i = order.length() - 1
        while i >= 0 {
            let mutable w = order[i]
            {
                let (j, ok) = pending_lines.get(w.pos)
                if ok and f.blocks[j] == w.block {
                    w.pos = w.pos.with_is_stmt()
                    pending_lines.remove(w.pos)
                }
            }
            i -= 1
        }
    }
    pending_lines.foreach_entry(function(j: int32, l: uint, bi: int32) {
        let mutable b = f.blocks[bi]
        if b.pos.line() == l and b.pos.file_index() == j {
            b.pos = b.pos.with_is_stmt()
        }
    })
    for b in f.blocks {
        let mutable i = 0
        for v in b.values {
            if live[v.id] {
                b.values[i] = v
                i += 1
            } else {
                f.free_value(v)
            }
        }
        b.truncate_values(i)
    }
    i = 0
    for b in f.blocks {
        if reachable[b.id] {
            f.blocks[i] = b
            i += 1
        } else {
            if b.values.length() > 0 {
                b.fatalf("live values in unreachable block %v: %v", b, b.values)
            }
            f.free_block(b)
        }
    }
    f.blocks[i..].clear()
    f.blocks = f.blocks[..<i]
}

// Block.remove_edge removes the i'th outgoing edge from b (and
// the corresponding incoming edge from b.Succs[i].b).
// Note that this potentially reorders successors of b, so it
// must be used very carefully.
function (mutable b: &Block).remove_edge(i: integer) {
    let e = b.succs[i]
    let mutable c = e.b
    let j = e.i
    b.remove_succ(i)
    c.remove_pred(j)
    for v in c.values {
        if v.op != OP_PHI {
            continue
        }
        c.remove_phi_arg(v, j)
    }
}
