// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/s390x/ssa.go
module s390x

import math
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.objw
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.s390x
import internal.abi

// ssa_mark_moves marks any MOVXconst ops that need to avoid clobbering flags.
function ssa_mark_moves(s: &ssagen::State, mutable b: &ssa::Block) {
    let mutable flive = b.flags_live_at_end
    for c in b.control_values() {
        flive = c.type.is_flags() or flive
    }
    {
        let mutable i = b.values.length() - 1
        while i >= 0 {
            let mutable v = b.values[i]
            if flive and v.op == ssa::OP_S390_XMOV_DCONST {
                v.aux = ssa::aux_mark
            }
            if v.type.is_flags() {
                flive = false
            }
            for a in v.args {
                if a.type.is_flags() {
                    flive = true
                }
            }
            i -= 1
        }
    }
}

// load_by_type returns the load instruction of the given type.
function load_by_type(mutable t: &types::Type) -> obj::As {
    if t.is_float() {
        when t.size() is {
            4 => {
                return s390x::AFMOVS
            }
            8 => {
                return s390x::AFMOVD
            }
        }
    } else {
        when t.size() is {
            1 => {
                if t.is_signed() {
                    return s390x::AMOVB
                } else {
                    return s390x::AMOVBZ
                }
            }
            2 => {
                if t.is_signed() {
                    return s390x::AMOVH
                } else {
                    return s390x::AMOVHZ
                }
            }
            4 => {
                if t.is_signed() {
                    return s390x::AMOVW
                } else {
                    return s390x::AMOVWZ
                }
            }
            8 => {
                return s390x::AMOVD
            }
        }
    }
    panic("bad load type")
}

// store_by_type returns the store instruction of the given type.
function store_by_type(mutable t: &types::Type) -> obj::As {
    let width = t.size()
    if t.is_float() {
        when width is {
            4 => {
                return s390x::AFMOVS
            }
            8 => {
                return s390x::AFMOVD
            }
        }
    } else {
        when width is {
            1 => {
                return s390x::AMOVB
            }
            2 => {
                return s390x::AMOVH
            }
            4 => {
                return s390x::AMOVW
            }
            8 => {
                return s390x::AMOVD
            }
        }
    }
    panic("bad store type")
}

// move_by_type returns the reg->reg move instruction of the given type.
function move_by_type(mutable t: &types::Type) -> obj::As {
    if t.is_float() {
        return s390x::AFMOVD
    } else {
        when t.size() is {
            1 => {
                if t.is_signed() {
                    return s390x::AMOVB
                } else {
                    return s390x::AMOVBZ
                }
            }
            2 => {
                if t.is_signed() {
                    return s390x::AMOVH
                } else {
                    return s390x::AMOVHZ
                }
            }
            4 => {
                if t.is_signed() {
                    return s390x::AMOVW
                } else {
                    return s390x::AMOVWZ
                }
            }
            8 => {
                return s390x::AMOVD
            }
        }
    }
    panic("bad move type")
}

// opregreg emits instructions for
// dest := dest(To) op src(From)
// and also returns the created obj.Prog so it
// may be further adjusted (offset, scale, etc).
function opregreg(mutable s: &ssagen::State, op: obj::As, dest: int16, src: int16) -> &obj::Prog {
    let mutable p = s.prog(op)
    p.from.type = obj::TYPE_REG
    p.to.type = obj::TYPE_REG
    p.to.reg = dest
    p.from.reg = src
    return p
}

// opregregimm emits instructions for
// dest := src(From) op off
// and also returns the created obj.Prog so it
// may be further adjusted (offset, scale, etc).
function opregregimm(mutable s: &ssagen::State, op: obj::As, dest: int16, src: int16, off: int64) -> &obj::Prog {
    let mutable p = s.prog(op)
    p.from.type = obj::TYPE_CONST
    p.from.offset = off
    p.reg = src
    p.to.reg = dest
    p.to.type = obj::TYPE_REG
    return p
}

function ssa_gen_value(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    when v.op is {
        ssa::OP_S390_XSLD | ssa::OP_S390_XSLW | ssa::OP_S390_XSRD | ssa::OP_S390_XSRW | ssa::OP_S390_XSRAD | ssa::OP_S390_XSRAW | ssa::OP_S390_XRLLG | ssa::OP_S390_XRLL => {
            let r = v.reg()
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            if r2 == s390x::REG_R0 {
                v.fatalf("cannot use R0 as shift value %s", v.long_string())
            }
            let mutable p = opregreg(s, v.op.asm(), r, r2)
            if r != r1 {
                p.reg = r1
            }
        }
        ssa::OP_S390_XRXSBG => {
            let r2 = v.args[1].reg()
            let i = assert_as<s390x::RotateParams>(v.aux)
            let mutable p = s.prog(v.op.asm())
            p.from = obj::Addr { type: obj::TYPE_CONST, offset: i.start as int64 }
            p.add_rest_source_args([obj::Addr { type: obj::TYPE_CONST, offset: i.end as int64 }, obj::Addr { type: obj::TYPE_CONST, offset: i.amount as int64 }, obj::Addr { type: obj::TYPE_REG, reg: r2 }])
            p.to = obj::Addr { type: obj::TYPE_REG, reg: v.reg() }
        }
        ssa::OP_S390_XRISBGZ => {
            let r1 = v.reg()
            let r2 = v.args[0].reg()
            let i = assert_as<s390x::RotateParams>(v.aux)
            let mutable p = s.prog(v.op.asm())
            p.from = obj::Addr { type: obj::TYPE_CONST, offset: i.start as int64 }
            p.add_rest_source_args([obj::Addr { type: obj::TYPE_CONST, offset: i.end as int64 }, obj::Addr { type: obj::TYPE_CONST, offset: i.amount as int64 }, obj::Addr { type: obj::TYPE_REG, reg: r2 }])
            p.to = obj::Addr { type: obj::TYPE_REG, reg: r1 }
        }
        ssa::OP_S390_XADD | ssa::OP_S390_XADDW | ssa::OP_S390_XSUB | ssa::OP_S390_XSUBW | ssa::OP_S390_XAND | ssa::OP_S390_XANDW | ssa::OP_S390_XOR | ssa::OP_S390_XORW | ssa::OP_S390_XXOR | ssa::OP_S390_XXORW => {
            let r = v.reg()
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            let mutable p = opregreg(s, v.op.asm(), r, r2)
            if r != r1 {
                p.reg = r1
            }
        }
        ssa::OP_S390_XADDC => {
            let r1 = v.reg0()
            let mutable r2 = v.args[0].reg()
            let mutable r3 = v.args[1].reg()
            if r1 == r2 {
                (r2, r3) = (r3, r2)
            }
            let mutable p = opregreg(s, v.op.asm(), r1, r2)
            if r3 != r1 {
                p.reg = r3
            }
        }
        ssa::OP_S390_XSUBC => {
            let r1 = v.reg0()
            let r2 = v.args[0].reg()
            let r3 = v.args[1].reg()
            let mutable p = opregreg(s, v.op.asm(), r1, r3)
            if r1 != r2 {
                p.reg = r2
            }
        }
        ssa::OP_S390_XADDE | ssa::OP_S390_XSUBE => {
            let r2 = v.args[1].reg()
            opregreg(s, v.op.asm(), v.reg0(), r2)
        }
        ssa::OP_S390_XADD_CCONST => {
            let r1 = v.reg0()
            let r3 = v.args[0].reg()
            let i2 = v.aux_int as int16 as int64
            opregregimm(s, v.op.asm(), r1, r3, i2)
        }
        ssa::OP_S390_XMULLD | ssa::OP_S390_XMULLW | ssa::OP_S390_XMULHD | ssa::OP_S390_XMULHDU | ssa::OP_S390_XFMULS | ssa::OP_S390_XFMUL | ssa::OP_S390_XFDIVS | ssa::OP_S390_XFDIV => {
            opregreg(s, v.op.asm(), v.reg(), v.args[1].reg())
        }
        ssa::OP_S390_XFSUBS | ssa::OP_S390_XFSUB | ssa::OP_S390_XFADDS | ssa::OP_S390_XFADD => {
            opregreg(s, v.op.asm(), v.reg0(), v.args[1].reg())
        }
        ssa::OP_S390_XMLGR => {
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            if r1 != s390x::REG_R3 {
                v.fatalf("We require the multiplcand to be stored in R3 for MLGR %s", v.long_string())
            }
            let mutable p = s.prog(s390x::AMLGR)
            p.from.type = obj::TYPE_REG
            p.from.reg = r0
            p.to.reg = s390x::REG_R2
            p.to.type = obj::TYPE_REG
        }
        ssa::OP_S390_XFMADD | ssa::OP_S390_XFMADDS | ssa::OP_S390_XFMSUB | ssa::OP_S390_XFMSUBS => {
            let r1 = v.args[1].reg()
            let r2 = v.args[2].reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.reg = r2
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XFIDBR => {
            when v.aux_int is {
                0 | 1 | 3 | 4 | 5 | 6 | 7 => {
                    opregregimm(s, v.op.asm(), v.reg(), v.args[0].reg(), v.aux_int)
                }
                _ => {
                    v.fatalf("invalid FIDBR mask: %v", v.aux_int)
                }
            }
        }
        ssa::OP_S390_XCPSDR => {
            let mutable p = opregreg(s, v.op.asm(), v.reg(), v.args[1].reg())
            p.reg = v.args[0].reg()
        }
        ssa::OP_S390_XWFMAXDB | ssa::OP_S390_XWFMAXSB | ssa::OP_S390_XWFMINDB | ssa::OP_S390_XWFMINSB => {
            let mutable p = opregregimm(s, v.op.asm(), v.reg(), v.args[0].reg(), 1)
            p.add_rest_source(obj::Addr { type: obj::TYPE_REG, reg: v.args[1].reg() })
        }
        ssa::OP_S390_XDIVD | ssa::OP_S390_XDIVW | ssa::OP_S390_XDIVDU | ssa::OP_S390_XDIVWU | ssa::OP_S390_XMODD | ssa::OP_S390_XMODW | ssa::OP_S390_XMODDU | ssa::OP_S390_XMODWU => {
            let dividend = v.args[0].reg()
            let divisor = v.args[1].reg()
            let mutable j: &obj::Prog = nil
            if v.op == ssa::OP_S390_XDIVD or v.op == ssa::OP_S390_XDIVW or v.op == ssa::OP_S390_XMODD or v.op == ssa::OP_S390_XMODW {
                let mutable c: &obj::Prog = nil
                c = s.prog(s390x::ACMP)
                j = s.prog(s390x::ABEQ)
                c.from.type = obj::TYPE_REG
                c.from.reg = divisor
                c.to.type = obj::TYPE_CONST
                c.to.offset = -1
                j.to.type = obj::TYPE_BRANCH
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = divisor
            p.reg = 0
            p.to.type = obj::TYPE_REG
            p.to.reg = dividend
            if j != nil {
                let mutable j2 = s.prog(s390x::ABR)
                j2.to.type = obj::TYPE_BRANCH
                let mutable n: &obj::Prog = nil
                if v.op == ssa::OP_S390_XDIVD or v.op == ssa::OP_S390_XDIVW {
                    n = s.prog(s390x::ANEG)
                    n.to.type = obj::TYPE_REG
                    n.to.reg = dividend
                } else {
                    n = s.prog(s390x::AXOR)
                    n.from.type = obj::TYPE_REG
                    n.from.reg = dividend
                    n.to.type = obj::TYPE_REG
                    n.to.reg = dividend
                }
                j.to.set_target(n)
                j2.to.set_target(s.pc())
            }
        }
        ssa::OP_S390_XAD_DCONST | ssa::OP_S390_XADD_WCONST => {
            opregregimm(s, v.op.asm(), v.reg(), v.args[0].reg(), v.aux_int)
        }
        ssa::OP_S390_XMULL_DCONST | ssa::OP_S390_XMULL_WCONST | ssa::OP_S390_XSU_BCONST | ssa::OP_S390_XSUB_WCONST | ssa::OP_S390_XAN_DCONST | ssa::OP_S390_XAND_WCONST | ssa::OP_S390_XO_RCONST | ssa::OP_S390_XOR_WCONST | ssa::OP_S390_XXO_RCONST | ssa::OP_S390_XXOR_WCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XSL_DCONST | ssa::OP_S390_XSL_WCONST | ssa::OP_S390_XSR_DCONST | ssa::OP_S390_XSR_WCONST | ssa::OP_S390_XSRA_DCONST | ssa::OP_S390_XSRA_WCONST | ssa::OP_S390_XRL_LCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            let r = v.reg()
            let r1 = v.args[0].reg()
            if r != r1 {
                p.reg = r1
            }
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_S390_XMOV_DADDRIDX => {
            let mutable r = v.args[0].reg()
            let mutable i = v.args[1].reg()
            let mutable p = s.prog(s390x::AMOVD)
            p.from.scale = 1
            if i == s390x::REGSP {
                (r, i) = (i, r)
            }
            p.from.type = obj::TYPE_ADDR
            p.from.reg = r
            p.from.index = i
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XMOV_DADDR => {
            let mutable p = s.prog(s390x::AMOVD)
            p.from.type = obj::TYPE_ADDR
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XCMP | ssa::OP_S390_XCMPW | ssa::OP_S390_XCMPU | ssa::OP_S390_XCMPWU => {
            opregreg(s, v.op.asm(), v.args[1].reg(), v.args[0].reg())
        }
        ssa::OP_S390_XFCMPS | ssa::OP_S390_XFCMP => {
            opregreg(s, v.op.asm(), v.args[1].reg(), v.args[0].reg())
        }
        ssa::OP_S390_XCM_PCONST | ssa::OP_S390_XCMP_WCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_CONST
            p.to.offset = v.aux_int
        }
        ssa::OP_S390_XCMP_UCONST | ssa::OP_S390_XCMPW_UCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_CONST
            p.to.offset = v.aux_int as uint32 as int64
        }
        ssa::OP_S390_XMOV_DCONST => {
            let x = v.reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = x
        }
        ssa::OP_S390_XFMOV_SCONST | ssa::OP_S390_XFMOV_DCONST => {
            let x = v.reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_FCONST
            p.from.val = math::float64frombits(v.aux_int as uint64)
            p.to.type = obj::TYPE_REG
            p.to.reg = x
        }
        ssa::OP_S390_XADD_WLOAD | ssa::OP_S390_XAD_DLOAD | ssa::OP_S390_XMULL_WLOAD | ssa::OP_S390_XMULL_DLOAD | ssa::OP_S390_XSUB_WLOAD | ssa::OP_S390_XSU_BLOAD | ssa::OP_S390_XAND_WLOAD | ssa::OP_S390_XAN_DLOAD | ssa::OP_S390_XOR_WLOAD | ssa::OP_S390_XO_RLOAD | ssa::OP_S390_XXOR_WLOAD | ssa::OP_S390_XXO_RLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[1].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XMOV_DLOAD | ssa::OP_S390_XMOVW_ZLOAD | ssa::OP_S390_XMOVH_ZLOAD | ssa::OP_S390_XMOVB_ZLOAD | ssa::OP_S390_XMOVDB_RLOAD | ssa::OP_S390_XMOVWB_RLOAD | ssa::OP_S390_XMOVHB_RLOAD | ssa::OP_S390_XMOV_BLOAD | ssa::OP_S390_XMOV_HLOAD | ssa::OP_S390_XMOV_WLOAD | ssa::OP_S390_XFMOV_SLOAD | ssa::OP_S390_XFMOV_DLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XMOVB_ZLOADIDX | ssa::OP_S390_XMOVH_ZLOADIDX | ssa::OP_S390_XMOVW_ZLOADIDX | ssa::OP_S390_XMOV_BLOADIDX | ssa::OP_S390_XMOV_HLOADIDX | ssa::OP_S390_XMOV_WLOADIDX | ssa::OP_S390_XMOV_DLOADIDX | ssa::OP_S390_XMOVHB_RLOADIDX | ssa::OP_S390_XMOVWB_RLOADIDX | ssa::OP_S390_XMOVDB_RLOADIDX | ssa::OP_S390_XFMOV_SLOADIDX | ssa::OP_S390_XFMOV_DLOADIDX => {
            let mutable r = v.args[0].reg()
            let mutable i = v.args[1].reg()
            if i == s390x::REGSP {
                (r, i) = (i, r)
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = r
            p.from.scale = 1
            p.from.index = i
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XMOV_BSTORE | ssa::OP_S390_XMOV_HSTORE | ssa::OP_S390_XMOV_WSTORE | ssa::OP_S390_XMOV_DSTORE | ssa::OP_S390_XMOVHB_RSTORE | ssa::OP_S390_XMOVWB_RSTORE | ssa::OP_S390_XMOVDB_RSTORE | ssa::OP_S390_XFMOV_SSTORE | ssa::OP_S390_XFMOV_DSTORE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_S390_XMOV_BSTOREIDX | ssa::OP_S390_XMOV_HSTOREIDX | ssa::OP_S390_XMOV_WSTOREIDX | ssa::OP_S390_XMOV_DSTOREIDX | ssa::OP_S390_XMOVHB_RSTOREIDX | ssa::OP_S390_XMOVWB_RSTOREIDX | ssa::OP_S390_XMOVDB_RSTOREIDX | ssa::OP_S390_XFMOV_SSTOREIDX | ssa::OP_S390_XFMOV_DSTOREIDX => {
            let mutable r = v.args[0].reg()
            let mutable i = v.args[1].reg()
            if i == s390x::REGSP {
                (r, i) = (i, r)
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = r
            p.to.scale = 1
            p.to.index = i
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_S390_XMOV_DSTORECONST | ssa::OP_S390_XMOV_WSTORECONST | ssa::OP_S390_XMOV_HSTORECONST | ssa::OP_S390_XMOV_BSTORECONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            let sc = v.aux_val_and_off()
            p.from.offset = sc.val64()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux2(&p.to, v, sc.off64())
        }
        ssa::OP_S390_XMOV_BREG | ssa::OP_S390_XMOV_HREG | ssa::OP_S390_XMOV_WREG | ssa::OP_S390_XMOVB_ZREG | ssa::OP_S390_XMOVH_ZREG | ssa::OP_S390_XMOVW_ZREG | ssa::OP_S390_XLDGR | ssa::OP_S390_XLGDR | ssa::OP_S390_XCEFBRA | ssa::OP_S390_XCDFBRA | ssa::OP_S390_XCEGBRA | ssa::OP_S390_XCDGBRA | ssa::OP_S390_XCFEBRA | ssa::OP_S390_XCFDBRA | ssa::OP_S390_XCGEBRA | ssa::OP_S390_XCGDBRA | ssa::OP_S390_XCELFBR | ssa::OP_S390_XCDLFBR | ssa::OP_S390_XCELGBR | ssa::OP_S390_XCDLGBR | ssa::OP_S390_XCLFEBR | ssa::OP_S390_XCLFDBR | ssa::OP_S390_XCLGEBR | ssa::OP_S390_XCLGDBR | ssa::OP_S390_XLDEBR | ssa::OP_S390_XLEDBR | ssa::OP_S390_XFNEG | ssa::OP_S390_XFNEGS | ssa::OP_S390_XLPDFR | ssa::OP_S390_XLNDFR => {
            opregreg(s, v.op.asm(), v.reg(), v.args[0].reg())
        }
        ssa::OP_S390_XCLEAR => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            let sc = v.aux_val_and_off()
            p.from.offset = sc.val64()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux2(&p.to, v, sc.off64())
        }
        ssa::OP_COPY => {
            if v.type.is_memory() {
                return
            }
            let x = v.args[0].reg()
            let y = v.reg()
            if x != y {
                opregreg(s, move_by_type(v.type), y, x)
            }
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
        ssa::OP_ARG_INT_REG | ssa::OP_ARG_FLOAT_REG => {
            for a in v.block.func.reg_args {
                let addr = ssagen::spill_slot_addr(a, s390x::REGSP, base::ctxt.arch.arch.fixed_frame_size)
                s.func_info().add_spill(obj::RegSpill { reg: a.reg, addr: addr, unspill: load_by_type(a.type), spill: store_by_type(a.type) })
            }
            v.block.func.reg_args = nil
            ssagen::check_arg_reg(v)
        }
        ssa::OP_S390_X_LOWERED_GET_CLOSURE_PTR => {
            ssagen::check_lowered_get_closure_ptr(v)
        }
        ssa::OP_S390_X_LOWERED_ROUND32_F | ssa::OP_S390_X_LOWERED_ROUND64_F => {
        }
        ssa::OP_S390_X_LOWERED_GET_G => {
            let r = v.reg()
            let mutable p = s.prog(s390x::AMOVD)
            p.from.type = obj::TYPE_REG
            p.from.reg = s390x::REGG
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_S390_X_LOWERED_GET_CALLER_SP => {
            let mutable p = s.prog(s390x::AMOVD)
            p.from.type = obj::TYPE_ADDR
            p.from.offset = -base::ctxt.arch.arch.fixed_frame_size
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_X_LOWERED_GET_CALLER_PC => {
            let mutable p = s.prog(obj::AGETCALLERPC)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XCAL_LSTATIC | ssa::OP_S390_XCAL_LCLOSURE | ssa::OP_S390_XCAL_LINTER => {
            s.call(v)
        }
        ssa::OP_S390_XCAL_LTAIL | ssa::OP_S390_XCAL_LTAILINTER => {
            s.tail_call(v)
        }
        ssa::OP_S390_X_LOWERED_WB => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.gc_write_barrier[v.aux_int - 1]
        }
        ssa::OP_S390_X_LOWERED_PANIC_BOUNDS_RR | ssa::OP_S390_X_LOWERED_PANIC_BOUNDS_RC | ssa::OP_S390_X_LOWERED_PANIC_BOUNDS_CR | ssa::OP_S390_X_LOWERED_PANIC_BOUNDS_CC => {
            let (code, signed) = (v.aux_int as ssa::BoundsKind).code()
            let mutable x_is_reg = false
            let mutable y_is_reg = false
            let mutable x_val = 0
            let mutable y_val = 0
            when v.op is {
                ssa::OP_S390_X_LOWERED_PANIC_BOUNDS_RR => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - s390x::REG_R0) as integer
                    y_is_reg = true
                    y_val = (v.args[1].reg() - s390x::REG_R0) as integer
                }
                ssa::OP_S390_X_LOWERED_PANIC_BOUNDS_RC => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - s390x::REG_R0) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        if y_val == x_val {
                            y_val = 1
                        }
                        let mutable p = s.prog(s390x::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = s390x::REG_R0 + (y_val as int16)
                    }
                }
                ssa::OP_S390_X_LOWERED_PANIC_BOUNDS_CR => {
                    y_is_reg = true
                    y_val = (v.args[0].reg() - s390x::REG_R0) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        if x_val == y_val {
                            x_val = 1
                        }
                        let mutable p = s.prog(s390x::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = s390x::REG_R0 + (x_val as int16)
                    }
                }
                ssa::OP_S390_X_LOWERED_PANIC_BOUNDS_CC => {
                    let mutable c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cx
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        x_is_reg = true
                        let mutable p = s.prog(s390x::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = s390x::REG_R0 + (x_val as int16)
                    }
                    c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cy
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        y_val = 1
                        let mutable p = s.prog(s390x::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = s390x::REG_R0 + (y_val as int16)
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
        ssa::OP_S390_XFLOGR | ssa::OP_S390_XPOPCNT | ssa::OP_S390_XNEG | ssa::OP_S390_XNEGW | ssa::OP_S390_XMOVWBR | ssa::OP_S390_XMOVDBR => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XNOT | ssa::OP_S390_XNOTW => {
            v.fatalf("NOT/NOTW generated %s", v.long_string())
        }
        ssa::OP_S390_X_SUM_BYTES2 | ssa::OP_S390_X_SUM_BYTES4 | ssa::OP_S390_X_SUM_BYTES8 => {
            v.fatalf("SumBytes generated %s", v.long_string())
        }
        ssa::OP_S390_XLOCGR => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = assert_as<s390x::CCMask>(v.aux) as int64
            p.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XFSQRTS | ssa::OP_S390_XFSQRT => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_S390_XLTDBR | ssa::OP_S390_XLTEBR => {
            opregreg(s, v.op.asm(), v.args[0].reg(), v.args[0].reg())
        }
        ssa::OP_S390_X_INVERT_FLAGS => {
            v.fatalf("InvertFlags should never make it to codegen %v", v.long_string())
        }
        ssa::OP_S390_X_FLAG_EQ | ssa::OP_S390_X_FLAG_LT | ssa::OP_S390_X_FLAG_GT | ssa::OP_S390_X_FLAG_OV => {
            v.fatalf("Flag* ops should never make it to codegen %v", v.long_string())
        }
        ssa::OP_S390_X_ADD_TUPLE_FIRST32 | ssa::OP_S390_X_ADD_TUPLE_FIRST64 => {
            v.fatalf("AddTupleFirst* should never make it to codegen %v", v.long_string())
        }
        ssa::OP_S390_X_LOWERED_NIL_CHECK => {
            let mutable p = s.prog(s390x::AMOVBZ)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = s390x::REGTMP
            if logopt::enabled() {
                logopt::log_opt(v.pos, "nilcheck", "genssa", v.block.func.name)
            }
            if base::debug.nil_val != 0 and v.pos.lico.line() > 1 {
                base::warnf_at(v.pos, "generated nil check")
            }
        }
        ssa::OP_S390_XMVC => {
            let vo = v.aux_val_and_off()
            let mutable p = s.prog(s390x::AMVC)
            p.from.type = obj::TYPE_CONST
            p.from.offset = vo.val64()
            p.add_rest_source(obj::Addr { type: obj::TYPE_MEM, reg: v.args[1].reg(), offset: vo.off64() })
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.to.offset = vo.off64()
        }
        ssa::OP_S390_XSTMG2 | ssa::OP_S390_XSTMG3 | ssa::OP_S390_XSTMG4 | ssa::OP_S390_XSTM2 | ssa::OP_S390_XSTM3 | ssa::OP_S390_XSTM4 => {
            {
                let mutable i = 2
                while i < v.args.length() - 1 {
                    if v.args[i].reg() != v.args[i - 1].reg() + 1 {
                        v.fatalf("invalid store multiple %s", v.long_string())
                    }
                    i += 1
                }
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.reg = v.args[v.args.length() - 2].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_S390_X_LOWERED_MOVE => {
            let mutable mvc = s.prog(s390x::AMVC)
            mvc.from.type = obj::TYPE_CONST
            mvc.from.offset = 256
            mvc.add_rest_source(obj::Addr { type: obj::TYPE_MEM, reg: v.args[1].reg() })
            mvc.to.type = obj::TYPE_MEM
            mvc.to.reg = v.args[0].reg()
            {
                let mutable i = 0
                while i < 2 {
                    let mutable movd = s.prog(s390x::AMOVD)
                    movd.from.type = obj::TYPE_ADDR
                    movd.from.reg = v.args[i].reg()
                    movd.from.offset = 256
                    movd.to.type = obj::TYPE_REG
                    movd.to.reg = v.args[i].reg()
                    i += 1
                }
            }
            let mutable cmpu = s.prog(s390x::ACMPU)
            cmpu.from.reg = v.args[1].reg()
            cmpu.from.type = obj::TYPE_REG
            cmpu.to.reg = v.args[2].reg()
            cmpu.to.type = obj::TYPE_REG
            let mutable bne = s.prog(s390x::ABLT)
            bne.to.type = obj::TYPE_BRANCH
            bne.to.set_target(mvc)
            if v.aux_int > 0 {
                let mutable mvc = s.prog(s390x::AMVC)
                mvc.from.type = obj::TYPE_CONST
                mvc.from.offset = v.aux_int
                mvc.add_rest_source(obj::Addr { type: obj::TYPE_MEM, reg: v.args[1].reg() })
                mvc.to.type = obj::TYPE_MEM
                mvc.to.reg = v.args[0].reg()
            }
        }
        ssa::OP_S390_X_LOWERED_ZERO => {
            let mutable clear = s.prog(s390x::ACLEAR)
            clear.from.type = obj::TYPE_CONST
            clear.from.offset = 256
            clear.to.type = obj::TYPE_MEM
            clear.to.reg = v.args[0].reg()
            let mutable movd = s.prog(s390x::AMOVD)
            movd.from.type = obj::TYPE_ADDR
            movd.from.reg = v.args[0].reg()
            movd.from.offset = 256
            movd.to.type = obj::TYPE_REG
            movd.to.reg = v.args[0].reg()
            let mutable cmpu = s.prog(s390x::ACMPU)
            cmpu.from.reg = v.args[0].reg()
            cmpu.from.type = obj::TYPE_REG
            cmpu.to.reg = v.args[1].reg()
            cmpu.to.type = obj::TYPE_REG
            let mutable bne = s.prog(s390x::ABLT)
            bne.to.type = obj::TYPE_BRANCH
            bne.to.set_target(clear)
            if v.aux_int > 0 {
                let mutable clear = s.prog(s390x::ACLEAR)
                clear.from.type = obj::TYPE_CONST
                clear.from.offset = v.aux_int
                clear.to.type = obj::TYPE_MEM
                clear.to.reg = v.args[0].reg()
            }
        }
        ssa::OP_S390_XMOVB_ZATOMICLOAD | ssa::OP_S390_XMOVW_ZATOMICLOAD | ssa::OP_S390_XMOV_DATOMICLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_S390_XMOV_BATOMICSTORE | ssa::OP_S390_XMOV_WATOMICSTORE | ssa::OP_S390_XMOV_DATOMICSTORE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_S390_XLAN | ssa::OP_S390_XLAO => {
            let mutable op = s.prog(v.op.asm())
            op.from.type = obj::TYPE_REG
            op.from.reg = v.args[1].reg()
            op.reg = s390x::REGTMP
            op.to.type = obj::TYPE_MEM
            op.to.reg = v.args[0].reg()
        }
        ssa::OP_S390_XLA_NFLOOR | ssa::OP_S390_XLA_OFLOOR => {
            let r = v.args[0].reg()
            let mutable ptr = s.prog(s390x::AANDW)
            ptr.from.type = obj::TYPE_CONST
            ptr.from.offset = 0xfffffffc
            ptr.to.type = obj::TYPE_REG
            ptr.to.reg = r
            let mutable op = s.prog(v.op.asm())
            op.from.type = obj::TYPE_REG
            op.from.reg = v.args[1].reg()
            op.reg = r
            op.to.type = obj::TYPE_MEM
            op.to.reg = r
        }
        ssa::OP_S390_XLAA | ssa::OP_S390_XLAAG => {
            let mutable p = s.prog(v.op.asm())
            p.reg = v.reg0()
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_S390_X_LOWERED_ATOMIC_CAS32 | ssa::OP_S390_X_LOWERED_ATOMIC_CAS64 => {
            let mutable cs = s.prog(v.op.asm())
            cs.from.type = obj::TYPE_REG
            cs.from.reg = v.args[1].reg()
            cs.reg = v.args[2].reg()
            cs.to.type = obj::TYPE_MEM
            cs.to.reg = v.args[0].reg()
            ssagen::add_aux(&cs.to, v)
            let mutable movd = s.prog(s390x::AMOVD)
            movd.from.type = obj::TYPE_CONST
            movd.from.offset = 0
            movd.to.type = obj::TYPE_REG
            movd.to.reg = v.reg0()
            let mutable bne = s.prog(s390x::ABNE)
            bne.to.type = obj::TYPE_BRANCH
            movd = s.prog(s390x::AMOVD)
            movd.from.type = obj::TYPE_CONST
            movd.from.offset = 1
            movd.to.type = obj::TYPE_REG
            movd.to.reg = v.reg0()
            let nop = s.prog(obj::ANOP)
            bne.to.set_target(nop)
        }
        ssa::OP_S390_X_LOWERED_ATOMIC_EXCHANGE32 | ssa::OP_S390_X_LOWERED_ATOMIC_EXCHANGE64 => {
            let mutable load = s.prog(load_by_type(v.type.field_type(0)))
            load.from.type = obj::TYPE_MEM
            load.from.reg = v.args[0].reg()
            load.to.type = obj::TYPE_REG
            load.to.reg = v.reg0()
            ssagen::add_aux(&load.from, v)
            let mutable cs = s.prog(v.op.asm())
            cs.from.type = obj::TYPE_REG
            cs.from.reg = v.reg0()
            cs.reg = v.args[1].reg()
            cs.to.type = obj::TYPE_MEM
            cs.to.reg = v.args[0].reg()
            ssagen::add_aux(&cs.to, v)
            let mutable bne = s.prog(s390x::ABNE)
            bne.to.type = obj::TYPE_BRANCH
            bne.to.set_target(cs)
        }
        ssa::OP_S390_XSYNC => {
            s.prog(s390x::ASYNC)
        }
        ssa::OP_CLOBBER | ssa::OP_CLOBBER_REG => {
        }
        _ => {
            v.fatalf("genValue not implemented: %s", v.long_string())
        }
    }
}

function block_asm(mutable b: &ssa::Block) -> obj::As {
    when b.kind is {
        ssa::BLOCK_S390_XBRC => {
            return s390x::ABRC
        }
        ssa::BLOCK_S390_XCRJ => {
            return s390x::ACRJ
        }
        ssa::BLOCK_S390_XCGRJ => {
            return s390x::ACGRJ
        }
        ssa::BLOCK_S390_XCLRJ => {
            return s390x::ACLRJ
        }
        ssa::BLOCK_S390_XCLGRJ => {
            return s390x::ACLGRJ
        }
        ssa::BLOCK_S390_XCIJ => {
            return s390x::ACIJ
        }
        ssa::BLOCK_S390_XCGIJ => {
            return s390x::ACGIJ
        }
        ssa::BLOCK_S390_XCLIJ => {
            return s390x::ACLIJ
        }
        ssa::BLOCK_S390_XCLGIJ => {
            return s390x::ACLGIJ
        }
    }
    b.fatalf("blockAsm not implemented: %s", b.long_string())
    panic("unreachable")
}

function ssa_gen_block(mutable s: &ssagen::State, mutable b: &ssa::Block, next: &ssa::Block) {
    when b.kind is {
        ssa::BLOCK_PLAIN | ssa::BLOCK_DEFER => {
            if b.succs[0].block() != next {
                let mutable p = s.prog(s390x::ABR)
                p.to.type = obj::TYPE_BRANCH
                s.branches = s.branches.appending(ssagen::Branch { p: p, b: b.succs[0].block() })
            }
            return
        }
        ssa::BLOCK_EXIT | ssa::BLOCK_RET_JMP => {
            return
        }
        ssa::BLOCK_RET => {
            s.prog(obj::ARET)
            return
        }
    }
    let mutable succs: [&ssa::Block; 2] = [b.succs[0].block(), b.succs[1].block()]
    let mutable mask = assert_as<s390x::CCMask>(b.aux)
    if next == succs[0] {
        (succs[0], succs[1]) = (succs[1], succs[0])
        mask = mask.inverse()
    }
    let mutable p = s.br(block_asm(b), succs[0])
    when b.kind is {
        ssa::BLOCK_S390_XBRC => {
            p.from.type = obj::TYPE_CONST
            p.from.offset = mask as int64
        }
        ssa::BLOCK_S390_XCGRJ | ssa::BLOCK_S390_XCRJ | ssa::BLOCK_S390_XCLGRJ | ssa::BLOCK_S390_XCLRJ => {
            p.from.type = obj::TYPE_CONST
            p.from.offset = (mask & s390x::NOT_UNORDERED) as int64
            p.reg = b.controls[0].reg()
            p.add_rest_source_reg(b.controls[1].reg())
        }
        ssa::BLOCK_S390_XCGIJ | ssa::BLOCK_S390_XCIJ => {
            p.from.type = obj::TYPE_CONST
            p.from.offset = (mask & s390x::NOT_UNORDERED) as int64
            p.reg = b.controls[0].reg()
            p.add_rest_source_const(b.aux_int as int8 as int64)
        }
        ssa::BLOCK_S390_XCLGIJ | ssa::BLOCK_S390_XCLIJ => {
            p.from.type = obj::TYPE_CONST
            p.from.offset = (mask & s390x::NOT_UNORDERED) as int64
            p.reg = b.controls[0].reg()
            p.add_rest_source_const(b.aux_int as uint8 as int64)
        }
        _ => {
            b.fatalf("branch not implemented: %s", b.long_string())
        }
    }
    if next != succs[1] {
        s.br(s390x::ABR, succs[1])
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
