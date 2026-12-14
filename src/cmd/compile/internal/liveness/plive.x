// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Garbage collector liveness bitmap generation.
// The command line flag -live causes this code to print debug information.
// The levels are:
//
//	-live (aka -live=1): print liveness lists as code warnings at safe points
//	-live=2: print an assembly listing with liveness annotations
//
// Each level includes the earlier output as well.

// Translated from go1.27.5 src/cmd/compile/internal/liveness/plive.go
module liveness

import cmp
import fmt
import math
import os
import slices
import sort
import strings
import cmd.compile.internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.bitvec
import cmd.compile.internal.ir
import cmd.compile.internal.objw
import cmd.compile.internal.reflectdata
import cmd.compile.internal.ssa
import cmd.compile.internal.typebits
import cmd.compile.internal.types
import cmd.internal.hash
import cmd.internal.obj
import cmd.internal.src
import internal.abi as rtabi

// BlockEffects summarizes the liveness effects on an SSA block.
struct BlockEffects {
    uevar: bitvec::BitVec,
    varkill: bitvec::BitVec,
    livein: bitvec::BitVec,
    liveout: bitvec::BitVec,
}

// A collection of global state used by Liveness analysis.
export struct Liveness {
    fn: &ir::Func,
    f: &ssa::Func,
    vars: [&ir::Name],
    idx: {&ir::Name: int32},
    stkptrsize: int64,
    be: [BlockEffects],
    all_unsafe: boolean,
    unsafe_points: bitvec::BitVec,
    unsafe_blocks: bitvec::BitVec,
    livevars: [bitvec::BitVec],
    liveness_map: Map,
    stack_map_set: BvecSet,
    stack_maps: [bitvec::BitVec],
    cache: Progeffectscache,
    part_live_args: {&ir::Name: boolean},
    do_clobber: boolean,
    no_clobber_args: boolean,
    conservative_writes: boolean,
}

// Map maps from *ssa.Value to StackMapIndex.
// Also keeps track of unsafe ssa.Values and ssa.Blocks.
// (unsafe = can't be interrupted during GC.)
export struct Map {
    export vals: {ssa::ID: objw::StackMapIndex},
    export unsafe_vals: {ssa::ID: boolean},
    export unsafe_blocks: {ssa::ID: boolean},
    export defer_return: objw::StackMapIndex,
}

function (mutable m: &Map).reset() {
    if m.vals == nil {
        m.vals = ({ssa::ID: objw::StackMapIndex})::new()
        m.unsafe_vals = ({ssa::ID: boolean})::new()
        m.unsafe_blocks = ({ssa::ID: boolean})::new()
    } else {
        m.vals.clear()
        m.unsafe_vals.clear()
        m.unsafe_blocks.clear()
    }
    m.defer_return = objw::STACK_MAP_DONT_CARE
}

function (mutable m: &Map).set(v: &ssa::Value, i: objw::StackMapIndex) {
    m.vals[v.id] = i
}

function (mutable m: &Map).set_unsafe_val(v: &ssa::Value) {
    m.unsafe_vals[v.id] = true
}

function (mutable m: &Map).set_unsafe_block(b: &ssa::Block) {
    m.unsafe_blocks[b.id] = true
}

export function (m: Map).get(v: &ssa::Value) -> objw::StackMapIndex {
    {
        let (idx, ok) = m.vals[v.id]
        if ok {
            return idx
        }
    }
    return objw::STACK_MAP_DONT_CARE
}

export function (m: Map).get_unsafe(v: &ssa::Value) -> boolean {
    return m.unsafe_vals[v.id]
}

export function (m: Map).get_unsafe_block(b: &ssa::Block) -> boolean {
    return m.unsafe_blocks[b.id]
}

struct Progeffectscache {
    retuevar: [int32],
    tailuevar: [int32],
    initialized: boolean,
}

// should_track reports whether the liveness analysis
// should track the variable n.
// We don't care about variables that have no pointers,
// nor do we care about non-local variables,
// nor do we care about empty structs (handled by the pointer check),
// nor do we care about the fake PAUTOHEAP variables.
function should_track(mutable n: &ir::Name) -> boolean {
    return ((n.class == ir::PAUTO and n.mini_expr.mini_node.esc() != ir::ESC_HEAP) or n.class == ir::PPARAM or n.class == ir::PPARAMOUT) and n.mini_expr.type().has_pointers()
}

// getvariables returns the list of on-stack variables that we need to track
// and a map for looking up indices by *Node.
function getvariables(fn: &ir::Func) -> ([&ir::Name], {&ir::Name: int32}) {
    let mutable vars: [&ir::Name] = nil
    for n in fn.dcl {
        if should_track(n) {
            vars = vars.appending(n)
        }
    }
    let mutable idx = ({&ir::Name: int32})::with_capacity(vars.length())
    for (i, n) in vars {
        idx[n] = i as int32
    }
    return (vars, idx)
}

function (mutable lv: &Liveness).initcache() {
    if lv.cache.initialized {
        base::fatalf("liveness cache initialized twice")
        return
    }
    lv.cache.initialized = true
    for (i, node) in lv.vars {
        when node.class is {
            ir::PPARAM => {
                lv.cache.tailuevar = lv.cache.tailuevar.appending(i as int32)
            }
            ir::PPARAMOUT => {
                lv.cache.retuevar = lv.cache.retuevar.appending(i as int32)
            }
        }
    }
}

// A liveEffect is a set of flags that describe an instruction's
// liveness effects on a variable.
// The possible flags are:
// uevar - used by the instruction
// varkill - killed by the instruction (set)
// A kill happens after the use (for an instruction that updates a value, for example).
type LiveEffect = integer

const UEVAR: LiveEffect = 1

const VARKILL: LiveEffect = 2

// Liveness.value_effects returns the index of a variable in lv.vars and the
// liveness effects v has on that variable.
// If v does not affect any tracked variables, it returns -1, 0.
function (mutable lv: &Liveness).value_effects(v: &ssa::Value) -> (int32, LiveEffect) {
    let (mutable n, e) = affected_var(v)
    if e == 0 or n == nil {
        return (-1, 0)
    }
    when v.op is {
        ssa::OP_VAR_DEF | ssa::OP_VAR_LIVE | ssa::OP_KEEP_ALIVE => {
            if not n.used() {
                return (-1, 0)
            }
        }
    }
    if n.class == ir::PPARAM and not n.addrtaken() and n.mini_expr.type().size() > types::ptr_size as int64 {
        lv.part_live_args[n] = true
    }
    let mutable effect: LiveEffect = 0
    if e & (ssa::SYM_READ | ssa::SYM_ADDR) != 0 {
        effect |= UEVAR
    }
    if e & ssa::SYM_WRITE != 0 {
        if not isfat(n.mini_expr.type()) or v.op == ssa::OP_VAR_DEF {
            effect |= VARKILL
        } else if lv.conservative_writes {
            effect |= UEVAR
        }
    }
    if effect == 0 {
        return (-1, 0)
    }
    {
        let (pos, ok) = lv.idx[n]
        if ok {
            return (pos, effect)
        }
    }
    return (-1, 0)
}

// affected_var returns the *ir.Name node affected by v.
function affected_var(mutable v: &ssa::Value) -> (&ir::Name, ssa::SymEffect) {
    when v.op is {
        ssa::OP_LOAD_REG => {
            let (n, _) = ssa::auto_var(v.args[0])
            return (n, ssa::SYM_READ)
        }
        ssa::OP_STORE_REG => {
            let (n, _) = ssa::auto_var(v)
            return (n, ssa::SYM_WRITE)
        }
        ssa::OP_ARG_INT_REG => {
            let (n, _) = ssa::auto_var(v)
            return (n, ssa::SYM_READ)
        }
        ssa::OP_VAR_LIVE => {
            return (assert_as<&ir::Name>(v.aux), ssa::SYM_READ)
        }
        ssa::OP_VAR_DEF => {
            return (assert_as<&ir::Name>(v.aux), ssa::SYM_WRITE)
        }
        ssa::OP_KEEP_ALIVE => {
            let (n, _) = ssa::auto_var(v.args[0])
            return (n, ssa::SYM_READ)
        }
    }
    let e = v.op.sym_effect()
    if e == 0 {
        return (nil, 0)
    }
    when v.aux is {
        nil | &obj::LSym => {
            return (nil, e)
        }
        &ir::Name as a => {
            return (a, e)
        }
        _ => {
            base::fatalf("weird aux: %s", v.long_string())
            return (nil, e)
        }
    }
}

struct LivenessFuncCache {
    be: [BlockEffects],
    liveness_map: Map,
}

// Constructs a new liveness structure used to hold the global state of the
// liveness computation. The cfg argument is a slice of *BasicBlocks and the
// vars argument is a slice of *Nodes.
function newliveness(fn: &ir::Func, mutable f: &ssa::Func, vars: [&ir::Name], idx: {&ir::Name: int32}, stkptrsize: int64) -> &Liveness {
    let mutable lv = &Liveness { fn: fn, f: f, vars: vars, idx: idx, stkptrsize: stkptrsize }
    {
        let (mutable lc, _) = try_as<&LivenessFuncCache>(f.cache.liveness)
        if lc == nil {
            f.cache.liveness = &LivenessFuncCache {}
        } else {
            if lc.be.capacity() >= f.num_blocks() {
                lv.be = lc.be[..<f.num_blocks()]
            }
            lv.liveness_map = Map {
                vals: lc.liveness_map.vals,
                unsafe_vals: lc.liveness_map.unsafe_vals,
                unsafe_blocks: lc.liveness_map.unsafe_blocks,
                defer_return: objw::STACK_MAP_DONT_CARE,
            }
            lc.liveness_map.vals = nil
            lc.liveness_map.unsafe_vals = nil
            lc.liveness_map.unsafe_blocks = nil
        }
    }
    if lv.be == nil {
        lv.be = ([BlockEffects])::with_length(f.num_blocks())
    }
    let nblocks = f.blocks.length() as int32
    let nvars = vars.length() as int32
    let mutable bulk = bitvec::new_bulk(nvars, nblocks * 4)
    for b in f.blocks {
        let mutable be = lv.block_effects(b)
        be.uevar = bulk.next()
        be.varkill = bulk.next()
        be.livein = bulk.next()
        be.liveout = bulk.next()
    }
    lv.liveness_map.reset()
    lv.mark_unsafe_points()
    lv.part_live_args = ({&ir::Name: boolean})::new()
    lv.enable_clobber()
    return lv
}

function (mutable lv: &Liveness).block_effects(b: &ssa::Block) -> &BlockEffects {
    return &lv.be[b.id]
}

// Generates live pointer value maps for arguments and local variables. The
// this argument and the in arguments are always assumed live. The vars
// argument is a slice of *Nodes.
function (mutable lv: &Liveness).pointer_map(liveout: bitvec::BitVec, vars: [&ir::Name], args: bitvec::BitVec, locals: bitvec::BitVec) {
    let mutable slots_seen: {int64: &ir::Name} = nil
    let check_for_duplicate_slots = base::debug.merge_locals != 0
    if check_for_duplicate_slots {
        slots_seen = ({int64: &ir::Name})::new()
    }
    {
        let mutable i = 0 as int32
        loop {
            i = liveout.next(i)
            if i < 0 {
                break
            }
            let mutable node = vars[i]
            when node.class is {
                ir::PPARAM | ir::PPARAMOUT => {
                    if not node.is_output_param_in_registers() {
                        if node.frame_offset() < 0 {
                            lv.f.fatalf("Node %v has frameoffset %d\n", node.sym().name, node.frame_offset())
                        }
                        typebits::set_no_check(node.mini_expr.type(), node.frame_offset(), args)
                        break
                    }
                    {
                        if check_for_duplicate_slots {
                            {
                                let (mutable prev, ok) = slots_seen[node.frame_offset()]
                                if ok {
                                    base::fatalf_at(node.mini_expr.mini_node.pos(), "two vars live at pointerMap generation: %q and %q", prev.sym().name, node.sym().name)
                                }
                            }
                            slots_seen[node.frame_offset()] = node
                        }
                        typebits::set(node.mini_expr.type(), node.frame_offset() + lv.stkptrsize, locals)
                    }
                }
                ir::PAUTO => {
                    if check_for_duplicate_slots {
                        {
                            let (mutable prev, ok) = slots_seen[node.frame_offset()]
                            if ok {
                                base::fatalf_at(node.mini_expr.mini_node.pos(), "two vars live at pointerMap generation: %q and %q", prev.sym().name, node.sym().name)
                            }
                        }
                        slots_seen[node.frame_offset()] = node
                    }
                    typebits::set(node.mini_expr.type(), node.frame_offset() + lv.stkptrsize, locals)
                }
            }
            i += 1
        }
    }
}

// is_unsafe indicates that all points in this function are
// unsafe-points.
export function is_unsafe(f: &ssa::Func) -> boolean {
    return base::flag.compiling_runtime or f.no_split
}

// Liveness.mark_unsafe_points finds unsafe points and computes lv.unsafePoints.
function (mutable lv: &Liveness).mark_unsafe_points() {
    if is_unsafe(lv.f) {
        lv.all_unsafe = true
        return
    }
    lv.unsafe_points = bitvec::new(lv.f.num_values() as int32)
    lv.unsafe_blocks = bitvec::new(lv.f.num_blocks() as int32)
    for b in lv.f.blocks {
        for v in b.values {
            if v.op.unsafe_point() {
                lv.unsafe_points.set(v.id as int32)
            }
        }
    }
    for b in lv.f.blocks {
        for v in b.values {
            if v.op != ssa::OP_W_BEND {
                continue
            }
            let mutable m = v
            loop {
                m = m.memory_arg()
                if m.block != b {
                    lv.f.fatalf("can't find Phi before write barrier end mark %v", v)
                }
                if m.op == ssa::OP_PHI {
                    break
                }
            }
            if m.args.length() != 2 {
                lv.f.fatalf("phi before write barrier end mark has %d args, want 2", m.args.length())
            }
            let c = b.preds[0].block()
            let d = b.preds[1].block()
            let mutable decision_block: &ssa::Block = nil
            if c.preds.length() == 1 and c.preds[0].block() == d {
                decision_block = d
            } else if d.preds.length() == 1 and d.preds[0].block() == c {
                decision_block = c
            } else if c.preds.length() == 1 and d.preds.length() == 1 and c.preds[0].block() == d.preds[0].block() {
                decision_block = c.preds[0].block()
            } else {
                lv.f.fatalf("can't find write barrier pattern %v", v)
            }
            if decision_block.succs.length() != 2 {
                lv.f.fatalf("common predecessor block the wrong type %s", decision_block.kind)
            }
            let mutable load: &ssa::Value = nil
            let mutable v = decision_block.controls[0]
            loop {
                if v.memory_arg() != nil {
                    {
                        let (sym, ok) = try_as<&obj::LSym>(v.aux)
                        if ok and sym == ir::syms.write_barrier {
                            load = v
                            break
                        }
                    }
                    {
                        let (sym, ok) = try_as<&obj::LSym>(v.args[0].aux)
                        if ok and sym == ir::syms.write_barrier {
                            load = v
                            break
                        }
                    }
                    v.fatalf("load of write barrier flag not from correct global: %s", v.long_string())
                }
                if v.args.length() == 1 or (v.args.length() == 2 and v.args[0] == v.args[1]) {
                    v = v.args[0]
                    continue
                }
                v.fatalf("write barrier control value has more than one argument: %s", v.long_string())
            }
            let mutable found = false
            for v in decision_block.values {
                if found {
                    lv.unsafe_points.set(v.id as int32)
                }
                found = found or v == load
            }
            lv.unsafe_blocks.set(decision_block.id as int32)
            for e in decision_block.succs {
                let x = e.block()
                if x == b {
                    continue
                }
                for v in x.values {
                    lv.unsafe_points.set(v.id as int32)
                }
                lv.unsafe_blocks.set(x.id as int32)
            }
            for v in b.values {
                if v.op == ssa::OP_W_BEND {
                    break
                }
                lv.unsafe_points.set(v.id as int32)
            }
        }
    }
}

// Returns true for instructions that must have a stack map.
// This does not necessarily mean the instruction is a safe-point. In
// particular, call Values can have a stack map in case the callee
// grows the stack, but not themselves be a safe-point.
function (lv: &Liveness).has_stack_map(v: &ssa::Value) -> boolean {
    if not v.op.is_call() {
        return false
    }
    {
        let (sym, ok) = try_as<&ssa::AuxCall>(v.aux)
        if ok and (sym.fn == ir::syms.wb_zero or sym.fn == ir::syms.wb_move) {
            return false
        }
    }
    return true
}

// Initializes the sets for solving the live variables. Visits all the
// instructions in each basic block to summarizes the information at each basic
// block
function (mutable lv: &Liveness).prologue() {
    lv.initcache()
    for b in lv.f.blocks {
        let be = lv.block_effects(b)
        {
            let mutable j = b.values.length() - 1
            while j >= 0 {
                let (pos, e) = lv.value_effects(b.values[j])
                if e & VARKILL != 0 {
                    be.varkill.set(pos)
                    be.uevar.unset(pos)
                }
                if e & UEVAR != 0 {
                    be.uevar.set(pos)
                }
                j -= 1
            }
        }
    }
}

// Solve the liveness dataflow equations.
function (mutable lv: &Liveness).solve() {
    let nvars = lv.vars.length() as int32
    let newlivein = bitvec::new(nvars)
    let newliveout = bitvec::new(nvars)
    let po = lv.f.postorder()
    {
        let mutable change = true
        while change {
            change = false
            for b in po {
                let be = lv.block_effects(b)
                newliveout.clear()
                when b.kind is {
                    ssa::BLOCK_RET => {
                        for pos in lv.cache.retuevar {
                            newliveout.set(pos)
                        }
                    }
                    ssa::BLOCK_RET_JMP => {
                        for pos in lv.cache.tailuevar {
                            newliveout.set(pos)
                        }
                    }
                    ssa::BLOCK_EXIT => {
                    }
                    _ => {
                        newliveout.copy(lv.block_effects(b.succs[0].block()).livein)
                        for succ in b.succs[1..] {
                            newliveout.or(newliveout, lv.block_effects(succ.block()).livein)
                        }
                    }
                }
                if not be.liveout.eq(newliveout) {
                    change = true
                    be.liveout.copy(newliveout)
                }
                newlivein.and_not(be.liveout, be.varkill)
                be.livein.or(newlivein, be.uevar)
            }
        }
    }
}

// Visits all instructions in a basic block and computes a bit vector of live
// variables at each safe point locations.
function (mutable lv: &Liveness).epilogue() {
    let nvars = lv.vars.length() as int32
    let liveout = bitvec::new(nvars)
    let livedefer = bitvec::new(nvars)
    if lv.fn.has_defer() {
        for (i, n) in lv.vars {
            if n.class == ir::PPARAMOUT {
                if n.is_output_param_heap_addr() {
                    base::fatalf("variable %v both output param and heap output param", n)
                }
                if n.heapaddr != nil {
                    continue
                }
                livedefer.set(i as int32)
            }
            if n.is_output_param_heap_addr() {
                n.set_needzero(true)
                livedefer.set(i as int32)
            }
            if n.open_defer_slot() {
                livedefer.set(i as int32)
                if not n.needzero() {
                    base::fatalf("all pointer-containing defer arg slots should have Needzero set")
                }
            }
        }
    }
    if lv.f.entry != lv.f.blocks[0] {
        lv.f.fatalf("entry block must be first")
    }
    {
        let live = bitvec::new(nvars)
        lv.livevars = lv.livevars.appending(live)
    }
    for b in lv.f.blocks {
        let be = lv.block_effects(b)
        for v in b.values {
            if not lv.has_stack_map(v) {
                continue
            }
            let live = bitvec::new(nvars)
            lv.livevars = lv.livevars.appending(live)
        }
        let mutable index = (lv.livevars.length() - 1) as int32
        liveout.copy(be.liveout)
        {
            let mutable i = b.values.length() - 1
            while i >= 0 {
                let v = b.values[i]
                if lv.has_stack_map(v) {
                    let live = &lv.livevars[index]
                    live.or(*live, liveout)
                    live.or(*live, livedefer)
                    index -= 1
                }
                let (pos, e) = lv.value_effects(v)
                if e & VARKILL != 0 {
                    liveout.unset(pos)
                }
                if e & UEVAR != 0 {
                    liveout.set(pos)
                }
                i -= 1
            }
        }
        if b == lv.f.entry {
            if index != 0 {
                base::fatalf("bad index for entry point: %v", index)
            }
            for (i, n) in lv.vars {
                if not liveout.get(i as int32) {
                    continue
                }
                if n.class == ir::PPARAM {
                    continue
                }
                base::fatalf_at(n.mini_expr.mini_node.pos(), "bad live variable at entry of %v: %L", lv.fn.nname, n)
            }
            let live = &lv.livevars[index]
            live.or(*live, liveout)
        }
        if lv.do_clobber {
            lv.clobber(b)
        }
        lv.compact(b)
    }
    if lv.fn.open_coded_defer_disallowed() {
        lv.liveness_map.defer_return = objw::STACK_MAP_DONT_CARE
    } else {
        let (idx, _) = lv.stack_map_set.add(livedefer)
        lv.liveness_map.defer_return = idx as objw::StackMapIndex
    }
    lv.stack_maps = lv.stack_map_set.extract_unique()
    lv.stack_map_set = BvecSet {}
    for (j, n) in lv.vars {
        if n.class != ir::PPARAM and lv.stack_maps[0].get(j as int32) {
            lv.f.fatalf("%v %L recorded as live on entry", lv.fn.nname, n)
        }
    }
}

// Compact coalesces identical bitmaps from lv.livevars into the sets
// lv.stackMapSet.
// Compact clears lv.livevars.
// There are actually two lists of bitmaps, one list for the local variables and one
// list for the function arguments. Both lists are indexed by the same PCDATA
// index, so the corresponding pairs must be considered together when
// merging duplicates. The argument bitmaps change much less often during
// function execution than the local variable bitmaps, so it is possible that
// we could introduce a separate PCDATA index for arguments vs locals and
// then compact the set of argument bitmaps separately from the set of
// local variable bitmaps. As of 2014-04-02, doing this to the godoc binary
// is actually a net loss: we save about 50k of argument bitmaps but the new
// PCDATA tables cost about 100k. So for now we keep using a single index for
// both bitmap lists.
function (mutable lv: &Liveness).compact(b: &ssa::Block) {
    let mutable pos = 0
    if b == lv.f.entry {
        lv.stack_map_set.add(lv.livevars[0])
        pos += 1
    }
    for v in b.values {
        if lv.has_stack_map(v) {
            let (idx, _) = lv.stack_map_set.add(lv.livevars[pos])
            pos += 1
            lv.liveness_map.set(v, idx as objw::StackMapIndex)
        }
        if lv.all_unsafe or (v.op != ssa::OP_CLOBBER and lv.unsafe_points.get(v.id as int32)) {
            lv.liveness_map.set_unsafe_val(v)
        }
    }
    if lv.all_unsafe or lv.unsafe_blocks.get(b.id as int32) {
        lv.liveness_map.set_unsafe_block(b)
    }
    lv.livevars = lv.livevars[..<0]
}

function (mutable lv: &Liveness).enable_clobber() {
    if not base::flag.clobber_dead {
        return
    }
    if lv.fn.pragma & ir::CGO_UNSAFE_ARGS != 0 {
        return
    }
    if lv.vars.length() > 10000 or lv.f.blocks.length() > 10000 {
        return
    }
    if lv.f.name == "forkAndExecInChild" {
        return
    }
    if lv.f.name == "wbBufFlush" or ((lv.f.name == "callReflect" or lv.f.name == "callMethod") and lv.fn.abi_wrapper()) {
        lv.no_clobber_args = true
    }
    {
        let h = os::getenv("GOCLOBBERDEADHASH")
        if h != "" {
            let mutable hstr = ""
            for b in hash::sum32(lv.f.name as [byte]) {
                hstr += fmt::sprintf("%08b", b)
            }
            if not strings::has_suffix(hstr, h) {
                return
            }
            fmt::printf("\t\t\tCLOBBERDEAD %s\n", lv.f.name)
        }
    }
    lv.do_clobber = true
}

// Inserts code to clobber pointer slots in all the dead variables (locals and args)
// at every synchronous safepoint in b.
function (mutable lv: &Liveness).clobber(mutable b: &ssa::Block) {
    let mutable old_sched = ([&ssa::Value])::with_length(0).extend(b.values)
    b.values = b.values[..<0]
    let mutable idx = 0
    if b == lv.f.entry {
        while old_sched.length() > 0 and old_sched[0].args.length() == 0 {
            b.values = b.values.appending(old_sched[0])
            old_sched = old_sched[1..]
        }
        clobber(lv, b, lv.livevars[0])
        idx += 1
    }
    for v in old_sched {
        if not lv.has_stack_map(v) {
            b.values = b.values.appending(v)
            continue
        }
        clobber(lv, b, lv.livevars[idx])
        b.values = b.values.appending(v)
        idx += 1
    }
}

// clobber generates code to clobber pointer slots in all dead variables
// (those not marked in live). Clobbering instructions are added to the end
// of b.Values.
function clobber(lv: &Liveness, b: &ssa::Block, live: bitvec::BitVec) {
    for (i, n) in lv.vars {
        if not live.get(i as int32) and not n.addrtaken() and not n.open_defer_slot() and not n.is_output_param_heap_addr() {
            if lv.no_clobber_args and n.class == ir::PPARAM {
                continue
            }
            clobber_var(b, n)
        }
    }
}

// clobber_var generates code to trash the pointers in v.
// Clobbering instructions are added to the end of b.Values.
function clobber_var(b: &ssa::Block, mutable v: &ir::Name) {
    clobber_walk(b, v, 0, v.mini_expr.type())
}

// b = block to which we append instructions
// v = variable
// offset = offset of (sub-portion of) variable to clobber (in bytes)
// t = type of sub-portion of v.
function clobber_walk(b: &ssa::Block, v: &ir::Name, offset: int64, mutable t: &types::Type) {
    if not t.has_pointers() {
        return
    }
    when t.kind() is {
        types::TPTR | types::TUNSAFEPTR | types::TFUNC | types::TCHAN | types::TMAP => {
            clobber_ptr(b, v, offset)
        }
        types::TSTRING => {
            clobber_ptr(b, v, offset)
        }
        types::TINTER => {
            clobber_ptr(b, v, offset)
            clobber_ptr(b, v, offset + (types::ptr_size as int64))
        }
        types::TSLICE => {
            clobber_ptr(b, v, offset)
        }
        types::TARRAY => {
            {
                let mutable i = 0 as int64
                while i < t.num_elem() {
                    clobber_walk(b, v, offset + i * t.elem().size(), t.elem())
                    i += 1
                }
            }
        }
        types::TSTRUCT => {
            for t1 in t.fields() {
                clobber_walk(b, v, offset + t1.offset, t1.type)
            }
        }
        _ => {
            base::fatalf("clobberWalk: unexpected type, %v", t)
        }
    }
}

// clobber_ptr generates a clobber of the pointer at offset offset in v.
// The clobber instruction is added at the end of b.
function clobber_ptr(mutable b: &ssa::Block, v: &ir::Name, offset: int64) {
    b.new_value0_ia(src::no_x_pos, ssa::OP_CLOBBER, types::type_void, offset, v)
}

function (mutable lv: &Liveness).showlive(v: &ssa::Value, live: bitvec::BitVec) {
    if base::flag.live == 0 or ir::func_name(lv.fn) == "init" or strings::has_prefix(ir::func_name(lv.fn), ".") {
        return
    }
    if lv.fn.wrapper() or lv.fn.dupok() {
        return
    }
    if not (v == nil or v.op.is_call()) {
        return
    }
    if live.is_empty() {
        return
    }
    let (pos, s) = lv.format_inner(v, live)
    base::warnf_at(pos, "%s", s)
}

export function (mutable lv: &Liveness).format(v: &ssa::Value) -> string {
    if v == nil {
        let (_, s) = lv.format_inner(nil, lv.stack_maps[0])
        return s
    }
    {
        let idx = lv.liveness_map.get(v)
        if idx.stack_map_valid() {
            let (_, s) = lv.format_inner(v, lv.stack_maps[idx])
            return s
        }
    }
    return ""
}

function (mutable lv: &Liveness).format_inner(v: &ssa::Value, live: bitvec::BitVec) -> (src::XPos, string) {
    let mutable pos = lv.fn.nname.mini_expr.mini_node.pos()
    if v != nil {
        pos = v.pos
    }
    let mutable s = "live at "
    if v == nil {
        s += fmt::sprintf("entry to %s:", ir::func_name(lv.fn))
    } else {
        {
            let (sym, ok) = try_as<&ssa::AuxCall>(v.aux)
            if ok and sym.fn != nil {
                let mutable fn = sym.fn.name
                {
                    let pos = strings::index(fn, ".")
                    if pos >= 0 {
                        fn = fn[pos + 1..]
                    }
                }
                s += fmt::sprintf("call to %s:", fn)
            } else {
                s += "indirect call:"
            }
        }
    }
    let mutable names: [string] = nil
    for (j, n) in lv.vars {
        if live.get(j as int32) {
            names = names.appending(n.sym().name)
        }
    }
    sort::strings(names)
    for v in names {
        s += " " + v
    }
    return (pos, s)
}

function (lv: &Liveness).printbvec(printed: boolean, name: string, live: bitvec::BitVec) -> boolean {
    if live.is_empty() {
        return printed
    }
    if not printed {
        fmt::printf("\t")
    } else {
        fmt::printf(" ")
    }
    fmt::printf("%s=", name)
    let mutable comma = ""
    for (i, n) in lv.vars {
        if not live.get(i as int32) {
            continue
        }
        fmt::printf("%s%s", comma, n.sym().name)
        comma = ","
    }
    return true
}

// Liveness.printeffect is like printbvec, but for valueEffects.
function (mutable lv: &Liveness).printeffect(printed: boolean, name: string, pos: int32, x: boolean) -> boolean {
    if not x {
        return printed
    }
    if not printed {
        fmt::printf("\t")
    } else {
        fmt::printf(" ")
    }
    fmt::printf("%s=", name)
    if x {
        fmt::printf("%s", lv.vars[pos].sym().name)
    }
    return true
}

// Prints the computed liveness information and inputs, for debugging.
// This format synthesizes the information used during the multiple passes
// into a single presentation.
function (mutable lv: &Liveness).print_debug() {
    fmt::printf("liveness: %s\n", ir::func_name(lv.fn))
    for (i, b) in lv.f.blocks {
        if i > 0 {
            fmt::printf("\n")
        }
        fmt::printf("bb#%d pred=", b.id)
        for (j, pred) in b.preds {
            if j > 0 {
                fmt::printf(",")
            }
            fmt::printf("%d", pred.block().id)
        }
        fmt::printf(" succ=")
        for (j, succ) in b.succs {
            if j > 0 {
                fmt::printf(",")
            }
            fmt::printf("%d", succ.block().id)
        }
        fmt::printf("\n")
        let be = lv.block_effects(b)
        let mutable printed = false
        printed = lv.printbvec(printed, "uevar", be.uevar)
        printed = lv.printbvec(printed, "livein", be.livein)
        if printed {
            fmt::printf("\n")
        }
        if b == lv.f.entry {
            let live = lv.stack_maps[0]
            fmt::printf("(%s) function entry\n", base::fmt_pos(lv.fn.nname.mini_expr.mini_node.pos()))
            fmt::printf("\tlive=")
            printed = false
            for (j, n) in lv.vars {
                if not live.get(j as int32) {
                    continue
                }
                if printed {
                    fmt::printf(",")
                }
                fmt::printf("%v", n)
                printed = true
            }
            fmt::printf("\n")
        }
        for v in b.values {
            fmt::printf("(%s) %v\n", base::fmt_pos(v.pos), v.long_string())
            let pcdata = lv.liveness_map.get(v)
            let (pos, effect) = lv.value_effects(v)
            printed = false
            printed = lv.printeffect(printed, "uevar", pos, effect & UEVAR != 0)
            printed = lv.printeffect(printed, "varkill", pos, effect & VARKILL != 0)
            if printed {
                fmt::printf("\n")
            }
            if pcdata.stack_map_valid() {
                fmt::printf("\tlive=")
                printed = false
                if pcdata.stack_map_valid() {
                    let live = lv.stack_maps[pcdata]
                    for (j, n) in lv.vars {
                        if not live.get(j as int32) {
                            continue
                        }
                        if printed {
                            fmt::printf(",")
                        }
                        fmt::printf("%v", n)
                        printed = true
                    }
                }
                fmt::printf("\n")
            }
            if lv.liveness_map.get_unsafe(v) {
                fmt::printf("\tunsafe-point\n")
            }
        }
        if lv.liveness_map.get_unsafe_block(b) {
            fmt::printf("\tunsafe-block\n")
        }
        fmt::printf("end\n")
        printed = false
        printed = lv.printbvec(printed, "varkill", be.varkill)
        printed = lv.printbvec(printed, "liveout", be.liveout)
        if printed {
            fmt::printf("\n")
        }
    }
    fmt::printf("\n")
}

// Dumps a slice of bitmaps to a symbol as a sequence of uint32 values. The
// first word dumped is the total number of bitmaps. The second word is the
// length of the bitmaps. All bitmaps are assumed to be of equal length. The
// remaining bytes are the raw bitmaps.
function (mutable lv: &Liveness).emit() -> (&obj::LSym, &obj::LSym) {
    let mutable max_arg_node: &ir::Name = nil
    for n in lv.vars {
        when n.class is {
            ir::PPARAM | ir::PPARAMOUT => {
                if not n.is_output_param_in_registers() {
                    if max_arg_node == nil or n.frame_offset() > max_arg_node.frame_offset() {
                        max_arg_node = n
                    }
                }
            }
        }
    }
    let mutable max_args: int64 = 0
    if max_arg_node != nil {
        max_args = max_arg_node.frame_offset() + types::ptr_data_size(max_arg_node.mini_expr.type())
    }
    let max_locals = lv.stkptrsize
    let mutable args_sym_tmp = obj::LSym {}
    let mutable live_sym_tmp = obj::LSym {}
    let args = bitvec::new((max_args / (types::ptr_size as int64)) as int32)
    let mutable aoff = objw::uint32(&args_sym_tmp, 0, lv.stack_maps.length() as uint32)
    aoff = objw::uint32(&args_sym_tmp, aoff, args.n as uint32)
    let locals = bitvec::new((max_locals / (types::ptr_size as int64)) as int32)
    let mutable loff = objw::uint32(&live_sym_tmp, 0, lv.stack_maps.length() as uint32)
    loff = objw::uint32(&live_sym_tmp, loff, locals.n as uint32)
    check_stackmap_overflow(args, lv.stack_maps.length(), lv.fn.mini_node.pos())
    check_stackmap_overflow(locals, lv.stack_maps.length(), lv.fn.mini_node.pos())
    for live in lv.stack_maps {
        args.clear()
        locals.clear()
        lv.pointer_map(live, lv.vars, args, locals)
        aoff = objw::bit_vec(&args_sym_tmp, aoff, args)
        loff = objw::bit_vec(&live_sym_tmp, loff, locals)
    }
    return (base::ctxt.gc_locals_sym(args_sym_tmp.p), base::ctxt.gc_locals_sym(live_sym_tmp.p))
}

// Entry pointer for Compute analysis. Solves for the Compute of
// pointer variables in the function and emits a runtime data
// structure read by the garbage collector.
// Returns a map from GC safe points to their corresponding stack map index,
// and a map that contains all input parameters that may be partially live.
export function compute(curfn: &ir::Func, f: &ssa::Func, stkptrsize: int64, mutable pp: &objw::Progs, ret_liveness: boolean) -> (Map, {&ir::Name: boolean}, &Liveness) {
    let (vars, idx) = getvariables(curfn)
    let mutable lv = newliveness(curfn, f, vars, idx, stkptrsize)
    lv.prologue()
    lv.solve()
    lv.epilogue()
    if base::flag.live > 0 {
        lv.showlive(nil, lv.stack_maps[0])
        for b in f.blocks {
            for val in b.values {
                {
                    let idx = lv.liveness_map.get(val)
                    if idx.stack_map_valid() {
                        lv.showlive(val, lv.stack_maps[idx])
                    }
                }
            }
        }
    }
    if base::flag.live >= 2 {
        lv.print_debug()
    }
    {
        let mutable cache = assert_as<&LivenessFuncCache>(f.cache.liveness)
        if lv.be.capacity() < 2000 {
            lv.be.clear()
            cache.be = lv.be
        }
        if lv.liveness_map.vals.length() < 2000 {
            cache.liveness_map = lv.liveness_map
        }
    }
    let mutable ls = curfn.l_sym
    let mutable fninfo = ls.func()
    (fninfo.gc_args, fninfo.gc_locals) = lv.emit()
    let mutable p = pp.prog(obj::AFUNCDATA)
    p.from.set_const(rtabi::FUNCDATA_ARGS_POINTER_MAPS)
    p.to.type = obj::TYPE_MEM
    p.to.name = obj::NAME_EXTERN
    p.to.sym = fninfo.gc_args
    p = pp.prog(obj::AFUNCDATA)
    p.from.set_const(rtabi::FUNCDATA_LOCALS_POINTER_MAPS)
    p.to.type = obj::TYPE_MEM
    p.to.name = obj::NAME_EXTERN
    p.to.sym = fninfo.gc_locals
    {
        let x = lv.emit_stack_objects()
        if x != nil {
            let mutable p = pp.prog(obj::AFUNCDATA)
            p.from.set_const(rtabi::FUNCDATA_STACK_OBJECTS)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = x
        }
    }
    let mutable ret_lv = lv
    if not ret_liveness {
        ret_lv = nil
    }
    return (lv.liveness_map, lv.part_live_args, ret_lv)
}

function (mutable lv: &Liveness).emit_stack_objects() -> &obj::LSym {
    let mutable vars: [&ir::Name] = nil
    for n in lv.fn.dcl {
        if should_track(n) and n.addrtaken() and n.mini_expr.mini_node.esc() != ir::ESC_HEAP {
            vars = vars.appending(n)
        }
    }
    if vars.length() == 0 {
        return nil
    }
    slices::sort_func(vars, function(mutable a: &ir::Name, mutable b: &ir::Name) -> integer {
        return cmp::compare(a.frame_offset(), b.frame_offset())
    })
    let mutable x = base::ctxt.lookup(lv.fn.l_sym.name + ".stkobj")
    x.attribute.set(obj::ATTR_CONTENT_ADDRESSABLE, true)
    x.align = types::ptr_size as int16
    lv.fn.l_sym.func().stack_objects = x
    let mutable off = 0
    off = objw::uintptr(x, off, vars.length() as uint64)
    for v in vars {
        let frame_offset = v.frame_offset()
        if frame_offset != frame_offset as int32 as int64 {
            base::fatalf("frame offset too big: %v %d", v, frame_offset)
        }
        off = objw::uint32(x, off, frame_offset as uint32)
        let mutable t = v.mini_expr.type()
        let sz = t.size()
        if sz != sz as int32 as int64 {
            base::fatalf("stack object too big: %v of type %v, size %d", v, t, sz)
        }
        let (lsym, ptr_bytes) = reflectdata::gc_sym(t, false)
        off = objw::uint32(x, off, sz as uint32)
        off = objw::uint32(x, off, ptr_bytes as uint32)
        off = objw::sym_ptr_off(x, off, lsym)
    }
    if base::flag.live != 0 {
        for v in vars {
            base::warnf_at(v.mini_expr.mini_node.pos(), "stack object %v %v", v, v.mini_expr.type())
        }
    }
    return x
}

// isfat reports whether a variable of type t needs multiple assignments to initialize.
// For example:
// type T struct { x, y int }
// x := T{x: 0, y: 1}
// Then we need:
// var t T
// t.x = 0
// t.y = 1
// to fully initialize t.
function isfat(mutable t: &types::Type) -> boolean {
    if t != nil {
        when t.kind() is {
            types::TSLICE | types::TSTRING | types::TINTER => {
                return true
            }
            types::TARRAY => {
                if t.num_elem() == 1 {
                    return isfat(t.elem())
                }
                return true
            }
            types::TSTRUCT => {
                if t.is_simd() {
                    return false
                }
                if t.num_fields() == 1 {
                    return isfat(t.field(0).type)
                }
                return true
            }
        }
    }
    return false
}

// write_func_map writes the pointer bitmaps for bodyless function fn's
// inputs and outputs as the value of symbol <fn>.args_stackmap.
// If fn has outputs, two bitmaps are written, otherwise just one.
export function write_func_map(mutable fn: &ir::Func, mutable abi_info: &abi::ABIParamResultInfo) {
    if ir::func_name(fn) == "_" {
        return
    }
    let nptr = (abi_info.arg_width() / (types::ptr_size as int64)) as integer
    let bv = bitvec::new(nptr as int32)
    for p in abi_info.in_params() {
        typebits::set_no_check(p.type, p.frame_offset(abi_info), bv)
    }
    let mutable nbitmap = 1
    if fn.type().num_results() > 0 {
        nbitmap = 2
    }
    check_stackmap_overflow(bv, nbitmap, fn.mini_node.pos())
    let mutable lsym = base::ctxt.lookup(fn.l_sym.name + ".args_stackmap")
    lsym.attribute.set(obj::ATTR_LINKNAME, true)
    let mutable off = objw::uint32(lsym, 0, nbitmap as uint32)
    off = objw::uint32(lsym, off, bv.n as uint32)
    off = objw::bit_vec(lsym, off, bv)
    if fn.type().num_results() > 0 {
        for p in abi_info.out_params() {
            if p.registers.length() == 0 {
                typebits::set_no_check(p.type, p.frame_offset(abi_info), bv)
            }
        }
        off = objw::bit_vec(lsym, off, bv)
    }
    objw::global(lsym, off as int32, obj::RODATA | obj::LOCAL)
}

// check_stackmap_overflow checks for potential overflow in runtime stackmap reading.
// Runtime computes: n * ((nbit+7)/8) using int32 arithmetic.
// See runtime.stackmapdata implementation.
function check_stackmap_overflow(bv: bitvec::BitVec, count: integer, pos: src::XPos) {
    if bv.n <= 0 or count <= 0 {
        return
    }
    let bytes_per_bit_vec = ((bv.n as int64) + 7) >> 3
    let total_bytes = bytes_per_bit_vec * (count as int64)
    if total_bytes > math::MAX_INT32 {
        base::fatalf_at(pos, "liveness stackmaps are too large: nbit=%d count=%d totalBytes=%d exceeds MaxInt32", bv.n, count, total_bytes)
    }
}
