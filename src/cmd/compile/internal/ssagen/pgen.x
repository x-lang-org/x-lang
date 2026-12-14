// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssagen/pgen.go
module ssagen

import fmt
import internal.buildcfg
import os
import slices
import sort
import strings
import sync
import cmd.compile.internal.base
import cmd.compile.internal.inline
import cmd.compile.internal.ir
import cmd.compile.internal.liveness
import cmd.compile.internal.objw
import cmd.compile.internal.pgoir
import cmd.compile.internal.ssa
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src

// cmpstackvarlt reports whether the stack variable a sorts before b.
function cmpstackvarlt(mutable a: &ir::Name, mutable b: &ir::Name, mutable mls: &liveness::MergeLocalsState) -> boolean {
    if need_alloc(a) != need_alloc(b) {
        return need_alloc(b)
    }
    if not need_alloc(a) {
        return a.frame_offset() < b.frame_offset()
    }
    if mls != nil {
        let a_follow = mls.subsumed(a)
        let b_follow = mls.subsumed(b)
        if a_follow != b_follow {
            return b_follow
        }
    }
    if a.used() != b.used() {
        return a.used()
    }
    let mutable ap = a.mini_expr.type().has_pointers()
    let mutable bp = b.mini_expr.type().has_pointers()
    if ap != bp {
        return ap
    }
    ap = a.needzero()
    bp = b.needzero()
    if ap != bp {
        return ap
    }
    if a.mini_expr.type().alignment() != b.mini_expr.type().alignment() {
        return a.mini_expr.type().alignment() > b.mini_expr.type().alignment()
    }
    if a.open_defer_slot() != b.open_defer_slot() {
        return a.open_defer_slot()
    }
    if a.open_defer_slot() {
        return a.frame_offset() > b.frame_offset()
    }
    return a.sym().name < b.sym().name
}

// need_alloc reports whether n is within the current frame, for which we need to
// allocate space. In particular, it excludes arguments and results, which are in
// the callers frame.
function need_alloc(mutable n: &ir::Name) -> boolean {
    if n.mini_expr.mini_node.op() != ir::ONAME {
        base::fatalf_at(n.mini_expr.mini_node.pos(), "%v has unexpected Op %v", n, n.mini_expr.mini_node.op())
    }
    when n.class is {
        ir::PAUTO => {
            return true
        }
        ir::PPARAM => {
            return false
        }
        ir::PPARAMOUT => {
            return n.is_output_param_in_registers()
        }
        _ => {
            base::fatalf_at(n.mini_expr.mini_node.pos(), "%v has unexpected Class %v", n, n.class)
            return false
        }
    }
}

export function (mutable s: &Ssafn).alloc_frame(f: &ssa::Func) {
    s.stksize = 0
    s.stkptrsize = 0
    s.stkalign = types::reg_size as int64
    let mutable fn = s.curfn
    for ln in fn.dcl {
        if ln.open_defer_slot() {
            continue
        }
        if need_alloc(ln) {
            ln.set_used(false)
        }
    }
    for l in f.reg_alloc {
        {
            let (mutable ls, ok) = try_as<ssa::LocalSlot>(l)
            if ok {
                ls.n.set_used(true)
            }
        }
    }
    for b in f.blocks {
        for v in b.values {
            {
                let (mutable n, ok) = try_as<&ir::Name>(v.aux)
                if ok {
                    when n.class is {
                        ir::PPARAMOUT => {
                            if n.is_output_param_in_registers() and v.op == ssa::OP_VAR_DEF {
                                continue
                            }
                            {
                                n.set_used(true)
                            }
                        }
                        ir::PPARAM | ir::PAUTO => {
                            n.set_used(true)
                        }
                    }
                }
            }
        }
    }
    let mutable mls: &liveness::MergeLocalsState = nil
    let mutable leaders: {&ir::Name: int64} = nil
    if base::debug.merge_locals != 0 {
        mls = liveness::merge_locals(fn, f)
        if base::debug.merge_locals_trace > 0 and mls != nil {
            let (saved_np, saved_p) = mls.est_savings()
            fmt::fprintf(os::stderr, "%s: %d bytes of stack space saved via stack slot merging (%d nonpointer %d pointer)\n", ir::func_name(fn), saved_np + saved_p, saved_np, saved_p)
            if base::debug.merge_locals_trace > 1 {
                fmt::fprintf(os::stderr, "=-= merge locals state for %v:\n%v", fn, mls)
            }
        }
        leaders = ({&ir::Name: int64})::new()
    }
    sort::slice_stable(fn.dcl, function(i: integer, j: integer) -> boolean {
        return cmpstackvarlt(fn.dcl[i], fn.dcl[j], mls)
    })
    if mls != nil {
        let mutable followers = []
        let mutable newdcl = ([&ir::Name])::with_capacity(fn.dcl.length())
        {
            let mutable i = 0
            while i < fn.dcl.length() {
                let n = fn.dcl[i]
                if mls.subsumed(n) {
                    i += 1
                    continue
                }
                newdcl = newdcl.appending(n)
                if mls.is_leader(n) {
                    followers = mls.followers(n, followers)
                    newdcl = newdcl.extend(followers)
                }
                i += 1
            }
        }
        fn.dcl = newdcl
    }
    if base::debug.merge_locals_trace > 1 and mls != nil {
        fmt::fprintf(os::stderr, "=-= sorted DCL for %v:\n", fn)
        for (i, v) in fn.dcl {
            if not ssa::is_merge_candidate(v) {
                continue
            }
            fmt::fprintf(os::stderr, " %d: %q isleader=%v subsumed=%v used=%v sz=%d align=%d t=%s\n", i, v.sym().name, mls.is_leader(v), mls.subsumed(v), v.used(), v.mini_expr.type().size(), v.mini_expr.type().alignment(), v.mini_expr.type().string())
        }
    }
    let mutable last_has_ptr = false
    for (i, n) in fn.dcl {
        if n.mini_expr.mini_node.op() != ir::ONAME or (n.class != ir::PAUTO and not (n.class == ir::PPARAMOUT and n.is_output_param_in_registers())) {
            continue
        }
        if mls != nil and mls.subsumed(n) {
            continue
        }
        if not n.used() {
            (assert_as<&ssa::FuncDebug>(fn.debug_info)).opt_dcl = fn.dcl[i..]
            fn.dcl = fn.dcl[..<i]
            break
        }
        types::calc_size(n.mini_expr.type())
        let mutable w = n.mini_expr.type().size()
        if w >= types::max_width or w < 0 {
            base::fatalf("bad width")
        }
        if w == 0 and last_has_ptr {
            w = 1
        }
        s.stksize += w
        s.stksize = types::round_up(s.stksize, n.mini_expr.type().alignment())
        if n.mini_expr.type().alignment() > types::reg_size as int64 {
            s.stkalign = n.mini_expr.type().alignment()
        }
        if n.mini_expr.type().has_pointers() {
            s.stkptrsize = s.stksize
            last_has_ptr = true
        } else {
            last_has_ptr = false
        }
        n.set_frame_offset(-s.stksize)
        if mls != nil and mls.is_leader(n) {
            leaders[n] = -s.stksize
        }
    }
    if mls != nil {
        {
            let mutable i = 0
            while i < fn.dcl.length() {
                let mutable n = fn.dcl[i]
                if not mls.subsumed(n) {
                    i += 1
                    continue
                }
                let leader = mls.leader(n)
                let (off, ok) = leaders[leader]
                if not ok {
                    panic("internal error missing leader")
                }
                n.set_frame_offset(off)
                i += 1
            }
        }
        if base::debug.merge_locals_trace > 1 {
            fmt::fprintf(os::stderr, "=-= stack layout for %v:\n", fn)
            for (i, v) in fn.dcl {
                if v.mini_expr.mini_node.op() != ir::ONAME or (v.class != ir::PAUTO and not (v.class == ir::PPARAMOUT and v.is_output_param_in_registers())) {
                    continue
                }
                fmt::fprintf(os::stderr, " %d: %q frameoff %d isleader=%v subsumed=%v sz=%d align=%d t=%s\n", i, v.sym().name, v.frame_offset(), mls.is_leader(v), mls.subsumed(v), v.mini_expr.type().size(), v.mini_expr.type().alignment(), v.mini_expr.type().string())
            }
        }
    }
    s.stksize = types::round_up(s.stksize, s.stkalign)
    s.stkptrsize = types::round_up(s.stkptrsize, s.stkalign)
}

const MAX_STACK_SIZE = 1 << 30

// compile builds an SSA backend function,
// uses it to generate a plist,
// and flushes that plist to machine code.
// worker indicates which of the backend workers is doing the processing.
export function compile(mutable fn: &ir::Func, worker: integer, profile: &pgoir::Profile) {
    let mutable f = buildssa(fn, worker, inline::is_pgo_hot_func(fn, profile) or inline::has_pgo_hot_inline(fn))
    if (assert_as<&Ssafn>(f.frontend())).stksize >= MAX_STACK_SIZE or f.own_aux.arg_width() >= MAX_STACK_SIZE {
        large_stack_frames_mu.lock()
        large_stack_frames = large_stack_frames.appending(LargeStack { locals: (assert_as<&Ssafn>(f.frontend())).stksize, args: f.own_aux.arg_width(), pos: fn.mini_node.pos() })
        large_stack_frames_mu.unlock()
        return
    }
    let mutable pp = objw::new_progs(fn, worker)
    defer pp.free()
    genssa(f, pp)
    if pp.text.to.offset >= MAX_STACK_SIZE {
        large_stack_frames_mu.lock()
        let locals = (assert_as<&Ssafn>(f.frontend())).stksize
        large_stack_frames = large_stack_frames.appending(LargeStack { locals: locals, args: f.own_aux.arg_width(), callee: pp.text.to.offset - locals, pos: fn.mini_node.pos() })
        large_stack_frames_mu.unlock()
        return
    }
    pp.flush()
    if fn.is_package_init() and base::debug.wrap_global_map_ctl != 1 {
        weaken_global_map_init_relocs(fn)
    }
    fieldtrack(pp.text.from.sym, fn.field_track)
}

// global_map_init_lsyms records the LSym of each map.init.NNN outlined
// map initializer function created by the compiler.
let mutable global_map_init_lsyms: {&obj::LSym: struct {}} = nil

// register_map_init_lsym records "s" in the set of outlined map initializer
// functions.
export function register_map_init_lsym(s: &obj::LSym) {
    if global_map_init_lsyms == nil {
        global_map_init_lsyms = ({&obj::LSym: struct {}})::new()
    }
    global_map_init_lsyms[s] = struct {}
}

// weaken_global_map_init_relocs walks through all of the relocations on a
// given a package init function "fn" and looks for relocs that target
// outlined global map initializer functions; if it finds any such
// relocs, it flags them as R_WEAK.
function weaken_global_map_init_relocs(mutable fn: &ir::Func) {
    if global_map_init_lsyms == nil {
        return
    }
    for i in 0..<fn.l_sym.r.length() {
        let tgt = fn.l_sym.r[i].sym
        if tgt == nil {
            continue
        }
        {
            let (_, ok) = global_map_init_lsyms[tgt]
            if not ok {
                continue
            }
        }
        if base::debug.wrap_global_map_dbg > 1 {
            fmt::fprintf(os::stderr, "=-= weakify fn %v reloc %d %+v\n", fn, i, fn.l_sym.r[i])
        }
        fn.l_sym.r[i].type |= objabi::R_WEAK
    }
}

// stack_offset returns the stack location of a LocalSlot relative to the
// stack pointer, suitable for use in a DWARF location entry. This has nothing
// to do with its offset in the user variable.
export function stack_offset(slot: ssa::LocalSlot) -> int32 {
    let mutable n = slot.n
    let mutable off: int64 = 0
    when n.class is {
        ir::PPARAM | ir::PPARAMOUT => {
            if not n.is_output_param_in_registers() {
                off = n.frame_offset() + base::ctxt.arch.arch.fixed_frame_size
                break
            }
            {
                off = n.frame_offset()
                if base::ctxt.arch.arch.fixed_frame_size == 0 {
                    off -= types::ptr_size as int64
                }
                if buildcfg::frame_pointer_enabled {
                    off -= types::ptr_size as int64
                }
            }
        }
        ir::PAUTO => {
            off = n.frame_offset()
            if base::ctxt.arch.arch.fixed_frame_size == 0 {
                off -= types::ptr_size as int64
            }
            if buildcfg::frame_pointer_enabled {
                off -= types::ptr_size as int64
            }
        }
    }
    return (off + slot.off) as int32
}

// fieldtrack adds R_USEFIELD relocations to fnsym to record any
// struct fields that it used.
function fieldtrack(mutable fnsym: &obj::LSym, tracked: {&obj::LSym: struct {}}) {
    if fnsym == nil {
        return
    }
    if not buildcfg::experiment.flags.field_track or tracked.length() == 0 {
        return
    }
    let mutable track_syms = ([&obj::LSym])::with_capacity(tracked.length())
    for sym in tracked.keys() {
        track_syms = track_syms.appending(sym)
    }
    slices::sort_func(track_syms, function(a: &obj::LSym, b: &obj::LSym) -> integer {
        return strings::compare(a.name, b.name)
    })
    for sym in track_syms {
        fnsym.add_rel(base::ctxt, obj::Reloc { type: objabi::R_USEFIELD, sym: sym })
    }
}

// LargeStack is info about a function whose stack frame is too large (rare).
struct LargeStack {
    locals: int64,
    args: int64,
    callee: int64,
    pos: src::XPos,
}

let mutable large_stack_frames_mu = sync::Mutex {}

let mutable large_stack_frames: [LargeStack] = nil

export function check_large_stacks() {
    sort::slice(large_stack_frames, function(i: integer, j: integer) -> boolean {
        return large_stack_frames[i].pos.before(large_stack_frames[j].pos)
    })
    for large in large_stack_frames {
        if large.callee != 0 {
            base::errorf_at(large.pos, 0, "stack frame too large (>1GB): %d MB locals + %d MB args + %d MB callee", large.locals >> 20, large.args >> 20, large.callee >> 20)
        } else {
            base::errorf_at(large.pos, 0, "stack frame too large (>1GB): %d MB locals + %d MB args", large.locals >> 20, large.args >> 20)
        }
    }
}
