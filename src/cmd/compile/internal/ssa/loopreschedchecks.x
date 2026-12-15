// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/ssa/loopreschedchecks.x
module ssa

import cmd.compile.internal.types
import fmt
import unsafe as _

// an edgeMem records a backedge, together with the memory
// phi functions at the target of the backedge that must
// be updated when a rescheduling check replaces the backedge.
struct EdgeMem {
    e: Edge,
    m: &Value,
}

// a rewriteTarget is a value-argindex pair indicating
// where a rewrite is applied.  Note that this is for values,
// not for block controls, because block controls are not targets
// for the rewrites performed in inserting rescheduling checks.
struct RewriteTarget {
    v: &Value,
    i: integer,
}

struct Rewrite {
    before: &Value,
    after: &Value,
    rewrites: [RewriteTarget],
}

export function (mutable r: &Rewrite).string() -> string {
    let mutable s = "\n\tbefore=" + r.before.string() + ", after=" + r.after.string()
    for rw in r.rewrites {
        s += ", (i=" + fmt::sprint(rw.i) + ", v=" + rw.v.long_string() + ")"
    }
    s += "\n"
    return s
}

//x:linkname insert_loop_resched_checks cmd/compile/internal/ssa.insertLoopReschedChecks
// insert_loop_resched_checks inserts rescheduling checks on loop backedges.
function insert_loop_resched_checks(mutable f: &Func) {
    if f.no_split {
        return
    }
    let backedges_1 = backedges(f)
    if backedges_1.length() == 0 {
        return
    }
    let mutable last_mems = find_last_mems(f)
    defer f.cache.free_value_slice(last_mems)
    let idom = f.idom()
    let po = f.postorder_inner()
    let mutable sdom = f.sdom()
    if f.pass.debug > 1 {
        fmt::printf("before %s = %s\n", f.name, sdom.treestructure(f.entry))
    }
    let mutable tofix_backedges = ([EdgeMem])::with_length(0)
    for e in backedges_1 {
        tofix_backedges = tofix_backedges.appending(EdgeMem { e: e, m: nil })
    }
    if last_mems[f.entry.id] == nil {
        last_mems[f.entry.id] = f.entry.new_value0(f.entry.pos, OP_INIT_MEM, types::type_mem)
    }
    let mutable mem_defs_at_block_ends = f.cache.alloc_value_slice(f.num_blocks())
    defer f.cache.free_value_slice(mem_defs_at_block_ends)
    {
        let mutable i = po.length() - 1
        while i >= 0 {
            let b = po[i]
            let mutable mem = last_mems[b.id]
            {
                let mutable j = 0
                while mem == nil {
                    mem = mem_defs_at_block_ends[b.preds[j].b.id]
                    j += 1
                }
            }
            mem_defs_at_block_ends[b.id] = mem
            if f.pass.debug > 2 {
                fmt::printf("memDefsAtBlockEnds[%s] = %s\n", b, mem)
            }
            i -= 1
        }
    }
    let mutable newmemphis = ({&Block: Rewrite})::new()
    for (i, emc) in tofix_backedges {
        let e = emc.e
        let h = e.b
        let mutable header_mem_phi: &Value = nil
        for v in h.values {
            if v.op == OP_PHI and v.type.is_memory() {
                header_mem_phi = v
            }
        }
        if header_mem_phi == nil {
            let mem0 = mem_defs_at_block_ends[idom[h.id].id]
            header_mem_phi = new_phi_for(h, mem0)
            newmemphis[h] = Rewrite { before: mem0, after: header_mem_phi }
            add_d_fphis(mem0, h, h, f, mem_defs_at_block_ends, newmemphis, sdom)
        }
        tofix_backedges[i].m = header_mem_phi
    }
    if f.pass.debug > 0 {
        for (b, r) in newmemphis {
            fmt::printf("before b=%s, rewrite=%s\n", b, r.string())
        }
    }
    let df_phi_targets = ({RewriteTarget: boolean})::new()
    rewrite_new_phis(f.entry, f.entry, f, mem_defs_at_block_ends, newmemphis, df_phi_targets, sdom)
    if f.pass.debug > 0 {
        for (b, r) in newmemphis {
            fmt::printf("after b=%s, rewrite=%s\n", b, r.string())
        }
    }
    for r in newmemphis.values() {
        for rw in r.rewrites {
            rw.v.set_arg(rw.i, r.after)
        }
    }
    for emc in tofix_backedges {
        let e = emc.e
        let mutable header_mem_phi = emc.m
        let mutable h = e.b
        let i = e.i
        let p = h.preds[i]
        let mutable bb = p.b
        let mem0 = header_mem_phi.args[i]
        let mutable likely = BRANCH_LIKELY
        if p.i != 0 {
            likely = BRANCH_UNLIKELY
        }
        if bb.kind != BLOCK_PLAIN {
            bb.likely = likely
        }
        let mutable test = f.new_block(BLOCK_IF)
        let mutable sched = f.new_block(BLOCK_PLAIN)
        test.pos = bb.pos
        sched.pos = bb.pos
        let cfgtypes = &f.config.types
        let mutable pt = cfgtypes.uintptr
        let g = test.new_value1(bb.pos, OP_GET_G, pt, mem0)
        let sp = test.new_value0(bb.pos, OP_SP, pt)
        let mutable cmp_op = OP_LESS64_U
        if pt.size() == 4 {
            cmp_op = OP_LESS32_U
        }
        let limaddr = test.new_value1_i(bb.pos, OP_OFF_PTR, pt, 2 * pt.size(), g)
        let lim = test.new_value2(bb.pos, OP_LOAD, pt, limaddr, mem0)
        let cmp = test.new_value2(bb.pos, cmp_op, cfgtypes.bool, sp, lim)
        test.set_control(cmp)
        test.add_edge_to(sched)
        test.succs = test.succs.appending(Edge { b: h, i: i })
        h.preds[i] = Edge { b: test, i: 1 }
        header_mem_phi.set_arg(i, mem0)
        test.likely = BRANCH_UNLIKELY
        let resched = f.fe.syslook("goschedguarded")
        let call = sched.new_value1_a(bb.pos, OP_STATIC_CALL, types::type_result_mem, static_aux_call(resched, bb.func.abi_default.abi_analyze_types(nil, nil)), mem0)
        let mem1 = sched.new_value1_i(bb.pos, OP_SELECT_N, types::type_mem, 0, call)
        sched.add_edge_to(h)
        header_mem_phi.add_arg(mem1)
        bb.succs[p.i] = Edge { b: test, i: 0 }
        test.preds = test.preds.appending(Edge { b: bb, i: p.i })
        for v in h.values {
            if v.op == OP_PHI and v != header_mem_phi {
                v.add_arg(v.args[i])
            }
        }
    }
    f.invalidate_cfg()
    if f.pass.debug > 1 {
        sdom = new_sparse_tree(f, f.idom())
        fmt::printf("after %s = %s\n", f.name, sdom.treestructure(f.entry))
    }
}

//x:linkname new_phi_for cmd/compile/internal/ssa.newPhiFor
// new_phi_for inserts a new Phi function into b,
// with all inputs set to v.
function new_phi_for(mutable b: &Block, v: &Value) -> &Value {
    let mutable phi_v = b.new_value0(b.pos, OP_PHI, v.type)
    for _ in 0..<b.preds.length() {
        phi_v.add_arg(v)
    }
    return phi_v
}

//x:linkname rewrite_new_phis cmd/compile/internal/ssa.rewriteNewPhis
// rewrite_new_phis updates newphis[h] to record all places where the new phi function inserted
// in block h will replace a previous definition.  Block b is the block currently being processed;
// if b has its own phi definition then it takes the place of h.
// defsForUses provides information about other definitions of the variable that are present
// (and if nil, indicates that the variable is no longer live)
// sdom must yield a preorder of the flow graph if recursively walked, root-to-children.
// The result of newSparseOrderedTree with order supplied by a dfs-postorder satisfies this
// requirement.
function rewrite_new_phis(mutable h: &Block, b: &Block, f: &Func, defs_for_uses: [&Value], mutable newphis: {&Block: Rewrite}, mutable df_phi_targets: {RewriteTarget: boolean}, sdom: SparseTree) {
    {
        let (_, ok) = newphis[b]
        if ok {
            h = b
        }
    }
    let mutable change = newphis[h]
    let x = change.before
    let y = change.after
    if x != nil {
        let mutable p = &change.rewrites
        for v in b.values {
            if v == y {
                continue
            }
            for (i, w) in v.args {
                if w != x {
                    continue
                }
                let tgt = RewriteTarget { v: v, i: i }
                if df_phi_targets[tgt] {
                    continue
                }
                *p = (*p).appending(tgt)
                if f.pass.debug > 1 {
                    fmt::printf("added block target for h=%v, b=%v, x=%v, y=%v, tgt.v=%s, tgt.i=%d\n", h, b, x, y, v, i)
                }
            }
        }
        {
            let dfu = defs_for_uses[b.id]
            if dfu != nil and dfu.block != b {
                for e in b.succs {
                    let s = e.b
                    for v in s.values {
                        if v.op == OP_PHI and v.args[e.i] == x {
                            let tgt = RewriteTarget { v: v, i: e.i }
                            *p = (*p).appending(tgt)
                            df_phi_targets[tgt] = true
                            if f.pass.debug > 1 {
                                fmt::printf("added phi target for h=%v, b=%v, s=%v, x=%v, y=%v, tgt.v=%s, tgt.i=%d\n", h, b, s, x, y, v.long_string(), e.i)
                            }
                            break
                        }
                    }
                }
            }
        }
        newphis[h] = change
    }
    {
        let mutable c = sdom[b.id].child
        while c != nil {
            rewrite_new_phis(h, c, f, defs_for_uses, newphis, df_phi_targets, sdom)
            c = sdom[c.id].sibling
        }
    }
}

//x:linkname add_d_fphis cmd/compile/internal/ssa.addDFphis
// add_d_fphis creates new trivial phis that are necessary to correctly reflect (within SSA)
// a new definition for variable "x" inserted at h (usually but not necessarily a phi).
// These new phis can only occur at the dominance frontier of h; block s is in the dominance
// frontier of h if h does not strictly dominate s and if s is a successor of a block b where
// either b = h or h strictly dominates b.
// These newly created phis are themselves new definitions that may require addition of their
// own trivial phi functions in their own dominance frontier, and this is handled recursively.
function add_d_fphis(x: &Value, h: &Block, b: &Block, mutable f: &Func, def_for_uses: [&Value], mutable newphis: {&Block: Rewrite}, sdom: SparseTree) {
    let oldv = def_for_uses[b.id]
    if oldv != x {
        return
    }
    let idom = f.idom()
    label 'outer:
    for e in b.succs {
        let s = e.b
        if sdom.is_ancestor(h, s) {
            continue
        }
        {
            let (_, ok) = newphis[s]
            if ok {
                continue
            }
        }
        if x != nil {
            for v in s.values {
                if v.op == OP_PHI and v.args[e.i] == x {
                    continue 'outer
                }
            }
        }
        let old = def_for_uses[idom[s.id].id]
        let header_phi = new_phi_for(s, old)
        newphis[s] = Rewrite { before: old, after: header_phi }
        add_d_fphis(old, s, s, f, def_for_uses, newphis, sdom)
    }
    {
        let mutable c = sdom[b.id].child
        while c != nil {
            add_d_fphis(x, h, c, f, def_for_uses, newphis, sdom)
            c = sdom[c.id].sibling
        }
    }
}

//x:linkname find_last_mems cmd/compile/internal/ssa.findLastMems
// find_last_mems maps block ids to last memory-output op in a block, if any.
function find_last_mems(mutable f: &Func) -> [&Value] {
    let mutable stores: [&Value] = nil
    let mutable last_mems = f.cache.alloc_value_slice(f.num_blocks())
    let mutable store_use = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(store_use)
    for b in f.blocks {
        store_use.clear()
        stores = stores[..<0]
        let mutable mem_phi: &Value = nil
        for v in b.values {
            if v.op == OP_PHI {
                if v.type.is_memory() {
                    mem_phi = v
                }
                continue
            }
            if v.type.is_memory() {
                stores = stores.appending(v)
                for a in v.args {
                    if a.block == b and a.type.is_memory() {
                        store_use.add(a.id)
                    }
                }
            }
        }
        if stores.length() == 0 {
            last_mems[b.id] = mem_phi
            continue
        }
        let mutable last: &Value = nil
        for v in stores {
            if store_use.contains(v.id) {
                continue
            }
            if last != nil {
                b.fatalf("two final stores - simultaneous live stores %s %s", last, v)
            }
            last = v
        }
        if last == nil {
            b.fatalf("no last store found - cycle?")
        }
        if last.type.is_tuple() {
            last = b.new_value1(last.pos, OP_SELECT1, types::type_mem, last)
        } else if last.type.is_results() {
            last = b.new_value1_i(last.pos, OP_SELECT_N, types::type_mem, (last.type.num_fields() - 1) as int64, last)
        }
        last_mems[b.id] = last
    }
    return last_mems
}

// mark values
type MarkKind = uint8

const NOT_FOUND: MarkKind = 0

const NOT_EXPLORED: MarkKind = 1

const EXPLORED: MarkKind = 2

const DONE: MarkKind = 3

struct BackedgesState {
    b: &Block,
    i: integer,
}

// backedges returns a slice of successor edges that are back
// edges.  For reducible loops, edge.b is the header.
function backedges(mutable f: &Func) -> [Edge] {
    let mutable edges = ([Edge])::with_length(0)
    let mutable mark = ([MarkKind])::with_length(f.num_blocks())
    let mutable stack = ([BackedgesState])::with_length(0)
    mark[f.entry.id] = NOT_EXPLORED
    stack = stack.appending(BackedgesState { b: f.entry, i: 0 })
    while stack.length() > 0 {
        let l = stack.length()
        let x = stack[l - 1]
        if x.i < x.b.succs.length() {
            let e = x.b.succs[x.i]
            stack[l - 1].i += 1
            let s = e.b
            if mark[s.id] == NOT_FOUND {
                mark[s.id] = NOT_EXPLORED
                stack = stack.appending(BackedgesState { b: s, i: 0 })
            } else if mark[s.id] == NOT_EXPLORED {
                edges = edges.appending(e)
            }
        } else {
            mark[x.b.id] = DONE
            stack = stack[0..<l - 1]
        }
    }
    return edges
}
