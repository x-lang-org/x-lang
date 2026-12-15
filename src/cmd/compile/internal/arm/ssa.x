// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/arm/ssa.x
module arm

import fmt
import internal.buildcfg
import math
import math.bits
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.arm
import internal.abi

// load_by_type returns the load instruction of the given type.
function load_by_type(mutable t: &types::Type) -> obj::As {
    if t.is_float() {
        when t.size() is {
            4 => {
                return arm::AMOVF
            }
            8 => {
                return arm::AMOVD
            }
        }
    } else {
        when t.size() is {
            1 => {
                if t.is_signed() {
                    return arm::AMOVB
                } else {
                    return arm::AMOVBU
                }
            }
            2 => {
                if t.is_signed() {
                    return arm::AMOVH
                } else {
                    return arm::AMOVHU
                }
            }
            4 => {
                return arm::AMOVW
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
                return arm::AMOVF
            }
            8 => {
                return arm::AMOVD
            }
        }
    } else {
        when t.size() is {
            1 => {
                return arm::AMOVB
            }
            2 => {
                return arm::AMOVH
            }
            4 => {
                return arm::AMOVW
            }
        }
    }
    panic("bad store type")
}

// Shift type is used as Offset in obj.TYPE_SHIFT operands to encode shifted register operands.
type Shift = int64

// copied from ../../../internal/obj/util.go:/TYPE_SHIFT
export function (v: Shift).string() -> string {
    let op = "<<>>->@>"[((v >> 5) & 3) << 1..]
    if v & (1 << 4) != 0 {
        return fmt::sprintf("R%d%c%cR%d", v & 15, op[0], op[1], (v >> 8) & 15)
    } else {
        return fmt::sprintf("R%d%c%c%d", v & 15, op[0], op[1], (v >> 7) & 31)
    }
}

// makeshift encodes a register shifted by a constant.
function makeshift(mutable v: &ssa::Value, reg: int16, typ: int64, s: int64) -> Shift {
    if s < 0 or s >= 32 {
        v.fatalf("shift out of range: %d", s)
    }
    return (((reg & 0xf) as int64) | typ | ((s & 31) << 7)) as Shift
}

// genshift generates a Prog for r = r0 op (r1 shifted by n).
function genshift(mutable s: &ssagen::State, v: &ssa::Value, as: obj::As, r0: int16, r1: int16, r: int16, typ: int64, n: int64) -> &obj::Prog {
    let mutable p = s.prog(as)
    p.from.type = obj::TYPE_SHIFT
    p.from.offset = makeshift(v, r1, typ, n) as int64
    p.reg = r0
    if r != 0 {
        p.to.type = obj::TYPE_REG
        p.to.reg = r
    }
    return p
}

// makeregshift encodes a register shifted by a register.
function makeregshift(r1: int16, typ: int64, r2: int16) -> Shift {
    return (((r1 & 0xf) as int64) | typ | (((r2 & 0xf) as int64) << 8) | (1 << 4)) as Shift
}

// genregshift generates a Prog for r = r0 op (r1 shifted by r2).
function genregshift(mutable s: &ssagen::State, as: obj::As, r0: int16, r1: int16, r2: int16, r: int16, typ: int64) -> &obj::Prog {
    let mutable p = s.prog(as)
    p.from.type = obj::TYPE_SHIFT
    p.from.offset = makeregshift(r1, typ, r2) as int64
    p.reg = r0
    if r != 0 {
        p.to.type = obj::TYPE_REG
        p.to.reg = r
    }
    return p
}

// find a (lsb, width) pair for BFC
// lsb must be in [0, 31], width must be in [1, 32 - lsb]
// return (0xffffffff, 0) if v is not a binary like 0...01...10...0
function get_bfc(v: uint32) -> (uint32, uint32) {
    let mutable m: uint32 = 0
    let mutable l: uint32 = 0
    if v == 0 {
        return (0xffffffff, 0)
    }
    l = bits::trailing_zeros32(v) as uint32
    m = 32 - (bits::leading_zeros32(v) as uint32)
    if (1 << m) - (1 << l) == v {
        return (l, m - l)
    }
    return (0xffffffff, 0)
}

function ssa_gen_value(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    when v.op is {
        ssa::OP_COPY | ssa::OP_ARMMOV_WREG => {
            if v.type.is_memory() {
                return
            }
            let x = v.args[0].reg()
            let y = v.reg()
            if x == y {
                return
            }
            let mutable as = arm::AMOVW
            if v.type.is_float() {
                when v.type.size() is {
                    4 => {
                        as = arm::AMOVF
                    }
                    8 => {
                        as = arm::AMOVD
                    }
                    _ => {
                        panic("bad float size")
                    }
                }
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_REG
            p.from.reg = x
            p.to.type = obj::TYPE_REG
            p.to.reg = y
        }
        ssa::OP_ARMMOV_WNOP => {
        }
        ssa::OP_LOAD_REG => {
            if v.type.is_flags() {
                v.fatalf("load flags not implemented: %v", v.long_string())
                return
            }
            let mutable p = s.prog(load_by_type(v.type))
            ssagen::addr_auto(&p.from, v.args[0])
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_STORE_REG => {
            if v.type.is_flags() {
                v.fatalf("store flags not implemented: %v", v.long_string())
                return
            }
            let mutable p = s.prog(store_by_type(v.type))
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            ssagen::addr_auto(&p.to, v)
        }
        ssa::OP_ARMADD | ssa::OP_ARMADC | ssa::OP_ARMSUB | ssa::OP_ARMSBC | ssa::OP_ARMRSB | ssa::OP_ARMAND | ssa::OP_ARMOR | ssa::OP_ARMXOR | ssa::OP_ARMBIC | ssa::OP_ARMMUL | ssa::OP_ARMADDF | ssa::OP_ARMADDD | ssa::OP_ARMSUBF | ssa::OP_ARMSUBD | ssa::OP_ARMSLL | ssa::OP_ARMSRL | ssa::OP_ARMSRA | ssa::OP_ARMMULF | ssa::OP_ARMMULD | ssa::OP_ARMNMULF | ssa::OP_ARMNMULD | ssa::OP_ARMDIVF | ssa::OP_ARMDIVD => {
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
        ssa::OP_ARMSRR => {
            genregshift(s, arm::AMOVW, 0, v.args[0].reg(), v.args[1].reg(), v.reg(), arm::SHIFT_RR)
        }
        ssa::OP_ARMMULAF | ssa::OP_ARMMULAD | ssa::OP_ARMMULSF | ssa::OP_ARMMULSD | ssa::OP_ARMFMULAD => {
            let r = v.reg()
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let r2 = v.args[2].reg()
            if r != r0 {
                v.fatalf("result and addend are not in the same register: %v", v.long_string())
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r2
            p.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_ARMADDS | ssa::OP_ARMADCS | ssa::OP_ARMSUBS => {
            let r = v.reg0()
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            let mutable p = s.prog(v.op.asm())
            p.scond = arm::C_SBIT
            p.from.type = obj::TYPE_REG
            p.from.reg = r2
            p.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_ARMSR_ACOND => {
            let r = v.reg()
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            let mutable p = s.prog(arm::ASRA)
            p.scond = arm::C_SCOND_HS
            p.from.type = obj::TYPE_CONST
            p.from.offset = 31
            p.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            p = s.prog(arm::ASRA)
            p.scond = arm::C_SCOND_LO
            p.from.type = obj::TYPE_REG
            p.from.reg = r2
            p.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_ARMBFX | ssa::OP_ARMBFXU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int >> 8
            p.add_rest_source_const(v.aux_int & 0xff)
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARMAN_DCONST | ssa::OP_ARMBI_CCONST => {
            if buildcfg::goarm.version == 7 and v.reg() == v.args[0].reg() {
                let mutable val: uint32 = 0
                if v.op == ssa::OP_ARMAN_DCONST {
                    val = ~(v.aux_int as uint32)
                } else {
                    val = v.aux_int as uint32
                }
                let (lsb, width) = get_bfc(val)
                if 8 < width and width < 24 {
                    let mutable p = s.prog(arm::ABFC)
                    p.from.type = obj::TYPE_CONST
                    p.from.offset = width as int64
                    p.add_rest_source_const(lsb as int64)
                    p.to.type = obj::TYPE_REG
                    p.to.reg = v.reg()
                    break
                }
            }
            {
                let mutable p = s.prog(v.op.asm())
                p.from.type = obj::TYPE_CONST
                p.from.offset = v.aux_int
                p.reg = v.args[0].reg()
                p.to.type = obj::TYPE_REG
                p.to.reg = v.reg()
            }
        }
        ssa::OP_ARMAD_DCONST | ssa::OP_ARMAD_CCONST | ssa::OP_ARMSU_BCONST | ssa::OP_ARMSB_CCONST | ssa::OP_ARMRS_BCONST | ssa::OP_ARMRS_CCONST | ssa::OP_ARMO_RCONST | ssa::OP_ARMXO_RCONST | ssa::OP_ARMSL_LCONST | ssa::OP_ARMSR_LCONST | ssa::OP_ARMSR_ACONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARMADD_SCONST | ssa::OP_ARMSUB_SCONST | ssa::OP_ARMRSB_SCONST => {
            let mutable p = s.prog(v.op.asm())
            p.scond = arm::C_SBIT
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_ARMSR_RCONST => {
            genshift(s, v, arm::AMOVW, 0, v.args[0].reg(), v.reg(), arm::SHIFT_RR, v.aux_int)
        }
        ssa::OP_ARMAD_DSHIFT_LL | ssa::OP_ARMAD_CSHIFT_LL | ssa::OP_ARMSU_BSHIFT_LL | ssa::OP_ARMSB_CSHIFT_LL | ssa::OP_ARMRS_BSHIFT_LL | ssa::OP_ARMRS_CSHIFT_LL | ssa::OP_ARMAN_DSHIFT_LL | ssa::OP_ARMO_RSHIFT_LL | ssa::OP_ARMXO_RSHIFT_LL | ssa::OP_ARMBI_CSHIFT_LL => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg(), arm::SHIFT_LL, v.aux_int)
        }
        ssa::OP_ARMADD_SSHIFT_LL | ssa::OP_ARMSUB_SSHIFT_LL | ssa::OP_ARMRSB_SSHIFT_LL => {
            let mutable p = genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg0(), arm::SHIFT_LL, v.aux_int)
            p.scond = arm::C_SBIT
        }
        ssa::OP_ARMAD_DSHIFT_RL | ssa::OP_ARMAD_CSHIFT_RL | ssa::OP_ARMSU_BSHIFT_RL | ssa::OP_ARMSB_CSHIFT_RL | ssa::OP_ARMRS_BSHIFT_RL | ssa::OP_ARMRS_CSHIFT_RL | ssa::OP_ARMAN_DSHIFT_RL | ssa::OP_ARMO_RSHIFT_RL | ssa::OP_ARMXO_RSHIFT_RL | ssa::OP_ARMBI_CSHIFT_RL => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg(), arm::SHIFT_LR, v.aux_int)
        }
        ssa::OP_ARMADD_SSHIFT_RL | ssa::OP_ARMSUB_SSHIFT_RL | ssa::OP_ARMRSB_SSHIFT_RL => {
            let mutable p = genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg0(), arm::SHIFT_LR, v.aux_int)
            p.scond = arm::C_SBIT
        }
        ssa::OP_ARMAD_DSHIFT_RA | ssa::OP_ARMAD_CSHIFT_RA | ssa::OP_ARMSU_BSHIFT_RA | ssa::OP_ARMSB_CSHIFT_RA | ssa::OP_ARMRS_BSHIFT_RA | ssa::OP_ARMRS_CSHIFT_RA | ssa::OP_ARMAN_DSHIFT_RA | ssa::OP_ARMO_RSHIFT_RA | ssa::OP_ARMXO_RSHIFT_RA | ssa::OP_ARMBI_CSHIFT_RA => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg(), arm::SHIFT_AR, v.aux_int)
        }
        ssa::OP_ARMADD_SSHIFT_RA | ssa::OP_ARMSUB_SSHIFT_RA | ssa::OP_ARMRSB_SSHIFT_RA => {
            let mutable p = genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg0(), arm::SHIFT_AR, v.aux_int)
            p.scond = arm::C_SBIT
        }
        ssa::OP_ARMXO_RSHIFT_RR => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg(), arm::SHIFT_RR, v.aux_int)
        }
        ssa::OP_ARMMV_NSHIFT_LL => {
            genshift(s, v, v.op.asm(), 0, v.args[0].reg(), v.reg(), arm::SHIFT_LL, v.aux_int)
        }
        ssa::OP_ARMMV_NSHIFT_RL => {
            genshift(s, v, v.op.asm(), 0, v.args[0].reg(), v.reg(), arm::SHIFT_LR, v.aux_int)
        }
        ssa::OP_ARMMV_NSHIFT_RA => {
            genshift(s, v, v.op.asm(), 0, v.args[0].reg(), v.reg(), arm::SHIFT_AR, v.aux_int)
        }
        ssa::OP_ARMMV_NSHIFT_L_LREG => {
            genregshift(s, v.op.asm(), 0, v.args[0].reg(), v.args[1].reg(), v.reg(), arm::SHIFT_LL)
        }
        ssa::OP_ARMMV_NSHIFT_R_LREG => {
            genregshift(s, v.op.asm(), 0, v.args[0].reg(), v.args[1].reg(), v.reg(), arm::SHIFT_LR)
        }
        ssa::OP_ARMMV_NSHIFT_R_AREG => {
            genregshift(s, v.op.asm(), 0, v.args[0].reg(), v.args[1].reg(), v.reg(), arm::SHIFT_AR)
        }
        ssa::OP_ARMAD_DSHIFT_L_LREG | ssa::OP_ARMAD_CSHIFT_L_LREG | ssa::OP_ARMSU_BSHIFT_L_LREG | ssa::OP_ARMSB_CSHIFT_L_LREG | ssa::OP_ARMRS_BSHIFT_L_LREG | ssa::OP_ARMRS_CSHIFT_L_LREG | ssa::OP_ARMAN_DSHIFT_L_LREG | ssa::OP_ARMO_RSHIFT_L_LREG | ssa::OP_ARMXO_RSHIFT_L_LREG | ssa::OP_ARMBI_CSHIFT_L_LREG => {
            genregshift(s, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.args[2].reg(), v.reg(), arm::SHIFT_LL)
        }
        ssa::OP_ARMADD_SSHIFT_L_LREG | ssa::OP_ARMSUB_SSHIFT_L_LREG | ssa::OP_ARMRSB_SSHIFT_L_LREG => {
            let mutable p = genregshift(s, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.args[2].reg(), v.reg0(), arm::SHIFT_LL)
            p.scond = arm::C_SBIT
        }
        ssa::OP_ARMAD_DSHIFT_R_LREG | ssa::OP_ARMAD_CSHIFT_R_LREG | ssa::OP_ARMSU_BSHIFT_R_LREG | ssa::OP_ARMSB_CSHIFT_R_LREG | ssa::OP_ARMRS_BSHIFT_R_LREG | ssa::OP_ARMRS_CSHIFT_R_LREG | ssa::OP_ARMAN_DSHIFT_R_LREG | ssa::OP_ARMO_RSHIFT_R_LREG | ssa::OP_ARMXO_RSHIFT_R_LREG | ssa::OP_ARMBI_CSHIFT_R_LREG => {
            genregshift(s, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.args[2].reg(), v.reg(), arm::SHIFT_LR)
        }
        ssa::OP_ARMADD_SSHIFT_R_LREG | ssa::OP_ARMSUB_SSHIFT_R_LREG | ssa::OP_ARMRSB_SSHIFT_R_LREG => {
            let mutable p = genregshift(s, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.args[2].reg(), v.reg0(), arm::SHIFT_LR)
            p.scond = arm::C_SBIT
        }
        ssa::OP_ARMAD_DSHIFT_R_AREG | ssa::OP_ARMAD_CSHIFT_R_AREG | ssa::OP_ARMSU_BSHIFT_R_AREG | ssa::OP_ARMSB_CSHIFT_R_AREG | ssa::OP_ARMRS_BSHIFT_R_AREG | ssa::OP_ARMRS_CSHIFT_R_AREG | ssa::OP_ARMAN_DSHIFT_R_AREG | ssa::OP_ARMO_RSHIFT_R_AREG | ssa::OP_ARMXO_RSHIFT_R_AREG | ssa::OP_ARMBI_CSHIFT_R_AREG => {
            genregshift(s, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.args[2].reg(), v.reg(), arm::SHIFT_AR)
        }
        ssa::OP_ARMADD_SSHIFT_R_AREG | ssa::OP_ARMSUB_SSHIFT_R_AREG | ssa::OP_ARMRSB_SSHIFT_R_AREG => {
            let mutable p = genregshift(s, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.args[2].reg(), v.reg0(), arm::SHIFT_AR)
            p.scond = arm::C_SBIT
        }
        ssa::OP_ARMHMUL | ssa::OP_ARMHMULU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REGREG
            p.to.reg = v.reg()
            p.to.offset = arm::REGTMP
        }
        ssa::OP_ARMMULLU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REGREG
            p.to.reg = v.reg0()
            p.to.offset = v.reg1() as int64
        }
        ssa::OP_ARMMULA | ssa::OP_ARMMULS => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REGREG2
            p.to.reg = v.reg()
            p.to.offset = v.args[2].reg() as int64
        }
        ssa::OP_ARMMOV_WCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARMMOV_FCONST | ssa::OP_ARMMOV_DCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_FCONST
            p.from.val = math::float64frombits(v.aux_int as uint64)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARMCMP | ssa::OP_ARMCMN | ssa::OP_ARMTST | ssa::OP_ARMTEQ | ssa::OP_ARMCMPF | ssa::OP_ARMCMPD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.reg = v.args[0].reg()
        }
        ssa::OP_ARMCM_PCONST | ssa::OP_ARMCM_NCONST | ssa::OP_ARMTS_TCONST | ssa::OP_ARMTE_QCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[0].reg()
        }
        ssa::OP_ARMCMPF0 | ssa::OP_ARMCMPD0 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
        }
        ssa::OP_ARMCM_PSHIFT_LL | ssa::OP_ARMCM_NSHIFT_LL | ssa::OP_ARMTS_TSHIFT_LL | ssa::OP_ARMTE_QSHIFT_LL => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), 0, arm::SHIFT_LL, v.aux_int)
        }
        ssa::OP_ARMCM_PSHIFT_RL | ssa::OP_ARMCM_NSHIFT_RL | ssa::OP_ARMTS_TSHIFT_RL | ssa::OP_ARMTE_QSHIFT_RL => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), 0, arm::SHIFT_LR, v.aux_int)
        }
        ssa::OP_ARMCM_PSHIFT_RA | ssa::OP_ARMCM_NSHIFT_RA | ssa::OP_ARMTS_TSHIFT_RA | ssa::OP_ARMTE_QSHIFT_RA => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), 0, arm::SHIFT_AR, v.aux_int)
        }
        ssa::OP_ARMCM_PSHIFT_L_LREG | ssa::OP_ARMCM_NSHIFT_L_LREG | ssa::OP_ARMTS_TSHIFT_L_LREG | ssa::OP_ARMTE_QSHIFT_L_LREG => {
            genregshift(s, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.args[2].reg(), 0, arm::SHIFT_LL)
        }
        ssa::OP_ARMCM_PSHIFT_R_LREG | ssa::OP_ARMCM_NSHIFT_R_LREG | ssa::OP_ARMTS_TSHIFT_R_LREG | ssa::OP_ARMTE_QSHIFT_R_LREG => {
            genregshift(s, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.args[2].reg(), 0, arm::SHIFT_LR)
        }
        ssa::OP_ARMCM_PSHIFT_R_AREG | ssa::OP_ARMCM_NSHIFT_R_AREG | ssa::OP_ARMTS_TSHIFT_R_AREG | ssa::OP_ARMTE_QSHIFT_R_AREG => {
            genregshift(s, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.args[2].reg(), 0, arm::SHIFT_AR)
        }
        ssa::OP_ARMMOV_WADDR => {
            let mutable p = s.prog(arm::AMOVW)
            p.from.type = obj::TYPE_ADDR
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            let mutable wantreg: string = ""
            when v.aux is {
                _ => {
                    v.fatalf("aux is of unknown type %T", v.aux)
                }
                &obj::LSym => {
                    wantreg = "SB"
                    ssagen::add_aux(&p.from, v)
                }
                &ir::Name => {
                    wantreg = "SP"
                    ssagen::add_aux(&p.from, v)
                }
                nil => {
                    wantreg = "SP"
                    p.from.offset = v.aux_int
                }
            }
            {
                let reg = v.args[0].reg_name()
                if reg != wantreg {
                    v.fatalf("bad reg %s for symbol type %T, want %s", reg, v.aux, wantreg)
                }
            }
        }
        ssa::OP_ARMMOV_BLOAD | ssa::OP_ARMMOVB_ULOAD | ssa::OP_ARMMOV_HLOAD | ssa::OP_ARMMOVH_ULOAD | ssa::OP_ARMMOV_WLOAD | ssa::OP_ARMMOV_FLOAD | ssa::OP_ARMMOV_DLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARMMOV_BSTORE | ssa::OP_ARMMOV_HSTORE | ssa::OP_ARMMOV_WSTORE | ssa::OP_ARMMOV_FSTORE | ssa::OP_ARMMOV_DSTORE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_ARMMOV_WLOADIDX | ssa::OP_ARMMOVB_ULOADIDX | ssa::OP_ARMMOV_BLOADIDX | ssa::OP_ARMMOVH_ULOADIDX | ssa::OP_ARMMOV_HLOADIDX => {
            let mutable p = genshift(s, v, v.op.asm(), 0, v.args[1].reg(), v.reg(), arm::SHIFT_LL, v.aux_int)
            p.from.reg = v.args[0].reg()
        }
        ssa::OP_ARMMOV_WLOADSHIFT_LL => {
            let mutable p = genshift(s, v, v.op.asm(), 0, v.args[1].reg(), v.reg(), arm::SHIFT_LL, v.aux_int)
            p.from.reg = v.args[0].reg()
        }
        ssa::OP_ARMMOV_WLOADSHIFT_RL => {
            let mutable p = genshift(s, v, v.op.asm(), 0, v.args[1].reg(), v.reg(), arm::SHIFT_LR, v.aux_int)
            p.from.reg = v.args[0].reg()
        }
        ssa::OP_ARMMOV_WLOADSHIFT_RA => {
            let mutable p = genshift(s, v, v.op.asm(), 0, v.args[1].reg(), v.reg(), arm::SHIFT_AR, v.aux_int)
            p.from.reg = v.args[0].reg()
        }
        ssa::OP_ARMMOV_WSTOREIDX | ssa::OP_ARMMOV_BSTOREIDX | ssa::OP_ARMMOV_HSTOREIDX => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.to.type = obj::TYPE_SHIFT
            p.to.reg = v.args[0].reg()
            p.to.offset = makeshift(v, v.args[1].reg(), arm::SHIFT_LL, v.aux_int) as int64
        }
        ssa::OP_ARMMOV_WSTORESHIFT_LL => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.to.type = obj::TYPE_SHIFT
            p.to.reg = v.args[0].reg()
            p.to.offset = makeshift(v, v.args[1].reg(), arm::SHIFT_LL, v.aux_int) as int64
        }
        ssa::OP_ARMMOV_WSTORESHIFT_RL => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.to.type = obj::TYPE_SHIFT
            p.to.reg = v.args[0].reg()
            p.to.offset = makeshift(v, v.args[1].reg(), arm::SHIFT_LR, v.aux_int) as int64
        }
        ssa::OP_ARMMOV_WSTORESHIFT_RA => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.to.type = obj::TYPE_SHIFT
            p.to.reg = v.args[0].reg()
            p.to.offset = makeshift(v, v.args[1].reg(), arm::SHIFT_AR, v.aux_int) as int64
        }
        ssa::OP_ARMMOV_BREG | ssa::OP_ARMMOVB_UREG | ssa::OP_ARMMOV_HREG | ssa::OP_ARMMOVH_UREG => {
            let mutable a = v.args[0]
            while a.op == ssa::OP_COPY or a.op == ssa::OP_ARMMOV_WREG or a.op == ssa::OP_ARMMOV_WNOP {
                a = a.args[0]
            }
            if a.op == ssa::OP_LOAD_REG {
                let mutable t = a.type
                when {
                    v.op == ssa::OP_ARMMOV_BREG and t.size() == 1 and t.is_signed() | v.op == ssa::OP_ARMMOVB_UREG and t.size() == 1 and not t.is_signed() | v.op == ssa::OP_ARMMOV_HREG and t.size() == 2 and t.is_signed() | v.op == ssa::OP_ARMMOVH_UREG and t.size() == 2 and not t.is_signed() => {
                        if v.reg() == v.args[0].reg() {
                            return
                        }
                        let mutable p = s.prog(arm::AMOVW)
                        p.from.type = obj::TYPE_REG
                        p.from.reg = v.args[0].reg()
                        p.to.type = obj::TYPE_REG
                        p.to.reg = v.reg()
                        return
                    }
                    _ => {
                    }
                }
            }
            if buildcfg::goarm.version >= 6 {
                genshift(s, v, v.op.asm(), 0, v.args[0].reg(), v.reg(), arm::SHIFT_RR, 0)
                return
            }
            {
                let mutable p = s.prog(v.op.asm())
                p.from.type = obj::TYPE_REG
                p.from.reg = v.args[0].reg()
                p.to.type = obj::TYPE_REG
                p.to.reg = v.reg()
            }
        }
        ssa::OP_ARMMVN | ssa::OP_ARMCLZ | ssa::OP_ARMREV | ssa::OP_ARMREV16 | ssa::OP_ARMRBIT | ssa::OP_ARMSQRTF | ssa::OP_ARMSQRTD | ssa::OP_ARMNEGF | ssa::OP_ARMNEGD | ssa::OP_ARMABSD | ssa::OP_ARMMOVWF | ssa::OP_ARMMOVWD | ssa::OP_ARMMOVFW | ssa::OP_ARMMOVDW | ssa::OP_ARMMOVFD | ssa::OP_ARMMOVDF => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARMMOVWUF | ssa::OP_ARMMOVWUD | ssa::OP_ARMMOVFWU | ssa::OP_ARMMOVDWU => {
            let mutable p = s.prog(v.op.asm())
            p.scond = arm::C_UBIT
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARMCMOVWH_SCONST => {
            let mutable p = s.prog(arm::AMOVW)
            p.scond = arm::C_SCOND_HS
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARMCMOVWL_SCONST => {
            let mutable p = s.prog(arm::AMOVW)
            p.scond = arm::C_SCOND_LS
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARMCAL_LSTATIC | ssa::OP_ARMCAL_LCLOSURE | ssa::OP_ARMCAL_LINTER => {
            s.call(v)
        }
        ssa::OP_ARMCAL_LTAIL | ssa::OP_ARMCAL_LTAILINTER => {
            s.tail_call(v)
        }
        ssa::OP_ARMCAL_LUDIV => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.udiv
        }
        ssa::OP_ARM_LOWERED_WB => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.gc_write_barrier[v.aux_int - 1]
        }
        ssa::OP_ARM_LOWERED_PANIC_BOUNDS_RR | ssa::OP_ARM_LOWERED_PANIC_BOUNDS_RC | ssa::OP_ARM_LOWERED_PANIC_BOUNDS_CR | ssa::OP_ARM_LOWERED_PANIC_BOUNDS_CC | ssa::OP_ARM_LOWERED_PANIC_EXTEND_RR | ssa::OP_ARM_LOWERED_PANIC_EXTEND_RC => {
            let (code, signed) = (v.aux_int as ssa::BoundsKind).code()
            let mutable x_is_reg = false
            let mutable y_is_reg = false
            let mutable x_val = 0
            let mutable y_val = 0
            let mutable extend = false
            when v.op is {
                ssa::OP_ARM_LOWERED_PANIC_BOUNDS_RR => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - arm::REG_R0) as integer
                    y_is_reg = true
                    y_val = (v.args[1].reg() - arm::REG_R0) as integer
                }
                ssa::OP_ARM_LOWERED_PANIC_EXTEND_RR => {
                    extend = true
                    x_is_reg = true
                    let hi = (v.args[0].reg() - arm::REG_R0) as integer
                    let lo = (v.args[1].reg() - arm::REG_R0) as integer
                    x_val = (hi << 2) + lo
                    y_is_reg = true
                    y_val = (v.args[2].reg() - arm::REG_R0) as integer
                }
                ssa::OP_ARM_LOWERED_PANIC_BOUNDS_RC => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - arm::REG_R0) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        if y_val == x_val {
                            y_val = 1
                        }
                        let mutable p = s.prog(arm::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm::REG_R0 + (y_val as int16)
                    }
                }
                ssa::OP_ARM_LOWERED_PANIC_EXTEND_RC => {
                    extend = true
                    x_is_reg = true
                    let hi = (v.args[0].reg() - arm::REG_R0) as integer
                    let lo = (v.args[1].reg() - arm::REG_R0) as integer
                    x_val = (hi << 2) + lo
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        while y_val == hi or y_val == lo {
                            y_val += 1
                        }
                        let mutable p = s.prog(arm::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm::REG_R0 + (y_val as int16)
                    }
                }
                ssa::OP_ARM_LOWERED_PANIC_BOUNDS_CR => {
                    y_is_reg = true
                    y_val = (v.args[0].reg() - arm::REG_R0) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else if (signed and c as int32 as int64 == c) or (not signed and c as uint32 as int64 == c) {
                        x_is_reg = true
                        if x_val == y_val {
                            x_val = 1
                        }
                        let mutable p = s.prog(arm::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm::REG_R0 + (x_val as int16)
                    } else {
                        extend = true
                        x_is_reg = true
                        let mutable hi = 0
                        let mutable lo = 1
                        if hi == y_val {
                            hi = 2
                        }
                        if lo == y_val {
                            lo = 2
                        }
                        x_val = (hi << 2) + lo
                        let mutable p = s.prog(arm::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c >> 32
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm::REG_R0 + (hi as int16)
                        p = s.prog(arm::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c as int32 as int64
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm::REG_R0 + (lo as int16)
                    }
                }
                ssa::OP_ARM_LOWERED_PANIC_BOUNDS_CC => {
                    let mutable c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cx
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else if (signed and c as int32 as int64 == c) or (not signed and c as uint32 as int64 == c) {
                        x_is_reg = true
                        let mutable p = s.prog(arm::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm::REG_R0 + (x_val as int16)
                    } else {
                        extend = true
                        x_is_reg = true
                        let hi = 0
                        let lo = 1
                        x_val = (hi << 2) + lo
                        let mutable p = s.prog(arm::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c >> 32
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm::REG_R0 + (hi as int16)
                        p = s.prog(arm::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c as int32 as int64
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm::REG_R0 + (lo as int16)
                    }
                    c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cy
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        y_val = 2
                        let mutable p = s.prog(arm::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm::REG_R0 + (y_val as int16)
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
            if extend {
                p.to.sym = ir::syms.panic_extend
            } else {
                p.to.sym = ir::syms.panic_bounds
            }
        }
        ssa::OP_ARMDUFFZERO => {
            let mutable p = s.prog(obj::ADUFFZERO)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.duffzero
            p.to.offset = v.aux_int
        }
        ssa::OP_ARMDUFFCOPY => {
            let mutable p = s.prog(obj::ADUFFCOPY)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.duffcopy
            p.to.offset = v.aux_int
        }
        ssa::OP_ARM_LOWERED_NIL_CHECK => {
            let mutable p = s.prog(arm::AMOVB)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = arm::REGTMP
            if logopt::enabled() {
                logopt::log_opt(v.pos, "nilcheck", "genssa", v.block.func.name)
            }
            if base::debug.nil_val != 0 and v.pos.line() > 1 {
                base::warnf_at(v.pos, "generated nil check")
            }
        }
        ssa::OP_ARM_LOWERED_ZERO => {
            let mutable sz: int64 = 0
            let mutable mov: obj::As = 0
            when {
                v.aux_int % 4 == 0 => {
                    sz = 4
                    mov = arm::AMOVW
                }
                v.aux_int % 2 == 0 => {
                    sz = 2
                    mov = arm::AMOVH
                }
                _ => {
                    sz = 1
                    mov = arm::AMOVB
                }
            }
            let mutable p = s.prog(mov)
            p.scond = arm::C_PBIT
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = arm::REG_R1
            p.to.offset = sz
            let mutable p2 = s.prog(arm::ACMP)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = v.args[1].reg()
            p2.reg = arm::REG_R1
            let mutable p3 = s.prog(arm::ABLE)
            p3.to.type = obj::TYPE_BRANCH
            p3.to.set_target(p)
        }
        ssa::OP_ARM_LOWERED_MOVE => {
            let mutable sz: int64 = 0
            let mutable mov: obj::As = 0
            when {
                v.aux_int % 4 == 0 => {
                    sz = 4
                    mov = arm::AMOVW
                }
                v.aux_int % 2 == 0 => {
                    sz = 2
                    mov = arm::AMOVH
                }
                _ => {
                    sz = 1
                    mov = arm::AMOVB
                }
            }
            let mutable p = s.prog(mov)
            p.scond = arm::C_PBIT
            p.from.type = obj::TYPE_MEM
            p.from.reg = arm::REG_R1
            p.from.offset = sz
            p.to.type = obj::TYPE_REG
            p.to.reg = arm::REGTMP
            let mutable p2 = s.prog(mov)
            p2.scond = arm::C_PBIT
            p2.from.type = obj::TYPE_REG
            p2.from.reg = arm::REGTMP
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = arm::REG_R2
            p2.to.offset = sz
            let mutable p3 = s.prog(arm::ACMP)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = v.args[2].reg()
            p3.reg = arm::REG_R1
            let mutable p4 = s.prog(arm::ABLE)
            p4.to.type = obj::TYPE_BRANCH
            p4.to.set_target(p)
        }
        ssa::OP_ARM_EQUAL | ssa::OP_ARM_NOT_EQUAL | ssa::OP_ARM_LESS_THAN | ssa::OP_ARM_LESS_EQUAL | ssa::OP_ARM_GREATER_THAN | ssa::OP_ARM_GREATER_EQUAL | ssa::OP_ARM_LESS_THAN_U | ssa::OP_ARM_LESS_EQUAL_U | ssa::OP_ARM_GREATER_THAN_U | ssa::OP_ARM_GREATER_EQUAL_U => {
            let mutable p = s.prog(arm::AMOVW)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 0
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            p = s.prog(arm::AMOVW)
            p.scond = cond_bits[v.op]
            p.from.type = obj::TYPE_CONST
            p.from.offset = 1
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM_LOWERED_GET_CLOSURE_PTR => {
            ssagen::check_lowered_get_closure_ptr(v)
        }
        ssa::OP_ARM_LOWERED_GET_CALLER_SP => {
            let mutable p = s.prog(arm::AMOVW)
            p.from.type = obj::TYPE_ADDR
            p.from.offset = -base::ctxt.arch.arch.fixed_frame_size
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM_LOWERED_GET_CALLER_PC => {
            let mutable p = s.prog(obj::AGETCALLERPC)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM_FLAG_CONSTANT => {
            v.fatalf("FlagConstant op should never make it to codegen %v", v.long_string())
        }
        ssa::OP_ARM_INVERT_FLAGS => {
            v.fatalf("InvertFlags should never make it to codegen %v", v.long_string())
        }
        ssa::OP_CLOBBER | ssa::OP_CLOBBER_REG => {
        }
        _ => {
            v.fatalf("genValue not implemented: %s", v.long_string())
        }
    }
}

let cond_bits: {ssa::Op: uint8} = {
    ssa::OP_ARM_EQUAL: arm::C_SCOND_EQ,
    ssa::OP_ARM_NOT_EQUAL: arm::C_SCOND_NE,
    ssa::OP_ARM_LESS_THAN: arm::C_SCOND_LT,
    ssa::OP_ARM_LESS_THAN_U: arm::C_SCOND_LO,
    ssa::OP_ARM_LESS_EQUAL: arm::C_SCOND_LE,
    ssa::OP_ARM_LESS_EQUAL_U: arm::C_SCOND_LS,
    ssa::OP_ARM_GREATER_THAN: arm::C_SCOND_GT,
    ssa::OP_ARM_GREATER_THAN_U: arm::C_SCOND_HI,
    ssa::OP_ARM_GREATER_EQUAL: arm::C_SCOND_GE,
    ssa::OP_ARM_GREATER_EQUAL_U: arm::C_SCOND_HS,
}

let block_jump: {ssa::BlockKind: struct { asm: obj::As, invasm: obj::As }} = {
    ssa::BLOCK_ARMEQ: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABEQ, invasm: arm::ABNE },
    ssa::BLOCK_ARMNE: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABNE, invasm: arm::ABEQ },
    ssa::BLOCK_ARMLT: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABLT, invasm: arm::ABGE },
    ssa::BLOCK_ARMGE: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABGE, invasm: arm::ABLT },
    ssa::BLOCK_ARMLE: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABLE, invasm: arm::ABGT },
    ssa::BLOCK_ARMGT: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABGT, invasm: arm::ABLE },
    ssa::BLOCK_ARMULT: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABLO, invasm: arm::ABHS },
    ssa::BLOCK_ARMUGE: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABHS, invasm: arm::ABLO },
    ssa::BLOCK_ARMUGT: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABHI, invasm: arm::ABLS },
    ssa::BLOCK_ARMULE: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABLS, invasm: arm::ABHI },
    ssa::BLOCK_ARML_TNOOV: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABMI, invasm: arm::ABPL },
    ssa::BLOCK_ARMG_ENOOV: struct { asm: obj::As, invasm: obj::As } { asm: arm::ABPL, invasm: arm::ABMI },
}

// To model a 'LEnoov' ('<=' without overflow checking) branching.
let mutable le_jumps = ([[ssagen::IndexJump; 2]; 2]) { ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: arm::ABEQ, index: 0 }, ssagen::IndexJump { jump: arm::ABPL, index: 1 } }, ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: arm::ABMI, index: 0 }, ssagen::IndexJump { jump: arm::ABEQ, index: 0 } } }

// To model a 'GTnoov' ('>' without overflow checking) branching.
let mutable gt_jumps = ([[ssagen::IndexJump; 2]; 2]) { ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: arm::ABMI, index: 1 }, ssagen::IndexJump { jump: arm::ABEQ, index: 1 } }, ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: arm::ABEQ, index: 1 }, ssagen::IndexJump { jump: arm::ABPL, index: 0 } } }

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
        ssa::BLOCK_ARMEQ | ssa::BLOCK_ARMNE | ssa::BLOCK_ARMLT | ssa::BLOCK_ARMGE | ssa::BLOCK_ARMLE | ssa::BLOCK_ARMGT | ssa::BLOCK_ARMULT | ssa::BLOCK_ARMUGT | ssa::BLOCK_ARMULE | ssa::BLOCK_ARMUGE | ssa::BLOCK_ARML_TNOOV | ssa::BLOCK_ARMG_ENOOV => {
            let jmp = block_jump[b.kind]
            when next is {
                b.succs[0].block() => {
                    s.br(jmp.invasm, b.succs[1].block())
                }
                b.succs[1].block() => {
                    s.br(jmp.asm, b.succs[0].block())
                }
                _ => {
                    if b.likely != ssa::BRANCH_UNLIKELY {
                        s.br(jmp.asm, b.succs[0].block())
                        s.br(obj::AJMP, b.succs[1].block())
                    } else {
                        s.br(jmp.invasm, b.succs[1].block())
                        s.br(obj::AJMP, b.succs[0].block())
                    }
                }
            }
        }
        ssa::BLOCK_ARML_ENOOV => {
            s.comb_jump(b, next, &le_jumps)
        }
        ssa::BLOCK_ARMG_TNOOV => {
            s.comb_jump(b, next, &gt_jumps)
        }
        _ => {
            b.fatalf("branch not implemented: %s", b.long_string())
        }
    }
}
