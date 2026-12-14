// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ppc64/ssa.go
module ppc64

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.objw
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.ppc64
import internal.abi
import internal.buildcfg
import math
import strings

// ssa_mark_moves marks any MOVXconst ops that need to avoid clobbering flags.
function ssa_mark_moves(s: &ssagen::State, b: &ssa::Block) {
}

// load_by_type returns the load instruction of the given type.
function load_by_type(mutable t: &types::Type) -> obj::As {
    if t.is_float() {
        when t.size() is {
            4 => {
                return ppc64::AFMOVS
            }
            8 => {
                return ppc64::AFMOVD
            }
        }
    } else {
        when t.size() is {
            1 => {
                if t.is_signed() {
                    return ppc64::AMOVB
                } else {
                    return ppc64::AMOVBZ
                }
            }
            2 => {
                if t.is_signed() {
                    return ppc64::AMOVH
                } else {
                    return ppc64::AMOVHZ
                }
            }
            4 => {
                if t.is_signed() {
                    return ppc64::AMOVW
                } else {
                    return ppc64::AMOVWZ
                }
            }
            8 => {
                return ppc64::AMOVD
            }
        }
    }
    panic("bad load type")
}

// store_by_type returns the store instruction of the given type.
function store_by_type(mutable t: &types::Type) -> obj::As {
    if t.is_float() {
        when t.size() is {
            4 => {
                return ppc64::AFMOVS
            }
            8 => {
                return ppc64::AFMOVD
            }
        }
    } else {
        when t.size() is {
            1 => {
                return ppc64::AMOVB
            }
            2 => {
                return ppc64::AMOVH
            }
            4 => {
                return ppc64::AMOVW
            }
            8 => {
                return ppc64::AMOVD
            }
        }
    }
    panic("bad store type")
}

function ssa_gen_value(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    when v.op is {
        ssa::OP_COPY => {
            let mutable t = v.type
            if t.is_memory() {
                return
            }
            let x = v.args[0].reg()
            let y = v.reg()
            if x != y {
                let rt = obj::TYPE_REG
                let mutable op = ppc64::AMOVD
                if t.is_float() {
                    op = ppc64::AFMOVD
                }
                let mutable p = s.prog(op)
                p.from.type = rt
                p.from.reg = x
                p.to.type = rt
                p.to.reg = y
            }
        }
        ssa::OP_PPC64_LOWERED_ATOMIC_AND8 | ssa::OP_PPC64_LOWERED_ATOMIC_AND32 | ssa::OP_PPC64_LOWERED_ATOMIC_OR8 | ssa::OP_PPC64_LOWERED_ATOMIC_OR32 => {
            let mutable ld = ppc64::ALBAR
            let mutable st = ppc64::ASTBCCC
            if v.op == ssa::OP_PPC64_LOWERED_ATOMIC_AND32 or v.op == ssa::OP_PPC64_LOWERED_ATOMIC_OR32 {
                ld = ppc64::ALWAR
                st = ppc64::ASTWCCC
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let mutable plwsync = s.prog(ppc64::ALWSYNC)
            plwsync.to.type = obj::TYPE_NONE
            let mutable p = s.prog(ld)
            p.from.type = obj::TYPE_MEM
            p.from.reg = r0
            p.to.type = obj::TYPE_REG
            p.to.reg = ppc64::REGTMP
            let mutable p1 = s.prog(v.op.asm())
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r1
            p1.to.type = obj::TYPE_REG
            p1.to.reg = ppc64::REGTMP
            let mutable p2 = s.prog(st)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = ppc64::REGTMP
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = r0
            p2.reg_to2 = ppc64::REGTMP
            let mutable p3 = s.prog(ppc64::ABNE)
            p3.to.type = obj::TYPE_BRANCH
            p3.to.set_target(p)
            s.prog(ppc64::ALWSYNC)
        }
        ssa::OP_PPC64_LOWERED_ATOMIC_ADD32 | ssa::OP_PPC64_LOWERED_ATOMIC_ADD64 => {
            let mutable ld = ppc64::ALDAR
            let mutable st = ppc64::ASTDCCC
            if v.op == ssa::OP_PPC64_LOWERED_ATOMIC_ADD32 {
                ld = ppc64::ALWAR
                st = ppc64::ASTWCCC
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg0()
            s.prog(ppc64::ALWSYNC)
            let mutable p = s.prog(ld)
            p.from.type = obj::TYPE_MEM
            p.from.reg = r0
            p.to.type = obj::TYPE_REG
            p.to.reg = out
            let mutable p1 = s.prog(ppc64::AADD)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r1
            p1.to.reg = out
            p1.to.type = obj::TYPE_REG
            let mutable p3 = s.prog(st)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = out
            p3.to.type = obj::TYPE_MEM
            p3.to.reg = r0
            let mutable p4 = s.prog(ppc64::ABNE)
            p4.to.type = obj::TYPE_BRANCH
            p4.to.set_target(p)
            if v.op == ssa::OP_PPC64_LOWERED_ATOMIC_ADD32 {
                let mutable p5 = s.prog(ppc64::AMOVWZ)
                p5.to.type = obj::TYPE_REG
                p5.to.reg = out
                p5.from.type = obj::TYPE_REG
                p5.from.reg = out
            }
            let mutable plwsync2 = s.prog(ppc64::ALWSYNC)
            plwsync2.to.type = obj::TYPE_NONE
        }
        ssa::OP_PPC64_LOWERED_ATOMIC_EXCHANGE8 | ssa::OP_PPC64_LOWERED_ATOMIC_EXCHANGE32 | ssa::OP_PPC64_LOWERED_ATOMIC_EXCHANGE64 => {
            let mutable ld = ppc64::ALDAR
            let mutable st = ppc64::ASTDCCC
            when v.op is {
                ssa::OP_PPC64_LOWERED_ATOMIC_EXCHANGE8 => {
                    ld = ppc64::ALBAR
                    st = ppc64::ASTBCCC
                }
                ssa::OP_PPC64_LOWERED_ATOMIC_EXCHANGE32 => {
                    ld = ppc64::ALWAR
                    st = ppc64::ASTWCCC
                }
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg0()
            let mutable plwsync = s.prog(ppc64::ALWSYNC)
            plwsync.to.type = obj::TYPE_NONE
            let mutable p = s.prog(ld)
            p.from.type = obj::TYPE_MEM
            p.from.reg = r0
            p.to.type = obj::TYPE_REG
            p.to.reg = out
            let mutable p1 = s.prog(st)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r1
            p1.to.type = obj::TYPE_MEM
            p1.to.reg = r0
            let mutable p2 = s.prog(ppc64::ABNE)
            p2.to.type = obj::TYPE_BRANCH
            p2.to.set_target(p)
            let mutable pisync = s.prog(ppc64::AISYNC)
            pisync.to.type = obj::TYPE_NONE
        }
        ssa::OP_PPC64_LOWERED_ATOMIC_LOAD8 | ssa::OP_PPC64_LOWERED_ATOMIC_LOAD32 | ssa::OP_PPC64_LOWERED_ATOMIC_LOAD64 | ssa::OP_PPC64_LOWERED_ATOMIC_LOAD_PTR => {
            let mutable ld = ppc64::AMOVD
            let mutable cmp = ppc64::ACMP
            when v.op is {
                ssa::OP_PPC64_LOWERED_ATOMIC_LOAD8 => {
                    ld = ppc64::AMOVBZ
                }
                ssa::OP_PPC64_LOWERED_ATOMIC_LOAD32 => {
                    ld = ppc64::AMOVWZ
                    cmp = ppc64::ACMPW
                }
            }
            let arg0 = v.args[0].reg()
            let out = v.reg0()
            if v.aux_int == 1 {
                let mutable psync = s.prog(ppc64::ASYNC)
                psync.to.type = obj::TYPE_NONE
            }
            let mutable p = s.prog(ld)
            p.from.type = obj::TYPE_MEM
            p.from.reg = arg0
            p.to.type = obj::TYPE_REG
            p.to.reg = out
            let mutable p1 = s.prog(cmp)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = out
            p1.to.type = obj::TYPE_REG
            p1.to.reg = out
            let mutable p2 = s.prog(ppc64::ABNE)
            p2.to.type = obj::TYPE_BRANCH
            let mutable pisync = s.prog(ppc64::AISYNC)
            pisync.to.type = obj::TYPE_NONE
            p2.to.set_target(pisync)
        }
        ssa::OP_PPC64_LOWERED_ATOMIC_STORE8 | ssa::OP_PPC64_LOWERED_ATOMIC_STORE32 | ssa::OP_PPC64_LOWERED_ATOMIC_STORE64 => {
            let mutable st = ppc64::AMOVD
            when v.op is {
                ssa::OP_PPC64_LOWERED_ATOMIC_STORE8 => {
                    st = ppc64::AMOVB
                }
                ssa::OP_PPC64_LOWERED_ATOMIC_STORE32 => {
                    st = ppc64::AMOVW
                }
            }
            let arg0 = v.args[0].reg()
            let arg1 = v.args[1].reg()
            let mutable sync_op = ppc64::ASYNC
            if v.aux_int == 0 {
                sync_op = ppc64::ALWSYNC
            }
            let mutable psync = s.prog(sync_op)
            psync.to.type = obj::TYPE_NONE
            let mutable p = s.prog(st)
            p.to.type = obj::TYPE_MEM
            p.to.reg = arg0
            p.from.type = obj::TYPE_REG
            p.from.reg = arg1
        }
        ssa::OP_PPC64_LOWERED_ATOMIC_CAS64 | ssa::OP_PPC64_LOWERED_ATOMIC_CAS32 => {
            let mutable ld = ppc64::ALDAR
            let mutable st = ppc64::ASTDCCC
            let mutable cmp = ppc64::ACMP
            if v.op == ssa::OP_PPC64_LOWERED_ATOMIC_CAS32 {
                ld = ppc64::ALWAR
                st = ppc64::ASTWCCC
                cmp = ppc64::ACMPW
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let r2 = v.args[2].reg()
            let out = v.reg0()
            let mutable p = s.prog(ppc64::AMOVD)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 0
            p.to.type = obj::TYPE_REG
            p.to.reg = out
            let mutable plwsync1 = s.prog(ppc64::ALWSYNC)
            plwsync1.to.type = obj::TYPE_NONE
            let mutable p0 = s.prog(ld)
            p0.from.type = obj::TYPE_MEM
            p0.from.reg = r0
            p0.to.type = obj::TYPE_REG
            p0.to.reg = ppc64::REGTMP
            if v.aux_int == 0 {
                p0.add_rest_source_const(0)
            }
            let mutable p1 = s.prog(cmp)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r1
            p1.to.reg = ppc64::REGTMP
            p1.to.type = obj::TYPE_REG
            let mutable p2 = s.prog(ppc64::ABNE)
            p2.to.type = obj::TYPE_BRANCH
            let mutable p3 = s.prog(st)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = r2
            p3.to.type = obj::TYPE_MEM
            p3.to.reg = r0
            let mutable p4 = s.prog(ppc64::ABNE)
            p4.to.type = obj::TYPE_BRANCH
            p4.to.set_target(p0)
            let mutable p5 = s.prog(ppc64::AMOVD)
            p5.from.type = obj::TYPE_CONST
            p5.from.offset = 1
            p5.to.type = obj::TYPE_REG
            p5.to.reg = out
            if v.aux_int != 0 {
                let mutable plwsync2 = s.prog(ppc64::ALWSYNC)
                plwsync2.to.type = obj::TYPE_NONE
                p2.to.set_target(plwsync2)
            } else {
                let p6 = s.prog(obj::ANOP)
                p2.to.set_target(p6)
            }
        }
        ssa::OP_PPC64_LOWERED_PUB_BARRIER => {
            s.prog(v.op.asm())
        }
        ssa::OP_PPC64_LOWERED_GET_CLOSURE_PTR => {
            ssagen::check_lowered_get_closure_ptr(v)
        }
        ssa::OP_PPC64_LOWERED_GET_CALLER_SP => {
            let mutable p = s.prog(ppc64::AMOVD)
            p.from.type = obj::TYPE_ADDR
            p.from.offset = -base::ctxt.arch.arch.fixed_frame_size
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_LOWERED_GET_CALLER_PC => {
            let mutable p = s.prog(obj::AGETCALLERPC)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_LOWERED_ROUND32_F | ssa::OP_PPC64_LOWERED_ROUND64_F => {
        }
        ssa::OP_LOAD_REG => {
            let load_op = load_by_type(v.type)
            let mutable p = s.prog(load_op)
            ssagen::addr_auto(&p.from, v.args[0])
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_STORE_REG => {
            let store_op = store_by_type(v.type)
            let mutable p = s.prog(store_op)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            ssagen::addr_auto(&p.to, v)
        }
        ssa::OP_ARG_INT_REG | ssa::OP_ARG_FLOAT_REG => {
            for a in v.block.func.reg_args {
                let addr = ssagen::spill_slot_addr(a, ppc64::REGSP, base::ctxt.arch.arch.fixed_frame_size)
                s.func_info().add_spill(obj::RegSpill { reg: a.reg, addr: addr, unspill: load_by_type(a.type), spill: store_by_type(a.type) })
            }
            v.block.func.reg_args = nil
            ssagen::check_arg_reg(v)
        }
        ssa::OP_PPC64_DIVD => {
            let r = v.reg()
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let mutable p = s.prog(ppc64::ACMP)
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.to.type = obj::TYPE_CONST
            p.to.offset = -1
            let mutable pbahead = s.prog(ppc64::ABEQ)
            pbahead.to.type = obj::TYPE_BRANCH
            p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.reg = r0
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            let mutable pbover = s.prog(obj::AJMP)
            pbover.to.type = obj::TYPE_BRANCH
            p = s.prog(ppc64::ANEG)
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            p.from.type = obj::TYPE_REG
            p.from.reg = r0
            pbahead.to.set_target(p)
            p = s.prog(obj::ANOP)
            pbover.to.set_target(p)
        }
        ssa::OP_PPC64_DIVW => {
            let r = v.reg()
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let mutable p = s.prog(ppc64::ACMPW)
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.to.type = obj::TYPE_CONST
            p.to.offset = -1
            let mutable pbahead = s.prog(ppc64::ABEQ)
            pbahead.to.type = obj::TYPE_BRANCH
            p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.reg = r0
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            let mutable pbover = s.prog(obj::AJMP)
            pbover.to.type = obj::TYPE_BRANCH
            p = s.prog(ppc64::ANEG)
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            p.from.type = obj::TYPE_REG
            p.from.reg = r0
            pbahead.to.set_target(p)
            p = s.prog(obj::ANOP)
            pbover.to.set_target(p)
        }
        ssa::OP_PPC64_CLRLSLWI => {
            let r = v.reg()
            let r1 = v.args[0].reg()
            let shifts = v.aux_int
            let mutable p = s.prog(v.op.asm())
            p.from = obj::Addr { type: obj::TYPE_CONST, offset: ssa::get_ppc64_shiftmb(shifts) }
            p.add_rest_source_const(ssa::get_ppc64_shiftsh(shifts))
            p.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_PPC64_CLRLSLDI => {
            let r = v.reg()
            let r1 = v.args[0].reg()
            let shifts = v.aux_int
            let mutable p = s.prog(v.op.asm())
            p.from = obj::Addr { type: obj::TYPE_CONST, offset: ssa::get_ppc64_shiftmb(shifts) }
            p.add_rest_source_const(ssa::get_ppc64_shiftsh(shifts))
            p.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_PPC64_ADD | ssa::OP_PPC64_FADD | ssa::OP_PPC64_FADDS | ssa::OP_PPC64_SUB | ssa::OP_PPC64_FSUB | ssa::OP_PPC64_FSUBS | ssa::OP_PPC64_MULLD | ssa::OP_PPC64_MULLW | ssa::OP_PPC64_DIVDU | ssa::OP_PPC64_DIVWU | ssa::OP_PPC64_SRAD | ssa::OP_PPC64_SRAW | ssa::OP_PPC64_SRD | ssa::OP_PPC64_SRW | ssa::OP_PPC64_SLD | ssa::OP_PPC64_SLW | ssa::OP_PPC64_ROTL | ssa::OP_PPC64_ROTLW | ssa::OP_PPC64_MULHD | ssa::OP_PPC64_MULHW | ssa::OP_PPC64_MULHDU | ssa::OP_PPC64_MULHWU | ssa::OP_PPC64_FMUL | ssa::OP_PPC64_FMULS | ssa::OP_PPC64_FDIV | ssa::OP_PPC64_FDIVS | ssa::OP_PPC64_FCPSGN | ssa::OP_PPC64_AND | ssa::OP_PPC64_OR | ssa::OP_PPC64_ANDN | ssa::OP_PPC64_ORN | ssa::OP_PPC64_NOR | ssa::OP_PPC64_XOR | ssa::OP_PPC64_EQV | ssa::OP_PPC64_MODUD | ssa::OP_PPC64_MODSD | ssa::OP_PPC64_MODUW | ssa::OP_PPC64_MODSW | ssa::OP_PPC64_XSMINJDP | ssa::OP_PPC64_XSMAXJDP => {
            let r = v.reg()
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r2
            p.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_PPC64_ADDCC | ssa::OP_PPC64_ANDCC | ssa::OP_PPC64_SUBCC | ssa::OP_PPC64_ORCC | ssa::OP_PPC64_XORCC | ssa::OP_PPC64_NORCC | ssa::OP_PPC64_ANDNCC | ssa::OP_PPC64_MULHDUCC => {
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r2
            p.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_PPC64_NEGCC | ssa::OP_PPC64_CNTLZDCC => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
        }
        ssa::OP_PPC64_ROT_LCONST | ssa::OP_PPC64_ROTL_WCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_RLWINM | ssa::OP_PPC64_RLWMI => {
            let (sh, mb, me, _) = ssa::decode_ppc64_rotate_mask(v.aux_int)
            let mutable p = s.prog(v.op.asm())
            p.to = obj::Addr { type: obj::TYPE_REG, reg: v.reg() }
            p.reg = v.args[0].reg()
            p.from = obj::Addr { type: obj::TYPE_CONST, offset: sh }
            p.add_rest_source_args([obj::Addr { type: obj::TYPE_CONST, offset: mb }, obj::Addr { type: obj::TYPE_CONST, offset: me }])
        }
        ssa::OP_PPC64_RLDICL | ssa::OP_PPC64_RLDICLCC | ssa::OP_PPC64_RLDICR => {
            let (sh, mb, me, _) = ssa::decode_ppc64_rotate_mask(v.aux_int)
            let mutable p = s.prog(v.op.asm())
            p.from = obj::Addr { type: obj::TYPE_CONST, offset: sh }
            when v.op is {
                ssa::OP_PPC64_RLDICL | ssa::OP_PPC64_RLDICLCC => {
                    p.add_rest_source_const(mb)
                }
                ssa::OP_PPC64_RLDICR => {
                    p.add_rest_source_const(me)
                }
            }
            p.reg = v.args[0].reg()
            p.to = obj::Addr { type: obj::TYPE_REG, reg: v.result_reg() }
        }
        ssa::OP_PPC64_RLWNM => {
            let (_, mb, me, _) = ssa::decode_ppc64_rotate_mask(v.aux_int)
            let mutable p = s.prog(v.op.asm())
            p.to = obj::Addr { type: obj::TYPE_REG, reg: v.reg() }
            p.reg = v.args[0].reg()
            p.from = obj::Addr { type: obj::TYPE_REG, reg: v.args[1].reg() }
            p.add_rest_source_args([obj::Addr { type: obj::TYPE_CONST, offset: mb }, obj::Addr { type: obj::TYPE_CONST, offset: me }])
        }
        ssa::OP_PPC64_MADDLD => {
            let r = v.reg()
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            let r3 = v.args[2].reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.reg = r2
            p.add_rest_source_reg(r3)
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_PPC64_FMADD | ssa::OP_PPC64_FMADDS | ssa::OP_PPC64_FMSUB | ssa::OP_PPC64_FMSUBS => {
            let r = v.reg()
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            let r3 = v.args[2].reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.reg = r3
            p.add_rest_source_reg(r2)
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_PPC64_NEG | ssa::OP_PPC64_FNEG | ssa::OP_PPC64_FSQRT | ssa::OP_PPC64_FSQRTS | ssa::OP_PPC64_FFLOOR | ssa::OP_PPC64_FTRUNC | ssa::OP_PPC64_FCEIL | ssa::OP_PPC64_FCTIDZ | ssa::OP_PPC64_FCTIWZ | ssa::OP_PPC64_FCFID | ssa::OP_PPC64_FCFIDS | ssa::OP_PPC64_FRSP | ssa::OP_PPC64_CNTLZD | ssa::OP_PPC64_CNTLZW | ssa::OP_PPC64_POPCNTD | ssa::OP_PPC64_POPCNTW | ssa::OP_PPC64_POPCNTB | ssa::OP_PPC64_MFVSRD | ssa::OP_PPC64_MTVSRD | ssa::OP_PPC64_FABS | ssa::OP_PPC64_FNABS | ssa::OP_PPC64_FROUND | ssa::OP_PPC64_CNTTZW | ssa::OP_PPC64_CNTTZD | ssa::OP_PPC64_BRH | ssa::OP_PPC64_BRW | ssa::OP_PPC64_BRD => {
            let r = v.reg()
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
        }
        ssa::OP_PPC64_AD_DCONST | ssa::OP_PPC64_O_RCONST | ssa::OP_PPC64_XO_RCONST | ssa::OP_PPC64_SRA_DCONST | ssa::OP_PPC64_SRA_WCONST | ssa::OP_PPC64_SR_DCONST | ssa::OP_PPC64_SR_WCONST | ssa::OP_PPC64_SL_DCONST | ssa::OP_PPC64_SL_WCONST | ssa::OP_PPC64_EXTSWS_LCONST | ssa::OP_PPC64_MULL_WCONST | ssa::OP_PPC64_MULL_DCONST | ssa::OP_PPC64_AN_DCONST => {
            let mutable p = s.prog(v.op.asm())
            p.reg = v.args[0].reg()
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_ADDC | ssa::OP_PPC64_ADDE | ssa::OP_PPC64_SUBC | ssa::OP_PPC64_SUBE => {
            let r = v.reg0()
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r2
            p.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_PPC64_ADDZE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_PPC64_ADDZ_EZERO | ssa::OP_PPC64_SUBZ_EZERO => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = ppc64::REG_R0
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_ADD_CCONST => {
            let mutable p = s.prog(v.op.asm())
            p.reg = v.args[0].reg()
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_PPC64_SUB_CCONST => {
            let mutable p = s.prog(v.op.asm())
            p.add_rest_source_const(v.aux_int)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_PPC64_SUBF_CCONST => {
            let mutable p = s.prog(v.op.asm())
            p.add_rest_source_const(v.aux_int)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_ADDC_CCONST | ssa::OP_PPC64_ANDC_CCONST => {
            let mutable p = s.prog(v.op.asm())
            p.reg = v.args[0].reg()
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_PPC64_MOV_DADDR => {
            when v.aux is {
                _ => {
                    v.fatalf("aux in MOVDaddr is of unknown type %T", v.aux)
                }
                nil => {
                    if v.aux_int != 0 or v.args[0].reg() != v.reg() {
                        let mutable p = s.prog(ppc64::AMOVD)
                        p.from.type = obj::TYPE_ADDR
                        p.from.reg = v.args[0].reg()
                        p.from.offset = v.aux_int
                        p.to.type = obj::TYPE_REG
                        p.to.reg = v.reg()
                    }
                }
                &obj::LSym | ir::Node => {
                    let mutable p = s.prog(ppc64::AMOVD)
                    p.from.type = obj::TYPE_ADDR
                    p.from.reg = v.args[0].reg()
                    p.to.type = obj::TYPE_REG
                    p.to.reg = v.reg()
                    ssagen::add_aux(&p.from, v)
                }
            }
        }
        ssa::OP_PPC64_MOV_DCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_FMOV_DCONST | ssa::OP_PPC64_FMOV_SCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_FCONST
            p.from.val = math::float64frombits(v.aux_int as uint64)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_FCMPU | ssa::OP_PPC64_CMP | ssa::OP_PPC64_CMPW | ssa::OP_PPC64_CMPU | ssa::OP_PPC64_CMPWU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.args[1].reg()
        }
        ssa::OP_PPC64_CM_PCONST | ssa::OP_PPC64_CMP_UCONST | ssa::OP_PPC64_CMP_WCONST | ssa::OP_PPC64_CMPW_UCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_CONST
            p.to.offset = v.aux_int
        }
        ssa::OP_PPC64_MOV_BREG | ssa::OP_PPC64_MOVB_ZREG | ssa::OP_PPC64_MOV_HREG | ssa::OP_PPC64_MOVH_ZREG | ssa::OP_PPC64_MOV_WREG | ssa::OP_PPC64_MOVW_ZREG => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.reg = v.reg()
            p.to.type = obj::TYPE_REG
        }
        ssa::OP_PPC64_MOV_DLOAD | ssa::OP_PPC64_MOV_WLOAD => {
            let mutable from_addr = obj::Addr { type: obj::TYPE_MEM, reg: v.args[0].reg() }
            ssagen::add_aux(&from_addr, v)
            let mutable gen_addr = false
            when from_addr.name is {
                obj::NAME_EXTERN | obj::NAME_STATIC => {
                    gen_addr = strings::has_prefix(from_addr.sym.name, "go:string") or v.type.alignment() % 4 != 0 or from_addr.offset % 4 != 0
                }
                _ => {
                    gen_addr = from_addr.offset % 4 != 0
                }
            }
            if gen_addr {
                let mutable p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_ADDR
                p.from.reg = v.args[0].reg()
                ssagen::add_aux(&p.from, v)
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
                from_addr.reg = ppc64::REGTMP
                from_addr.offset = 0
                from_addr.name = obj::NAME_NONE
                from_addr.sym = nil
            }
            let mutable p = s.prog(v.op.asm())
            p.from = from_addr
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_MOV_HLOAD | ssa::OP_PPC64_MOVW_ZLOAD | ssa::OP_PPC64_MOVB_ZLOAD | ssa::OP_PPC64_MOVH_ZLOAD | ssa::OP_PPC64_FMOV_DLOAD | ssa::OP_PPC64_FMOV_SLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_MOVDB_RLOAD | ssa::OP_PPC64_MOVWB_RLOAD | ssa::OP_PPC64_MOVHB_RLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_MOVDB_RSTORE | ssa::OP_PPC64_MOVWB_RSTORE | ssa::OP_PPC64_MOVHB_RSTORE => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
        }
        ssa::OP_PPC64_MOV_DLOADIDX | ssa::OP_PPC64_MOV_WLOADIDX | ssa::OP_PPC64_MOV_HLOADIDX | ssa::OP_PPC64_MOVW_ZLOADIDX | ssa::OP_PPC64_MOVB_ZLOADIDX | ssa::OP_PPC64_MOVH_ZLOADIDX | ssa::OP_PPC64_FMOV_DLOADIDX | ssa::OP_PPC64_FMOV_SLOADIDX | ssa::OP_PPC64_MOVDB_RLOADIDX | ssa::OP_PPC64_MOVWB_RLOADIDX | ssa::OP_PPC64_MOVHB_RLOADIDX => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.from.index = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_PPC64_DCBT => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_CONST
            p.to.offset = v.aux_int
        }
        ssa::OP_PPC64_MOV_WSTOREZERO | ssa::OP_PPC64_MOV_HSTOREZERO | ssa::OP_PPC64_MOV_BSTOREZERO => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = ppc64::REGZERO
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_PPC64_MOV_DSTORE | ssa::OP_PPC64_MOV_DSTOREZERO => {
            let mutable to_addr = obj::Addr { type: obj::TYPE_MEM, reg: v.args[0].reg() }
            ssagen::add_aux(&to_addr, v)
            if to_addr.offset % 4 != 0 {
                let mutable p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_ADDR
                p.from.reg = v.args[0].reg()
                ssagen::add_aux(&p.from, v)
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
                to_addr.reg = ppc64::REGTMP
                to_addr.offset = 0
                to_addr.name = obj::NAME_NONE
                to_addr.sym = nil
            }
            let mutable p = s.prog(v.op.asm())
            p.to = to_addr
            p.from.type = obj::TYPE_REG
            if v.op == ssa::OP_PPC64_MOV_DSTOREZERO {
                p.from.reg = ppc64::REGZERO
            } else {
                p.from.reg = v.args[1].reg()
            }
        }
        ssa::OP_PPC64_MOV_WSTORE | ssa::OP_PPC64_MOV_HSTORE | ssa::OP_PPC64_MOV_BSTORE | ssa::OP_PPC64_FMOV_DSTORE | ssa::OP_PPC64_FMOV_SSTORE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_PPC64_MOV_DSTOREIDX | ssa::OP_PPC64_MOV_WSTOREIDX | ssa::OP_PPC64_MOV_HSTOREIDX | ssa::OP_PPC64_MOV_BSTOREIDX | ssa::OP_PPC64_FMOV_DSTOREIDX | ssa::OP_PPC64_FMOV_SSTOREIDX | ssa::OP_PPC64_MOVDB_RSTOREIDX | ssa::OP_PPC64_MOVWB_RSTOREIDX | ssa::OP_PPC64_MOVHB_RSTOREIDX => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.to.index = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
        }
        ssa::OP_PPC64_ISEL | ssa::OP_PPC64_ISELZ => {
            let mutable p = s.prog(v.op.asm())
            p.to = obj::Addr { type: obj::TYPE_REG, reg: v.reg() }
            p.reg = v.args[0].reg()
            if v.op == ssa::OP_PPC64_ISEL {
                p.add_rest_source_reg(v.args[1].reg())
            } else {
                p.add_rest_source_reg(ppc64::REG_R0)
            }
            if v.aux_int > 3 {
                (p.reg, p.get_from3().reg) = (p.get_from3().reg, p.reg)
            }
            p.from.set_const(v.aux_int & 3)
        }
        ssa::OP_PPC64_SETBC | ssa::OP_PPC64_SETBCR => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            p.from.type = obj::TYPE_REG
            p.from.reg = (ppc64::REG_CR0_LT + v.aux_int) as int16
        }
        ssa::OP_PPC64_LOWERED_QUAD_ZERO | ssa::OP_PPC64_LOWERED_QUAD_ZERO_SHORT => {
            let ctr = v.aux_int / 64
            let mutable rem = v.aux_int % 64
            if ctr > 1 {
                let mutable p = s.prog(ppc64::AXXLXOR)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS32
                p.reg = ppc64::REG_VS32
                p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_CONST
                p.from.offset = ctr
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
                p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REGTMP
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_CTR
                if ctr > 3 {
                    p = s.prog(obj::APCALIGN)
                    p.from.type = obj::TYPE_CONST
                    p.from.offset = 16
                }
                let mutable top: &obj::Prog = nil
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                if top == nil {
                    top = p
                }
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.offset = 16
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.offset = 32
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.offset = 48
                p = s.prog(ppc64::AADD)
                p.reg = v.args[0].reg()
                p.from.type = obj::TYPE_CONST
                p.from.offset = 64
                p.to.type = obj::TYPE_REG
                p.to.reg = v.args[0].reg()
                p = s.prog(ppc64::ABC)
                p.from.type = obj::TYPE_CONST
                p.from.offset = ppc64::BO_BCTR
                p.reg = ppc64::REG_CR0_LT
                p.to.type = obj::TYPE_BRANCH
                p.to.set_target(top)
            }
            if ctr == 1 {
                rem += 64
            }
            let mutable offset = 0 as int64
            if rem >= 16 and ctr <= 1 {
                let mutable p = s.prog(ppc64::AXXLXOR)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS32
                p.reg = ppc64::REG_VS32
            }
            while rem >= 32 {
                let mutable p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.offset = offset
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.offset = offset + 16
                offset += 32
                rem -= 32
            }
            if rem >= 16 {
                let mutable p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.offset = offset
                offset += 16
                rem -= 16
            }
            while rem > 0 {
                let mutable op = ppc64::AMOVB
                let mutable size = 1 as int64
                when {
                    rem >= 8 => {
                        (op, size) = (ppc64::AMOVD, 8)
                    }
                    rem >= 4 => {
                        (op, size) = (ppc64::AMOVW, 4)
                    }
                    rem >= 2 => {
                        (op, size) = (ppc64::AMOVH, 2)
                    }
                }
                let mutable p = s.prog(op)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_R0
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.offset = offset
                rem -= size
                offset += size
            }
        }
        ssa::OP_PPC64_LOWERED_ZERO | ssa::OP_PPC64_LOWERED_ZERO_SHORT => {
            let ctr = v.aux_int / 32
            let mutable rem = v.aux_int % 32
            if ctr > 1 {
                let mutable p = s.prog(ppc64::AXXLXOR)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS32
                p.reg = ppc64::REG_VS32
                p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_CONST
                p.from.offset = ctr
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
                p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REGTMP
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_CTR
                p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_CONST
                p.from.offset = 16
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
                if ctr > 3 {
                    p = s.prog(obj::APCALIGN)
                    p.from.type = obj::TYPE_CONST
                    p.from.offset = 16
                }
                let mutable top: &obj::Prog = nil
                p = s.prog(ppc64::ASTXVD2_X)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.index = ppc64::REGZERO
                if top == nil {
                    top = p
                }
                p = s.prog(ppc64::ASTXVD2_X)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.index = ppc64::REGTMP
                p = s.prog(ppc64::AADD)
                p.reg = v.args[0].reg()
                p.from.type = obj::TYPE_CONST
                p.from.offset = 32
                p.to.type = obj::TYPE_REG
                p.to.reg = v.args[0].reg()
                p = s.prog(ppc64::ABC)
                p.from.type = obj::TYPE_CONST
                p.from.offset = ppc64::BO_BCTR
                p.reg = ppc64::REG_CR0_LT
                p.to.type = obj::TYPE_BRANCH
                p.to.set_target(top)
            }
            if ctr == 1 {
                rem += 32
            }
            let mutable offset = 0 as int64
            while rem > 0 {
                let mutable op = ppc64::AMOVB
                let mutable size = 1 as int64
                when {
                    rem >= 8 => {
                        (op, size) = (ppc64::AMOVD, 8)
                    }
                    rem >= 4 => {
                        (op, size) = (ppc64::AMOVW, 4)
                    }
                    rem >= 2 => {
                        (op, size) = (ppc64::AMOVH, 2)
                    }
                }
                let mutable p = s.prog(op)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_R0
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.offset = offset
                rem -= size
                offset += size
            }
        }
        ssa::OP_PPC64_LOWERED_MOVE | ssa::OP_PPC64_LOWERED_MOVE_SHORT => {
            let bytes_per_loop = 32 as int64
            let ctr = v.aux_int / bytes_per_loop
            let mutable rem = v.aux_int % bytes_per_loop
            let dst_reg = v.args[0].reg()
            let src_reg = v.args[1].reg()
            let mutable offset = 0 as int64
            let mutable top: &obj::Prog = nil
            if ctr > 1 {
                let mutable p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_CONST
                p.from.offset = ctr
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
                p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REGTMP
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_CTR
                p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_CONST
                p.from.offset = 16
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
                if ctr > 3 {
                    p = s.prog(obj::APCALIGN)
                    p.from.type = obj::TYPE_CONST
                    p.from.offset = 16
                }
                p = s.prog(ppc64::ALXVD2_X)
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.index = ppc64::REGZERO
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS32
                if top == nil {
                    top = p
                }
                p = s.prog(ppc64::ALXVD2_X)
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.index = ppc64::REGTMP
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS33
                p = s.prog(ppc64::AADD)
                p.reg = src_reg
                p.from.type = obj::TYPE_CONST
                p.from.offset = bytes_per_loop
                p.to.type = obj::TYPE_REG
                p.to.reg = src_reg
                p = s.prog(ppc64::ASTXVD2_X)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.index = ppc64::REGZERO
                p = s.prog(ppc64::ASTXVD2_X)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS33
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.index = ppc64::REGTMP
                p = s.prog(ppc64::AADD)
                p.reg = dst_reg
                p.from.type = obj::TYPE_CONST
                p.from.offset = bytes_per_loop
                p.to.type = obj::TYPE_REG
                p.to.reg = dst_reg
                p = s.prog(ppc64::ABC)
                p.from.type = obj::TYPE_CONST
                p.from.offset = ppc64::BO_BCTR
                p.reg = ppc64::REG_CR0_LT
                p.to.type = obj::TYPE_BRANCH
                p.to.set_target(top)
                offset = 0 as int64
            }
            if ctr == 1 {
                rem += bytes_per_loop
            }
            if rem >= 16 {
                let mutable p = s.prog(ppc64::ALXVD2_X)
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.index = ppc64::REGZERO
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS32
                p = s.prog(ppc64::ASTXVD2_X)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.index = ppc64::REGZERO
                offset = 16
                rem -= 16
                if rem >= 16 {
                    let mutable p = s.prog(ppc64::AMOVD)
                    p.from.type = obj::TYPE_CONST
                    p.from.offset = 16
                    p.to.type = obj::TYPE_REG
                    p.to.reg = ppc64::REGTMP
                    p = s.prog(ppc64::ALXVD2_X)
                    p.from.type = obj::TYPE_MEM
                    p.from.reg = src_reg
                    p.from.index = ppc64::REGTMP
                    p.to.type = obj::TYPE_REG
                    p.to.reg = ppc64::REG_VS32
                    p = s.prog(ppc64::ASTXVD2_X)
                    p.from.type = obj::TYPE_REG
                    p.from.reg = ppc64::REG_VS32
                    p.to.type = obj::TYPE_MEM
                    p.to.reg = dst_reg
                    p.to.index = ppc64::REGTMP
                    offset = 32
                    rem -= 16
                }
            }
            while rem > 0 {
                let mutable op = ppc64::AMOVB
                let mutable size = 1 as int64
                when {
                    rem >= 8 => {
                        (op, size) = (ppc64::AMOVD, 8)
                    }
                    rem >= 4 => {
                        (op, size) = (ppc64::AMOVWZ, 4)
                    }
                    rem >= 2 => {
                        (op, size) = (ppc64::AMOVH, 2)
                    }
                }
                let mutable p = s.prog(op)
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.offset = offset
                p = s.prog(op)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REGTMP
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.offset = offset
                rem -= size
                offset += size
            }
        }
        ssa::OP_PPC64_LOWERED_QUAD_MOVE | ssa::OP_PPC64_LOWERED_QUAD_MOVE_SHORT => {
            let bytes_per_loop = 64 as int64
            let ctr = v.aux_int / bytes_per_loop
            let mutable rem = v.aux_int % bytes_per_loop
            let dst_reg = v.args[0].reg()
            let src_reg = v.args[1].reg()
            let mutable offset = 0 as int64
            let mutable top: &obj::Prog = nil
            if ctr > 1 {
                let mutable p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_CONST
                p.from.offset = ctr
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
                p = s.prog(ppc64::AMOVD)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REGTMP
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_CTR
                p = s.prog(obj::APCALIGN)
                p.from.type = obj::TYPE_CONST
                p.from.offset = 16
                p = s.prog(ppc64::ALXV)
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.offset = offset
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS32
                if top == nil {
                    top = p
                }
                p = s.prog(ppc64::ALXV)
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.offset = offset + 16
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS33
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.offset = offset
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS33
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.offset = offset + 16
                p = s.prog(ppc64::ALXV)
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.offset = offset + 32
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS32
                p = s.prog(ppc64::ALXV)
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.offset = offset + 48
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS33
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.offset = offset + 32
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS33
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.offset = offset + 48
                p = s.prog(ppc64::AADD)
                p.reg = src_reg
                p.from.type = obj::TYPE_CONST
                p.from.offset = bytes_per_loop
                p.to.type = obj::TYPE_REG
                p.to.reg = src_reg
                p = s.prog(ppc64::AADD)
                p.reg = dst_reg
                p.from.type = obj::TYPE_CONST
                p.from.offset = bytes_per_loop
                p.to.type = obj::TYPE_REG
                p.to.reg = dst_reg
                p = s.prog(ppc64::ABC)
                p.from.type = obj::TYPE_CONST
                p.from.offset = ppc64::BO_BCTR
                p.reg = ppc64::REG_CR0_LT
                p.to.type = obj::TYPE_BRANCH
                p.to.set_target(top)
                offset = 0 as int64
            }
            if ctr == 1 {
                rem += bytes_per_loop
            }
            if rem >= 32 {
                let mutable p = s.prog(ppc64::ALXV)
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS32
                p = s.prog(ppc64::ALXV)
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.offset = 16
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS33
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS33
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.offset = 16
                offset = 32
                rem -= 32
            }
            if rem >= 16 {
                let mutable p = s.prog(ppc64::ALXV)
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.offset = offset
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REG_VS32
                p = s.prog(ppc64::ASTXV)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_VS32
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.offset = offset
                offset += 16
                rem -= 16
                if rem >= 16 {
                    let mutable p = s.prog(ppc64::ALXV)
                    p.from.type = obj::TYPE_MEM
                    p.from.reg = src_reg
                    p.from.offset = offset
                    p.to.type = obj::TYPE_REG
                    p.to.reg = ppc64::REG_VS32
                    p = s.prog(ppc64::ASTXV)
                    p.from.type = obj::TYPE_REG
                    p.from.reg = ppc64::REG_VS32
                    p.to.type = obj::TYPE_MEM
                    p.to.reg = dst_reg
                    p.to.offset = offset
                    offset += 16
                    rem -= 16
                }
            }
            while rem > 0 {
                let mutable op = ppc64::AMOVB
                let mutable size = 1 as int64
                when {
                    rem >= 8 => {
                        (op, size) = (ppc64::AMOVD, 8)
                    }
                    rem >= 4 => {
                        (op, size) = (ppc64::AMOVWZ, 4)
                    }
                    rem >= 2 => {
                        (op, size) = (ppc64::AMOVH, 2)
                    }
                }
                let mutable p = s.prog(op)
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
                p.from.type = obj::TYPE_MEM
                p.from.reg = src_reg
                p.from.offset = offset
                p = s.prog(op)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REGTMP
                p.to.type = obj::TYPE_MEM
                p.to.reg = dst_reg
                p.to.offset = offset
                rem -= size
                offset += size
            }
        }
        ssa::OP_PPC64_CAL_LSTATIC => {
            s.call(v)
        }
        ssa::OP_PPC64_CAL_LTAIL | ssa::OP_PPC64_CAL_LTAILINTER => {
            s.tail_call(v)
        }
        ssa::OP_PPC64_CAL_LCLOSURE | ssa::OP_PPC64_CAL_LINTER => {
            let mutable p = s.prog(ppc64::AMOVD)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = ppc64::REG_LR
            if v.args[0].reg() != ppc64::REG_R12 {
                v.fatalf("Function address for %v should be in R12 %d but is in %d", v.long_string(), ppc64::REG_R12, p.from.reg)
            }
            let mutable pp = s.call(v)
            pp.as = ppc64::ABCL
            pp.from.type = obj::TYPE_CONST
            pp.from.offset = ppc64::BO_ALWAYS
            pp.reg = ppc64::REG_CR0_LT
            pp.to.reg = ppc64::REG_LR
            pp.add_rest_source_const(1)
            if ppc64::need_to_cpointer(base::ctxt) {
                let mutable q = s.prog(ppc64::AMOVD)
                q.from.type = obj::TYPE_MEM
                q.from.offset = 24
                q.from.reg = ppc64::REGSP
                q.to.type = obj::TYPE_REG
                q.to.reg = ppc64::REG_R2
            }
        }
        ssa::OP_PPC64_LOWERED_WB => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.gc_write_barrier[v.aux_int - 1]
        }
        ssa::OP_PPC64_LOWERED_PANIC_BOUNDS_RR | ssa::OP_PPC64_LOWERED_PANIC_BOUNDS_RC | ssa::OP_PPC64_LOWERED_PANIC_BOUNDS_CR | ssa::OP_PPC64_LOWERED_PANIC_BOUNDS_CC => {
            let (code, signed) = (v.aux_int as ssa::BoundsKind).code()
            let mutable x_is_reg = false
            let mutable y_is_reg = false
            let mutable x_val = 0
            let mutable y_val = 0
            when v.op is {
                ssa::OP_PPC64_LOWERED_PANIC_BOUNDS_RR => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - ppc64::REG_R3) as integer
                    y_is_reg = true
                    y_val = (v.args[1].reg() - ppc64::REG_R3) as integer
                }
                ssa::OP_PPC64_LOWERED_PANIC_BOUNDS_RC => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - ppc64::REG_R3) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        if y_val == x_val {
                            y_val = 1
                        }
                        let mutable p = s.prog(ppc64::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = ppc64::REG_R3 + (y_val as int16)
                    }
                }
                ssa::OP_PPC64_LOWERED_PANIC_BOUNDS_CR => {
                    y_is_reg = true
                    y_val = (v.args[0].reg() - ppc64::REG_R3) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        if x_val == y_val {
                            x_val = 1
                        }
                        let mutable p = s.prog(ppc64::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = ppc64::REG_R3 + (x_val as int16)
                    }
                }
                ssa::OP_PPC64_LOWERED_PANIC_BOUNDS_CC => {
                    let mutable c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cx
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        x_is_reg = true
                        let mutable p = s.prog(ppc64::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = ppc64::REG_R3 + (x_val as int16)
                    }
                    c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cy
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        y_val = 1
                        let mutable p = s.prog(ppc64::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = ppc64::REG_R3 + (y_val as int16)
                    }
                }
            }
            let c = abi::bounds_encode(code, signed, x_is_reg, y_is_reg, x_val, y_val)
            let mutable p = s.prog(obj::APCDATA)
            p.from.set_const(abi::PCDATA_PANIC_BOUNDS)
            p.to.set_const(c as int64)
            p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.panic_bounds
        }
        ssa::OP_PPC64_LOWERED_NIL_CHECK => {
            if buildcfg::goos == "aix" {
                let mutable p = s.prog(ppc64::ACMP)
                p.from.type = obj::TYPE_REG
                p.from.reg = v.args[0].reg()
                p.to.type = obj::TYPE_CONST
                p.to.offset = 0
                let mutable p2 = s.prog(ppc64::ABNE)
                p2.to.type = obj::TYPE_BRANCH
                p = s.prog(ppc64::AMOVW)
                p.from.type = obj::TYPE_REG
                p.from.reg = ppc64::REG_R0
                p.to.type = obj::TYPE_MEM
                p.to.reg = ppc64::REG_R0
                let nop = s.prog(obj::ANOP)
                p2.to.set_target(nop)
            } else {
                let mutable p = s.prog(ppc64::AMOVBZ)
                p.from.type = obj::TYPE_MEM
                p.from.reg = v.args[0].reg()
                ssagen::add_aux(&p.from, v)
                p.to.type = obj::TYPE_REG
                p.to.reg = ppc64::REGTMP
            }
            if logopt::enabled() {
                logopt::log_opt(v.pos, "nilcheck", "genssa", v.block.func.name)
            }
            if base::debug.nil_val != 0 and v.pos.lico.line() > 1 {
                base::warnf_at(v.pos, "generated nil check")
            }
        }
        ssa::OP_PPC64_EQUAL | ssa::OP_PPC64_NOT_EQUAL | ssa::OP_PPC64_LESS_THAN | ssa::OP_PPC64_F_LESS_THAN | ssa::OP_PPC64_LESS_EQUAL | ssa::OP_PPC64_GREATER_THAN | ssa::OP_PPC64_F_GREATER_THAN | ssa::OP_PPC64_GREATER_EQUAL | ssa::OP_PPC64_F_LESS_EQUAL | ssa::OP_PPC64_F_GREATER_EQUAL => {
            v.fatalf("Pseudo-op should not make it to codegen: %s ###\n", v.long_string())
        }
        ssa::OP_PPC64_INVERT_FLAGS => {
            v.fatalf("InvertFlags should never make it to codegen %v", v.long_string())
        }
        ssa::OP_PPC64_FLAG_EQ | ssa::OP_PPC64_FLAG_LT | ssa::OP_PPC64_FLAG_GT => {
            v.fatalf("Flag* ops should never make it to codegen %v", v.long_string())
        }
        ssa::OP_CLOBBER | ssa::OP_CLOBBER_REG => {
        }
        _ => {
            v.fatalf("genValue not implemented: %s", v.long_string())
        }
    }
}

let block_jump: [struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean }; 114] = [struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {
    asm: ppc64::ABEQ,
    invasm: ppc64::ABNE,
    asmeq: false,
    invasmun: false,
}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {
    asm: ppc64::ABNE,
    invasm: ppc64::ABEQ,
    asmeq: false,
    invasmun: false,
}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {
    asm: ppc64::ABLT,
    invasm: ppc64::ABGE,
    asmeq: false,
    invasmun: false,
}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {
    asm: ppc64::ABLE,
    invasm: ppc64::ABGT,
    asmeq: false,
    invasmun: false,
}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {
    asm: ppc64::ABGT,
    invasm: ppc64::ABLE,
    asmeq: false,
    invasmun: false,
}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {
    asm: ppc64::ABGE,
    invasm: ppc64::ABLT,
    asmeq: false,
    invasmun: false,
}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {
    asm: ppc64::ABLT,
    invasm: ppc64::ABGE,
    asmeq: false,
    invasmun: false,
}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {
    asm: ppc64::ABLT,
    invasm: ppc64::ABGT,
    asmeq: true,
    invasmun: true,
}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {
    asm: ppc64::ABGT,
    invasm: ppc64::ABLE,
    asmeq: false,
    invasmun: false,
}, struct { asm: obj::As, invasm: obj::As, asmeq: boolean, invasmun: boolean } {
    asm: ppc64::ABGT,
    invasm: ppc64::ABLT,
    asmeq: true,
    invasmun: true,
}]

function ssa_gen_block(mutable s: &ssagen::State, mutable b: &ssa::Block, next: &ssa::Block) {
    when b.kind is {
        ssa::BLOCK_PLAIN | ssa::BLOCK_DEFER => {
            if b.succs[0].block() != next {
                let mutable p = s.prog(obj::AJMP)
                p.to.type = obj::TYPE_BRANCH
                s.branches = s.branches.appending(ssagen::Branch { p: p, b: b.succs[0].block() })
            }
        }
        ssa::BLOCK_EXIT | ssa::BLOCK_RET_JMP => {
        }
        ssa::BLOCK_RET => {
            s.prog(obj::ARET)
        }
        ssa::BLOCK_PPC64_EQ | ssa::BLOCK_PPC64_NE | ssa::BLOCK_PPC64_LT | ssa::BLOCK_PPC64_GE | ssa::BLOCK_PPC64_LE | ssa::BLOCK_PPC64_GT | ssa::BLOCK_PPC64_FLT | ssa::BLOCK_PPC64_FGE | ssa::BLOCK_PPC64_FLE | ssa::BLOCK_PPC64_FGT => {
            let jmp = block_jump[b.kind]
            when next is {
                b.succs[0].block() => {
                    s.br(jmp.invasm, b.succs[1].block())
                    if jmp.invasmun {
                        s.br(ppc64::ABVS, b.succs[1].block())
                    }
                }
                b.succs[1].block() => {
                    s.br(jmp.asm, b.succs[0].block())
                    if jmp.asmeq {
                        s.br(ppc64::ABEQ, b.succs[0].block())
                    }
                }
                _ => {
                    if b.likely != ssa::BRANCH_UNLIKELY {
                        s.br(jmp.asm, b.succs[0].block())
                        if jmp.asmeq {
                            s.br(ppc64::ABEQ, b.succs[0].block())
                        }
                        s.br(obj::AJMP, b.succs[1].block())
                    } else {
                        s.br(jmp.invasm, b.succs[1].block())
                        if jmp.invasmun {
                            s.br(ppc64::ABVS, b.succs[1].block())
                        }
                        s.br(obj::AJMP, b.succs[0].block())
                    }
                }
            }
        }
        _ => {
            b.fatalf("branch not implemented: %s", b.long_string())
        }
    }
}

function load_reg_result(mutable s: &ssagen::State, f: &ssa::Func, t: &types::Type, reg: int16, mutable n: &ir::Name, off: int64) -> &obj::Prog {
    let mutable p = s.prog(load_by_type(t))
    p.from.type = obj::TYPE_MEM
    p.from.name = obj::NAME_AUTO
    p.from.sym = n.linksym()
    p.from.offset = n.frame_offset() + off
    p.to.type = obj::TYPE_REG
    p.to.reg = reg
    return p
}

function spill_arg_reg(mutable pp: &objw::Progs, mutable p: &obj::Prog, f: &ssa::Func, t: &types::Type, reg: int16, mutable n: &ir::Name, off: int64) -> &obj::Prog {
    p = pp.append(p, store_by_type(t), obj::TYPE_REG, reg, 0, obj::TYPE_MEM, 0, n.frame_offset() + off)
    p.to.name = obj::NAME_PARAM
    p.to.sym = n.linksym()
    p.pos = p.pos.with_not_stmt()
    return p
}
