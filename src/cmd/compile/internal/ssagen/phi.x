// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssagen/phi.go
module ssagen

import container.heap
import fmt
import cmd.compile.internal.ir
import cmd.compile.internal.ssa
import cmd.compile.internal.types
import cmd.internal.src

const SMALL_BLOCKS = 500

const DEBUG_PHI = false

// FwdRefAux wraps an arbitrary ir.Node as an ssa.Aux for use with OpFwdref.
struct FwdRefAux {
    _pad0: [() -> unit; 0],
    export n: ir::Node,
}

export function (FwdRefAux).can_be_an_ssa_aux() {
}

// State.insert_phis finds all the places in the function where a phi is
// necessary and inserts them.
// Uses FwdRef ops to find all uses of variables, and s.defvars to find
// all definitions.
// Phi values are inserted, and all FwdRefs are changed to a Copy
// of the appropriate phi or definition.
// TODO: make this part of cmd/compile/internal/ssa somehow?
function (s: &State_inner).insert_phis() {
    if s.f.blocks.length() <= SMALL_BLOCKS {
        let mutable sps = SimplePhiState { s: s, f: s.f, defvars: s.defvars }
        sps.insert_phis()
        return
    }
    let mutable ps = PhiState { s: s, f: s.f, defvars: s.defvars }
    ps.insert_phis()
}

struct PhiState {
    s: &State_inner,
    f: &ssa::Func,
    defvars: [{ir::Node: &ssa::Value}],
    varnum: {ir::Node: int32},
    idom: [&ssa::Block],
    tree: [DomBlock],
    level: [int32],
    priq: BlockHeap,
    q: [&ssa::Block],
    queued: &SparseSet,
    has_phi: &SparseSet,
    has_def: &SparseSet,
    placeholder: &ssa::Value,
}

function (mutable s: &PhiState).insert_phis() {
    if DEBUG_PHI {
        fmt::println(s.f.string())
    }
    s.varnum = ({ir::Node: int32})::new()
    let mutable vars: [ir::Node] = nil
    let mutable vartypes: [&types::Type] = nil
    for b in s.f.blocks {
        for v in b.values {
            if v.op != ssa::OP_FWD_REF {
                continue
            }
            let var_ = (assert_as<FwdRefAux>(v.aux)).n
            if b.preds.length() == 1 {
                let c = b.preds[0].block()
                {
                    let w = s.defvars[c.id][var_]
                    if w != nil {
                        v.op = ssa::OP_COPY
                        v.aux = nil
                        v.add_arg(w)
                        continue
                    }
                }
            }
            {
                let (_, ok) = s.varnum[var_]
                if ok {
                    continue
                }
            }
            s.varnum[var_] = vartypes.length() as int32
            if DEBUG_PHI {
                fmt::printf("var%d = %v\n", vartypes.length(), var_)
            }
            vars = vars.appending(var_)
            vartypes = vartypes.appending(v.type)
        }
    }
    if vartypes.length() == 0 {
        return
    }
    let mutable defs = ([[&ssa::Block]])::with_length(vartypes.length())
    for b in s.f.blocks {
        for var_ in s.defvars[b.id].keys() {
            {
                let (n, ok) = s.varnum[var_]
                if ok {
                    defs[n] = defs[n].appending(b)
                }
            }
        }
    }
    s.idom = s.f.idom()
    s.tree = ([DomBlock])::with_length(s.f.num_blocks())
    for b in s.f.blocks {
        let p = s.idom[b.id]
        if p != nil {
            s.tree[b.id].sibling = s.tree[p.id].first_child
            s.tree[p.id].first_child = b
        }
    }
    s.level = ([int32])::with_length(s.f.num_blocks())
    let mutable b = s.f.entry
    label 'levels:
    loop {
        {
            let p = s.idom[b.id]
            if p != nil {
                s.level[b.id] = s.level[p.id] + 1
                if DEBUG_PHI {
                    fmt::printf("level %s = %d\n", b, s.level[b.id])
                }
            }
        }
        {
            let c = s.tree[b.id].first_child
            if c != nil {
                b = c
                continue
            }
        }
        loop {
            {
                let c = s.tree[b.id].sibling
                if c != nil {
                    b = c
                    continue 'levels
                }
            }
            b = s.idom[b.id]
            if b == nil {
                break 'levels
            }
        }
    }
    s.priq.level = s.level
    s.q = ([&ssa::Block])::with_capacity(s.f.num_blocks())
    s.queued = new_sparse_set(s.f.num_blocks())
    s.has_phi = new_sparse_set(s.f.num_blocks())
    s.has_def = new_sparse_set(s.f.num_blocks())
    s.placeholder = s.s.entry_new_value0(ssa::OP_UNKNOWN, types::type_invalid)
    for n in 0..<vartypes.length() {
        s.insert_var_phis(n, vars[n], defs[n], vartypes[n])
    }
    s.resolve_fwd_refs()
    for b in s.f.blocks {
        for v in b.values {
            if v.op == ssa::OP_PHI {
                v.aux_int = 0
            }
            if v.op == ssa::OP_FWD_REF {
                v.op = ssa::OP_UNKNOWN
                v.aux = nil
            }
        }
    }
}

function (mutable s: &PhiState).insert_var_phis(n: integer, var_: ir::Node, defs: [&ssa::Block], typ: &types::Type) {
    let mutable priq = &s.priq
    let mutable q = s.q
    let mutable queued = s.queued
    queued.clear()
    let mutable has_phi = s.has_phi
    has_phi.clear()
    let mutable has_def = s.has_def
    has_def.clear()
    for b in defs {
        priq.a = priq.a.appending(b)
        has_def.add(b.id)
        if DEBUG_PHI {
            fmt::printf("def of var%d in %s\n", n, b)
        }
    }
    heap::init(priq)
    while priq.a.length() > 0 {
        let current_root = assert_as<&ssa::Block>(heap::pop(priq))
        if DEBUG_PHI {
            fmt::printf("currentRoot %s\n", current_root)
        }
        if queued.contains(current_root.id) {
            s.s.fatalf("root already in queue")
        }
        q = q.appending(current_root)
        queued.add(current_root.id)
        while q.length() > 0 {
            let b = q[q.length() - 1]
            q = q[..<q.length() - 1]
            if DEBUG_PHI {
                fmt::printf("  processing %s\n", b)
            }
            let current_root_level = s.level[current_root.id]
            for e in b.succs {
                let mutable c = e.block()
                if s.level[c.id] > current_root_level {
                    continue
                }
                if has_phi.contains(c.id) {
                    continue
                }
                has_phi.add(c.id)
                let mutable v = c.new_value0_i(s.s.block_starts[b.id], ssa::OP_PHI, typ, n as int64)
                if var_.op() == ir::ONAME {
                    s.s.add_named_value(assert_as<&ir::Name>(var_), v)
                }
                for _ in 0..<c.preds.length() {
                    v.add_arg(s.placeholder)
                }
                if DEBUG_PHI {
                    fmt::printf("new phi for var%d in %s: %s\n", n, c, v)
                }
                if not has_def.contains(c.id) {
                    heap::push(priq, c)
                    has_def.add(c.id)
                }
            }
            {
                let mutable c = s.tree[b.id].first_child
                while c != nil {
                    if not queued.contains(c.id) {
                        q = q.appending(c)
                        queued.add(c.id)
                    }
                    c = s.tree[c.id].sibling
                }
            }
        }
    }
}

// PhiState.resolve_fwd_refs links all FwdRef uses up to their nearest dominating definition.
function (s: &PhiState).resolve_fwd_refs() {
    let mutable values = ([&ssa::Value])::with_length(s.varnum.length())
    for i in 0..<values.length() {
        values[i] = s.placeholder
    }
    // Stack of work to do.
    struct StackEntry {
        b: &ssa::Block,
        n: int32,
        v: &ssa::Value,
    }
    let mutable stk: [StackEntry] = nil
    stk = stk.appending(StackEntry { b: s.f.entry })
    while stk.length() > 0 {
        let work = stk[stk.length() - 1]
        stk = stk[..<stk.length() - 1]
        let b = work.b
        if b == nil {
            values[work.n] = work.v
            continue
        }
        for v in b.values {
            if v.op != ssa::OP_PHI {
                continue
            }
            let n = v.aux_int as int32
            stk = stk.appending(StackEntry { n: n, v: values[n] })
            values[n] = v
        }
        for v in b.values {
            if v.op != ssa::OP_FWD_REF {
                continue
            }
            let n = s.varnum[(assert_as<FwdRefAux>(v.aux)).n]
            v.op = ssa::OP_COPY
            v.aux = nil
            v.add_arg(values[n])
        }
        for (var_, v) in s.defvars[b.id] {
            let (n, ok) = s.varnum[var_]
            if not ok {
                continue
            }
            stk = stk.appending(StackEntry { n: n, v: values[n] })
            values[n] = v
        }
        for e in b.succs {
            let c = e.block()
            let i = e.index()
            {
                let mutable j = c.values.length() - 1
                while j >= 0 {
                    let mutable v = c.values[j]
                    if v.op != ssa::OP_PHI {
                        break
                    }
                    {
                        let w = values[v.aux_int]
                        if w.op != ssa::OP_UNKNOWN {
                            v.set_arg(i, w)
                        }
                    }
                    j -= 1
                }
            }
        }
        {
            let mutable c = s.tree[b.id].first_child
            while c != nil {
                stk = stk.appending(StackEntry { b: c })
                c = s.tree[c.id].sibling
            }
        }
    }
}

// DomBlock contains extra per-block information to record the dominator tree.
struct DomBlock {
    first_child: &ssa::Block,
    sibling: &ssa::Block,
}

// A block heap is used as a priority queue to implement the PiggyBank
// from Sreedhar and Gao.  That paper uses an array which is better
// asymptotically but worse in the common case when the PiggyBank
// holds a sparse set of blocks.
struct BlockHeap {
    a: [&ssa::Block],
    level: [int32],
}

export function (h: &BlockHeap).len() -> integer {
    return h.a.length()
}

export function (h: &BlockHeap).swap(i: integer, j: integer) {
    let mutable a = h.a
    (a[i], a[j]) = (a[j], a[i])
}

export function (mutable h: &BlockHeap).push(x: any) {
    let v = assert_as<&ssa::Block>(x)
    h.a = h.a.appending(v)
}

export function (mutable h: &BlockHeap).pop() -> any {
    let old = h.a
    let n = old.length()
    let x = old[n - 1]
    h.a = old[..<n - 1]
    return x
}

export function (h: &BlockHeap).less(i: integer, j: integer) -> boolean {
    return h.level[h.a[i].id] > h.level[h.a[j].id]
}

// copy of ../ssa/sparseset.go
// TODO: move this file to ../ssa, then use sparseSet there.
struct SparseSet {
    dense: [ssa::ID],
    sparse: [int32],
}

// new_sparse_set returns a sparseSet that can represent
// integers between 0 and n-1.
function new_sparse_set(n: integer) -> &SparseSet {
    return &SparseSet { dense: nil, sparse: ([int32])::with_length(n) }
}

function (s: &SparseSet).contains(x: ssa::ID) -> boolean {
    let i = s.sparse[x]
    return i < s.dense.length() as int32 and s.dense[i] == x
}

function (mutable s: &SparseSet).add(x: ssa::ID) {
    let i = s.sparse[x]
    if i < s.dense.length() as int32 and s.dense[i] == x {
        return
    }
    s.dense = s.dense.appending(x)
    s.sparse[x] = (s.dense.length() as int32) - 1
}

function (mutable s: &SparseSet).clear() {
    s.dense = s.dense[..<0]
}

// Variant to use for small functions.
struct SimplePhiState {
    s: &State_inner,
    f: &ssa::Func,
    fwdrefs: [&ssa::Value],
    defvars: [{ir::Node: &ssa::Value}],
    reachable: [boolean],
}

function (mutable s: &SimplePhiState).insert_phis() {
    s.reachable = ssa::reachable_blocks(s.f)
    for b in s.f.blocks {
        for v in b.values {
            if v.op != ssa::OP_FWD_REF {
                continue
            }
            s.fwdrefs = s.fwdrefs.appending(v)
            let var_ = (assert_as<FwdRefAux>(v.aux)).n
            {
                let (_, ok) = s.defvars[b.id][var_]
                if not ok {
                    s.defvars[b.id][var_] = v
                }
            }
        }
    }
    let mutable args: [&ssa::Value] = nil
    label 'loop:
    while s.fwdrefs.length() > 0 {
        let mutable v = s.fwdrefs[s.fwdrefs.length() - 1]
        s.fwdrefs = s.fwdrefs[..<s.fwdrefs.length() - 1]
        let b = v.block
        let var_ = (assert_as<FwdRefAux>(v.aux)).n
        if b == s.f.entry {
            s.s.fatalf("value %v (%v) incorrectly live at entry", var_, v)
        }
        if not s.reachable[b.id] {
            v.op = ssa::OP_UNKNOWN
            v.aux = nil
            continue
        }
        args = args[..<0]
        for e in b.preds {
            args = args.appending(s.lookup_var_outgoing(e.block(), v.type, var_, v.pos))
        }
        let mutable w: &ssa::Value = nil
        for a in args {
            if a == v {
                continue
            }
            if a == w {
                continue
            }
            if w != nil {
                v.op = ssa::OP_PHI
                v.add_args(args...)
                v.aux = nil
                v.pos = s.s.block_starts[b.id]
                continue 'loop
            }
            w = a
        }
        if w == nil {
            s.s.fatalf("no witness for reachable phi %s", v)
        }
        v.op = ssa::OP_COPY
        v.aux = nil
        v.add_arg(w)
    }
}

// SimplePhiState.lookup_var_outgoing finds the variable's value at the end of block b.
function (mutable s: &SimplePhiState).lookup_var_outgoing(mutable b: &ssa::Block, t: &types::Type, var_: ir::Node, line: src::XPos) -> &ssa::Value {
    loop {
        {
            let v = s.defvars[b.id][var_]
            if v != nil {
                return v
            }
        }
        if b.preds.length() != 1 {
            break
        }
        b = b.preds[0].block()
        if not s.reachable[b.id] {
            break
        }
    }
    let v = b.new_value0_a(line, ssa::OP_FWD_REF, t, FwdRefAux { n: var_ })
    s.defvars[b.id][var_] = v
    if var_.op() == ir::ONAME {
        s.s.add_named_value(assert_as<&ir::Name>(var_), v)
    }
    s.fwdrefs = s.fwdrefs.appending(v)
    return v
}
