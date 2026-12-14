// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/liveness/arg.go
module liveness

import fmt
import internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.bitvec
import cmd.compile.internal.ir
import cmd.compile.internal.objw
import cmd.compile.internal.ssa
import cmd.internal.obj

const ALL_LIVE_IDX = -1

// name and offset
struct NameOff {
    n: &ir::Name,
    off: int64,
}

export function (mutable a: NameOff).frame_offset() -> int64 {
    return a.n.frame_offset() + a.off
}

export function (a: NameOff).string() -> string {
    return fmt::sprintf("%v+%d", a.n, a.off)
}

struct BlockArgEffects {
    livein: bitvec::BitVec,
    liveout: bitvec::BitVec,
}

struct ArgLiveness {
    fn: &ir::Func,
    f: &ssa::Func,
    args: [NameOff],
    idx: {NameOff: int32},
    be: [BlockArgEffects],
    bvset: BvecSet,
    block_idx: {ssa::ID: integer},
    value_idx: {ssa::ID: integer},
}

// arg_liveness computes the liveness information of register argument spill slots.
// An argument's spill slot is "live" if we know it contains a meaningful value,
// that is, we have stored the register value to it.
// Returns the liveness map indices at each Block entry and at each Value (where
// it changes).
export function arg_liveness(mutable fn: &ir::Func, mutable f: &ssa::Func, mutable pp: &objw::Progs) -> ({ssa::ID: integer}, {ssa::ID: integer}) {
    let block_idx: {ssa::ID: integer} = nil
    let value_idx: {ssa::ID: integer} = nil
    if f.own_aux.abi_info().in_registers_used() == 0 or base::flag.n != 0 {
        return (nil, nil)
    }
    let mutable lv = &ArgLiveness {
        fn: fn,
        f: f,
        idx: ({NameOff: int32})::new(),
        be: ([BlockArgEffects])::with_length(f.num_blocks()),
        block_idx: ({ssa::ID: integer})::new(),
        value_idx: ({ssa::ID: integer})::new(),
    }
    for a in f.own_aux.abi_info().in_params() {
        let mutable n = a.name
        if n == nil or a.registers.length() == 0 {
            continue
        }
        let (_, offs) = a.register_types_and_offsets()
        for off in offs {
            if n.frame_offset() + off > 0xff {
                continue
            }
            lv.args = lv.args.appending(NameOff { n: n, off: off })
        }
    }
    if lv.args.length() > 10 {
        lv.args = lv.args[..<10]
    }
    let always_live = function(mutable n: &ir::Name) -> boolean {
        return n.addrtaken() or not ssa::can_ssa(n.mini_expr.type())
    }
    while lv.args.length() > 0 and always_live(lv.args[0].n) {
        lv.args = lv.args[1..]
    }
    if lv.args.length() == 0 {
        return (block_idx, value_idx)
    }
    for (i, a) in lv.args {
        lv.idx[a] = i as int32
    }
    let nargs = lv.args.length() as int32
    let mutable bulk = bitvec::new_bulk(nargs, (f.blocks.length() * 2) as int32)
    for b in f.blocks {
        let mutable be = &lv.be[b.id]
        be.livein = bulk.next()
        be.liveout = bulk.next()
        be.livein.not()
        be.liveout.not()
    }
    let entrybe = &lv.be[f.entry.id]
    entrybe.livein.clear()
    for (i, a) in lv.args {
        if always_live(a.n) {
            entrybe.livein.set(i as int32)
        }
    }
    let po = f.postorder()
    {
        let mutable i = po.length() - 1
        while i >= 0 {
            let b = po[i]
            let be = &lv.be[b.id]
            for pred in b.preds {
                let pb = pred.block()
                be.livein.and(be.livein, lv.be[pb.id].liveout)
            }
            be.liveout.copy(be.livein)
            for v in b.values {
                lv.value_effect(v, be.liveout)
            }
            i -= 1
        }
    }
    let mutable live = bitvec::new(nargs)
    let add_to_set = function(bv: bitvec::BitVec) -> (integer, boolean) {
        if bv.count() == nargs as integer {
            return (ALL_LIVE_IDX, false)
        }
        return lv.bvset.add(bv)
    }
    for b in lv.f.blocks {
        let be = &lv.be[b.id]
        (lv.block_idx[b.id], _) = add_to_set(be.livein)
        live.copy(be.livein)
        let mutable lastv: &ssa::Value = nil
        for (i, v) in b.values {
            if lv.value_effect(v, live) {
                lastv = v
            }
            if lastv != nil and (may_fault(v) or i == b.values.length() - 1) {
                let mutable added: boolean = false
                (lv.value_idx[lastv.id], added) = add_to_set(live)
                if added {
                    let t = live
                    live = bitvec::new(nargs)
                    live.copy(t)
                }
                lastv = nil
            }
        }
        if not live.eq(be.liveout) {
            panic("wrong arg liveness map at block end")
        }
    }
    let lsym = lv.emit()
    fn.l_sym.func().arg_live_info = lsym
    let mutable p = pp.prog(obj::AFUNCDATA)
    p.from.set_const(abi::FUNCDATA_ARG_LIVE_INFO)
    p.to.type = obj::TYPE_MEM
    p.to.name = obj::NAME_EXTERN
    p.to.sym = lsym
    return (lv.block_idx, lv.value_idx)
}

// ArgLiveness.value_effect applies the effect of v to live, return whether it is changed.
function (lv: &ArgLiveness).value_effect(v: &ssa::Value, live: bitvec::BitVec) -> boolean {
    if v.op != ssa::OP_STORE_REG {
        return false
    }
    let (n, off) = ssa::auto_var(v)
    if n.class != ir::PPARAM {
        return false
    }
    let (i, ok) = lv.idx[NameOff { n: n, off: off }]
    if not ok or live.get(i) {
        return false
    }
    live.set(i)
    return true
}

function may_fault(v: &ssa::Value) -> boolean {
    when v.op is {
        ssa::OP_LOAD_REG | ssa::OP_STORE_REG | ssa::OP_COPY | ssa::OP_PHI | ssa::OP_VAR_DEF | ssa::OP_VAR_LIVE | ssa::OP_KEEP_ALIVE | ssa::OP_SELECT0 | ssa::OP_SELECT1 | ssa::OP_SELECT_N | ssa::OP_MAKE_RESULT | ssa::OP_CONVERT | ssa::OP_INL_MARK | ssa::OP_GET_G => {
            return false
        }
    }
    if v.args.length() == 0 {
        return false
    }
    return true
}

function (mutable lv: &ArgLiveness).print() {
    fmt::println("argument liveness:", lv.f.name)
    let live = bitvec::new(lv.args.length() as int32)
    for b in lv.f.blocks {
        let be = &lv.be[b.id]
        fmt::printf("%v: live in: ", b)
        lv.print_liveness_vec(be.livein)
        {
            let (idx, ok) = lv.block_idx[b.id]
            if ok {
                fmt::printf("   #%d", idx)
            }
        }
        fmt::println()
        for v in b.values {
            if lv.value_effect(v, live) {
                fmt::printf("  %v: ", v)
                lv.print_liveness_vec(live)
                {
                    let (idx, ok) = lv.value_idx[v.id]
                    if ok {
                        fmt::printf("   #%d", idx)
                    }
                }
                fmt::println()
            }
        }
        fmt::printf("%v: live out: ", b)
        lv.print_liveness_vec(be.liveout)
        fmt::println()
    }
    fmt::println("liveness maps data:", lv.fn.l_sym.func().arg_live_info.p)
}

function (lv: &ArgLiveness).print_liveness_vec(bv: bitvec::BitVec) {
    for (i, a) in lv.args {
        if bv.get(i as int32) {
            fmt::printf("%v ", a)
        }
    }
}

function (mutable lv: &ArgLiveness).emit() -> &obj::LSym {
    let liveness_maps = lv.bvset.extract_unique()
    let mutable arg_offsets = ([uint8])::with_length(lv.args.length())
    for (i, a) in lv.args {
        let off = a.frame_offset()
        if off > 0xff {
            panic("offset too large")
        }
        arg_offsets[i] = off as uint8
    }
    let mutable idx2off = ([integer])::with_length(liveness_maps.length())
    let mutable lsym = base::ctxt.lookup(lv.fn.l_sym.name + ".argliveinfo")
    lsym.attribute.set(obj::ATTR_CONTENT_ADDRESSABLE, true)
    lsym.align = 1
    let mutable off = objw::uint8(lsym, 0, arg_offsets[0])
    for (idx, live) in liveness_maps {
        idx2off[idx] = off
        off = objw::bit_vec(lsym, off, live)
    }
    for (i, x) in lv.block_idx {
        if x != ALL_LIVE_IDX {
            lv.block_idx[i] = idx2off[x]
        }
    }
    for (i, x) in lv.value_idx {
        if x != ALL_LIVE_IDX {
            lv.value_idx[i] = idx2off[x]
        }
    }
    return lsym
}
