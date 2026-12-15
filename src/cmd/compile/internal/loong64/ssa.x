// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/loong64/ssa.x
module loong64

import math
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.objw
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.loong64
import internal.abi

// is_f_preg reports whether r is an FP register.
function is_f_preg(r: int16) -> boolean {
    return loong64::REG_F0 <= r and r <= loong64::REG_F31
}

// load_by_type returns the load instruction of the given type.
function load_by_type(mutable t: &types::Type, r: int16) -> obj::As {
    if is_f_preg(r) {
        if t.size() == 4 {
            return loong64::AMOVF
        } else {
            return loong64::AMOVD
        }
    } else {
        when t.size() is {
            1 => {
                if t.is_signed() {
                    return loong64::AMOVB
                } else {
                    return loong64::AMOVBU
                }
            }
            2 => {
                if t.is_signed() {
                    return loong64::AMOVH
                } else {
                    return loong64::AMOVHU
                }
            }
            4 => {
                if t.is_signed() {
                    return loong64::AMOVW
                } else {
                    return loong64::AMOVWU
                }
            }
            8 => {
                return loong64::AMOVV
            }
        }
    }
    panic("bad load type")
}

// store_by_type returns the store instruction of the given type.
function store_by_type(mutable t: &types::Type, r: int16) -> obj::As {
    if is_f_preg(r) {
        if t.size() == 4 {
            return loong64::AMOVF
        } else {
            return loong64::AMOVD
        }
    } else {
        when t.size() is {
            1 => {
                return loong64::AMOVB
            }
            2 => {
                return loong64::AMOVH
            }
            4 => {
                return loong64::AMOVW
            }
            8 => {
                return loong64::AMOVV
            }
        }
    }
    panic("bad store type")
}

// largest_move returns the largest move instruction possible and its size,
// given the alignment of the total size of the move.
// e.g., a 16-byte move may use MOVV, but an 11-byte move must use MOVB.
// Note that the moves may not be on naturally aligned addresses depending on
// the source and destination.
// This matches the calculation in ssa.moveSize.
function largest_move(alignment: int64) -> (obj::As, int64) {
    when {
        alignment % 8 == 0 => {
            return (loong64::AMOVV, 8)
        }
        alignment % 4 == 0 => {
            return (loong64::AMOVW, 4)
        }
        alignment % 2 == 0 => {
            return (loong64::AMOVH, 2)
        }
        _ => {
            return (loong64::AMOVB, 1)
        }
    }
}

function ssa_gen_value(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    when v.op is {
        ssa::OP_COPY | ssa::OP_LOONG64_MOV_VREG => {
            if v.type.is_memory() {
                return
            }
            let x = v.args[0].reg()
            let y = v.reg()
            if x == y {
                return
            }
            let mutable as = loong64::AMOVV
            if is_f_preg(x) and is_f_preg(y) {
                as = loong64::AMOVD
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_REG
            p.from.reg = x
            p.to.type = obj::TYPE_REG
            p.to.reg = y
        }
        ssa::OP_LOONG64_MOV_VNOP | ssa::OP_LOONG64_ZERO | ssa::OP_LOONG64_LOWERED_ROUND32_F | ssa::OP_LOONG64_LOWERED_ROUND64_F => {
        }
        ssa::OP_LOAD_REG => {
            if v.type.is_flags() {
                v.fatalf("load flags not implemented: %v", v.long_string())
                return
            }
            let r = v.reg()
            let mutable p = s.prog(load_by_type(v.type, r))
            ssagen::addr_auto(&p.from, v.args[0])
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_STORE_REG => {
            if v.type.is_flags() {
                v.fatalf("store flags not implemented: %v", v.long_string())
                return
            }
            let r = v.args[0].reg()
            let mutable p = s.prog(store_by_type(v.type, r))
            p.from.type = obj::TYPE_REG
            p.from.reg = r
            ssagen::addr_auto(&p.to, v)
        }
        ssa::OP_ARG_INT_REG | ssa::OP_ARG_FLOAT_REG => {
            for a in v.block.func.reg_args {
                let addr = ssagen::spill_slot_addr(a, loong64::REGSP, base::ctxt.arch.arch.fixed_frame_size)
                s.func_info().add_spill(obj::RegSpill { reg: a.reg, addr: addr, unspill: load_by_type(a.type, a.reg), spill: store_by_type(a.type, a.reg) })
            }
            v.block.func.reg_args = nil
            ssagen::check_arg_reg(v)
        }
        ssa::OP_LOONG64_ADDV | ssa::OP_LOONG64_SUBV | ssa::OP_LOONG64_AND | ssa::OP_LOONG64_OR | ssa::OP_LOONG64_XOR | ssa::OP_LOONG64_NOR | ssa::OP_LOONG64_ANDN | ssa::OP_LOONG64_ORN | ssa::OP_LOONG64_SLL | ssa::OP_LOONG64_SLLV | ssa::OP_LOONG64_SRL | ssa::OP_LOONG64_SRLV | ssa::OP_LOONG64_SRA | ssa::OP_LOONG64_SRAV | ssa::OP_LOONG64_ROTR | ssa::OP_LOONG64_ROTRV | ssa::OP_LOONG64_ADDF | ssa::OP_LOONG64_ADDD | ssa::OP_LOONG64_SUBF | ssa::OP_LOONG64_SUBD | ssa::OP_LOONG64_MULF | ssa::OP_LOONG64_MULD | ssa::OP_LOONG64_DIVF | ssa::OP_LOONG64_DIVD | ssa::OP_LOONG64_MULV | ssa::OP_LOONG64_MULHV | ssa::OP_LOONG64_MULHVU | ssa::OP_LOONG64_MULH | ssa::OP_LOONG64_MULHU | ssa::OP_LOONG64_DIVV | ssa::OP_LOONG64_REMV | ssa::OP_LOONG64_DIVVU | ssa::OP_LOONG64_REMVU | ssa::OP_LOONG64_MULWVW | ssa::OP_LOONG64_MULWVWU | ssa::OP_LOONG64_FCOPYSGD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_BSTRPICKV | ssa::OP_LOONG64_BSTRPICKW => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            if v.op == ssa::OP_LOONG64_BSTRPICKW {
                p.from.offset = v.aux_int >> 5
                p.add_rest_source_const(v.aux_int & 0x1f)
            } else {
                p.from.offset = v.aux_int >> 6
                p.add_rest_source_const(v.aux_int & 0x3f)
            }
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_FMINF | ssa::OP_LOONG64_FMIND | ssa::OP_LOONG64_FMAXF | ssa::OP_LOONG64_FMAXD => {
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg()
            let mutable add = loong64::AADDD
            let mutable fcmp = loong64::ACMPEQD
            if v.op == ssa::OP_LOONG64_FMINF or v.op == ssa::OP_LOONG64_FMAXF {
                add = loong64::AADDF
                fcmp = loong64::ACMPEQF
            }
            let mutable p1 = s.prog(add)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r0
            p1.reg = r1
            p1.to.type = obj::TYPE_REG
            p1.to.reg = out
            let mutable p2 = s.prog(fcmp)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = r0
            p2.reg = r0
            p2.to.type = obj::TYPE_REG
            p2.to.reg = loong64::REG_FCC0
            let mutable p3 = s.prog(loong64::ABFPF)
            p3.to.type = obj::TYPE_BRANCH
            let mutable p4 = s.prog(fcmp)
            p4.from.type = obj::TYPE_REG
            p4.from.reg = r1
            p4.reg = r1
            p4.to.type = obj::TYPE_REG
            p4.to.reg = loong64::REG_FCC0
            let mutable p5 = s.prog(loong64::ABFPF)
            p5.to.type = obj::TYPE_BRANCH
            let mutable p6 = s.prog(v.op.asm())
            p6.from.type = obj::TYPE_REG
            p6.from.reg = r1
            p6.reg = r0
            p6.to.type = obj::TYPE_REG
            p6.to.reg = out
            let nop = s.prog(obj::ANOP)
            p3.to.set_target(nop)
            p5.to.set_target(nop)
        }
        ssa::OP_LOONG64_SGT | ssa::OP_LOONG64_SGTU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_ADD_VCONST | ssa::OP_LOONG64_ADDV16CONST | ssa::OP_LOONG64_SUB_VCONST | ssa::OP_LOONG64_AN_DCONST | ssa::OP_LOONG64_O_RCONST | ssa::OP_LOONG64_XO_RCONST | ssa::OP_LOONG64_SL_LCONST | ssa::OP_LOONG64_SLL_VCONST | ssa::OP_LOONG64_SR_LCONST | ssa::OP_LOONG64_SRL_VCONST | ssa::OP_LOONG64_SR_ACONST | ssa::OP_LOONG64_SRA_VCONST | ssa::OP_LOONG64_ROT_RCONST | ssa::OP_LOONG64_ROTR_VCONST | ssa::OP_LOONG64_SG_TCONST | ssa::OP_LOONG64_SGT_UCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_NO_RCONST => {
            let mutable p = s.prog(loong64::AMOVV)
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = loong64::REGTMP
            let mutable p2 = s.prog(v.op.asm())
            p2.from.type = obj::TYPE_REG
            p2.from.reg = loong64::REGTMP
            p2.reg = v.args[0].reg()
            p2.to.type = obj::TYPE_REG
            p2.to.reg = v.reg()
        }
        ssa::OP_LOONG64_MOV_VCONST => {
            let r = v.reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            if is_f_preg(r) {
                p.to.reg = loong64::REGTMP
                p = s.prog(loong64::AMOVV)
                p.from.type = obj::TYPE_REG
                p.from.reg = loong64::REGTMP
                p.to.type = obj::TYPE_REG
                p.to.reg = r
            }
        }
        ssa::OP_LOONG64_MOV_FCONST | ssa::OP_LOONG64_MOV_DCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_FCONST
            p.from.val = math::float64frombits(v.aux_int as uint64)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_CMPEQF | ssa::OP_LOONG64_CMPEQD | ssa::OP_LOONG64_CMPGEF | ssa::OP_LOONG64_CMPGED | ssa::OP_LOONG64_CMPGTF | ssa::OP_LOONG64_CMPGTD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = loong64::REG_FCC0
        }
        ssa::OP_LOONG64_FMADDF | ssa::OP_LOONG64_FMADDD | ssa::OP_LOONG64_FMSUBF | ssa::OP_LOONG64_FMSUBD | ssa::OP_LOONG64_FNMADDF | ssa::OP_LOONG64_FNMADDD | ssa::OP_LOONG64_FNMSUBF | ssa::OP_LOONG64_FNMSUBD => {
            let mutable p = s.prog(v.op.asm())
            let r = v.reg()
            let x = v.args[0].reg()
            let y = v.args[1].reg()
            let z = v.args[2].reg()
            p.from.type = obj::TYPE_REG
            p.from.reg = z
            p.reg = y
            p.add_rest_source_reg(x)
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_LOONG64_MOV_VADDR => {
            let mutable p = s.prog(loong64::AMOVV)
            p.from.type = obj::TYPE_ADDR
            p.from.reg = v.args[0].reg()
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
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_MOV_BLOADIDX | ssa::OP_LOONG64_MOVB_ULOADIDX | ssa::OP_LOONG64_MOV_HLOADIDX | ssa::OP_LOONG64_MOVH_ULOADIDX | ssa::OP_LOONG64_MOV_WLOADIDX | ssa::OP_LOONG64_MOVW_ULOADIDX | ssa::OP_LOONG64_MOV_VLOADIDX | ssa::OP_LOONG64_MOV_FLOADIDX | ssa::OP_LOONG64_MOV_DLOADIDX => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.name = obj::NAME_NONE
            p.from.reg = v.args[0].reg()
            p.from.index = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_MOV_BSTOREIDX | ssa::OP_LOONG64_MOV_HSTOREIDX | ssa::OP_LOONG64_MOV_WSTOREIDX | ssa::OP_LOONG64_MOV_VSTOREIDX | ssa::OP_LOONG64_MOV_FSTOREIDX | ssa::OP_LOONG64_MOV_DSTOREIDX => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_NONE
            p.to.reg = v.args[0].reg()
            p.to.index = v.args[1].reg()
        }
        ssa::OP_LOONG64_MOV_BLOAD | ssa::OP_LOONG64_MOVB_ULOAD | ssa::OP_LOONG64_MOV_HLOAD | ssa::OP_LOONG64_MOVH_ULOAD | ssa::OP_LOONG64_MOV_WLOAD | ssa::OP_LOONG64_MOVW_ULOAD | ssa::OP_LOONG64_MOV_VLOAD | ssa::OP_LOONG64_MOV_FLOAD | ssa::OP_LOONG64_MOV_DLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_MOV_BSTORE | ssa::OP_LOONG64_MOV_HSTORE | ssa::OP_LOONG64_MOV_WSTORE | ssa::OP_LOONG64_MOV_VSTORE | ssa::OP_LOONG64_MOV_FSTORE | ssa::OP_LOONG64_MOV_DSTORE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_LOONG64_MOV_BREG | ssa::OP_LOONG64_MOVB_UREG | ssa::OP_LOONG64_MOV_HREG | ssa::OP_LOONG64_MOVH_UREG | ssa::OP_LOONG64_MOV_WREG | ssa::OP_LOONG64_MOVW_UREG => {
            let mutable a = v.args[0]
            while a.op == ssa::OP_COPY or a.op == ssa::OP_LOONG64_MOV_VREG {
                a = a.args[0]
            }
            if a.op == ssa::OP_LOAD_REG and loong64::REG_R0 <= a.reg() and a.reg() <= loong64::REG_R31 {
                let mutable t = a.type
                when {
                    v.op == ssa::OP_LOONG64_MOV_BREG and t.size() == 1 and t.is_signed() | v.op == ssa::OP_LOONG64_MOVB_UREG and t.size() == 1 and not t.is_signed() | v.op == ssa::OP_LOONG64_MOV_HREG and t.size() == 2 and t.is_signed() | v.op == ssa::OP_LOONG64_MOVH_UREG and t.size() == 2 and not t.is_signed() | v.op == ssa::OP_LOONG64_MOV_WREG and t.size() == 4 and t.is_signed() | v.op == ssa::OP_LOONG64_MOVW_UREG and t.size() == 4 and not t.is_signed() => {
                        if v.reg() == v.args[0].reg() {
                            return
                        }
                        let mutable p = s.prog(loong64::AMOVV)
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
            {
                let mutable p = s.prog(v.op.asm())
                p.from.type = obj::TYPE_REG
                p.from.reg = v.args[0].reg()
                p.to.type = obj::TYPE_REG
                p.to.reg = v.reg()
            }
        }
        ssa::OP_LOONG64_MOVWF | ssa::OP_LOONG64_MOVWD | ssa::OP_LOONG64_TRUNCFW | ssa::OP_LOONG64_TRUNCDW | ssa::OP_LOONG64_MOVVF | ssa::OP_LOONG64_MOVVD | ssa::OP_LOONG64_TRUNCFV | ssa::OP_LOONG64_TRUNCDV | ssa::OP_LOONG64_MOVFD | ssa::OP_LOONG64_MOVDF | ssa::OP_LOONG64_MOV_WFPGP | ssa::OP_LOONG64_MOV_WGPFP | ssa::OP_LOONG64_MOV_VFPGP | ssa::OP_LOONG64_MOV_VGPFP | ssa::OP_LOONG64_NEGF | ssa::OP_LOONG64_NEGD | ssa::OP_LOONG64_CLZW | ssa::OP_LOONG64_CLZV | ssa::OP_LOONG64_CTZW | ssa::OP_LOONG64_CTZV | ssa::OP_LOONG64_SQRTD | ssa::OP_LOONG64_SQRTF | ssa::OP_LOONG64_REVB2_H | ssa::OP_LOONG64_REVB2_W | ssa::OP_LOONG64_REVB4_H | ssa::OP_LOONG64_REVBV | ssa::OP_LOONG64_BITREV4_B | ssa::OP_LOONG64_BITREVW | ssa::OP_LOONG64_BITREVV | ssa::OP_LOONG64_ABSF | ssa::OP_LOONG64_ABSD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_VPCNT64 | ssa::OP_LOONG64_VPCNT32 | ssa::OP_LOONG64_VPCNT16 | ssa::OP_LOONG64_FRINTND | ssa::OP_LOONG64_FRINTZD | ssa::OP_LOONG64_FRINTPD | ssa::OP_LOONG64_FRINTMD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = ((v.args[0].reg() - loong64::REG_F0) & 31) + loong64::REG_V0
            p.to.type = obj::TYPE_REG
            p.to.reg = ((v.reg() - loong64::REG_F0) & 31) + loong64::REG_V0
        }
        ssa::OP_LOONG64_NEGV => {
            let mutable p = s.prog(loong64::ASUBVU)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.reg = loong64::REGZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_LOWERED_ZERO => {
            let ptr_reg = v.args[0].reg()
            let mutable n = v.aux_int
            if n < 16 {
                v.fatalf("Zero too small %d", n)
            }
            let mutable off: int64 = 0
            while n >= 8 {
                zero8(s, ptr_reg, off)
                off += 8
                n -= 8
            }
            if n != 0 {
                zero8(s, ptr_reg, off + n - 8)
            }
        }
        ssa::OP_LOONG64_LOWERED_ZERO_LOOP => {
            let ptr_reg = v.args[0].reg()
            let end_reg = v.reg_tmp()
            let flag_reg = loong64::REGTMP as int16
            let mutable off: int64 = 0
            let mutable n = v.aux_int
            let loop_size = 64 as int64
            if n < 3 * loop_size {
                v.fatalf("ZeroLoop size too small %d", n)
            }
            let mutable p1 = s.prog(loong64::AADDV)
            p1.from.type = obj::TYPE_CONST
            p1.from.offset = n - n % loop_size
            p1.reg = ptr_reg
            p1.to.type = obj::TYPE_REG
            p1.to.reg = end_reg
            let mutable p2 = s.prog(loong64::AMOVBU)
            p2.from.type = obj::TYPE_MEM
            p2.from.name = obj::NAME_EXTERN
            p2.from.sym = ir::syms.loong64_has_lsx
            p2.to.type = obj::TYPE_REG
            p2.to.reg = flag_reg
            let mutable p3 = s.prog(loong64::ABNE)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = flag_reg
            p3.to.type = obj::TYPE_BRANCH
            {
                off = 0
                while off < loop_size {
                    zero8(s, ptr_reg, off)
                    off += 8
                }
            }
            let mutable p4 = s.prog(loong64::AADDV)
            p4.from.type = obj::TYPE_CONST
            p4.from.offset = loop_size
            p4.to.type = obj::TYPE_REG
            p4.to.reg = ptr_reg
            let mutable p5 = s.prog(loong64::ABNE)
            p5.from.type = obj::TYPE_REG
            p5.from.reg = end_reg
            p5.reg = ptr_reg
            p5.to.type = obj::TYPE_BRANCH
            p5.to.set_target(p3.link)
            let mutable p6 = s.prog(obj::AJMP)
            p6.to.type = obj::TYPE_BRANCH
            let mutable p7 = s.prog(loong64::AVXORV)
            p7.from.type = obj::TYPE_REG
            p7.from.reg = loong64::REG_V31
            p7.to.type = obj::TYPE_REG
            p7.to.reg = loong64::REG_V31
            p3.to.set_target(p7)
            {
                off = 0
                while off < loop_size {
                    zero16(s, loong64::REG_V31, ptr_reg, off)
                    off += 16
                }
            }
            let mutable p8 = s.prog(loong64::AADDV)
            p8.from.type = obj::TYPE_CONST
            p8.from.offset = loop_size
            p8.to.type = obj::TYPE_REG
            p8.to.reg = ptr_reg
            let mutable p9 = s.prog(loong64::ABNE)
            p9.from.type = obj::TYPE_REG
            p9.from.reg = end_reg
            p9.reg = ptr_reg
            p9.to.type = obj::TYPE_BRANCH
            p9.to.set_target(p7.link)
            let p10 = s.prog(obj::ANOP)
            p6.to.set_target(p10)
            n %= loop_size
            {
                off = 0
                while n >= 8 {
                    zero8(s, ptr_reg, off)
                    n -= 8
                    off += 8
                }
            }
            if n != 0 {
                zero8(s, ptr_reg, off + n - 8)
            }
        }
        ssa::OP_LOONG64_LOWERED_MOVE => {
            let dst_reg = v.args[0].reg()
            let src_reg = v.args[1].reg()
            if dst_reg == src_reg {
                break
            }
            let tmp_reg = loong64::REG_R23 as int16
            let mutable n = v.aux_int
            if n < 16 {
                v.fatalf("Move too small %d", n)
            }
            let mutable off: int64 = 0
            while n >= 8 {
                move8(s, src_reg, dst_reg, tmp_reg, off)
                off += 8
                n -= 8
            }
            if n != 0 {
                move8(s, src_reg, dst_reg, tmp_reg, off + n - 8)
            }
        }
        ssa::OP_LOONG64_LOWERED_MOVE_LOOP => {
            let dst_reg = v.args[0].reg()
            let src_reg = v.args[1].reg()
            if dst_reg == src_reg {
                break
            }
            let src_end_reg = loong64::REG_R23 as int16
            let tmp_reg = loong64::REG_R24 as int16
            let mutable off: int64 = 0
            let mutable n = v.aux_int
            let loop_size = 64 as int64
            if n < 3 * loop_size {
                v.fatalf("MoveLoop size too small %d", n)
            }
            let mutable p1 = s.prog(loong64::AADDV)
            p1.from.type = obj::TYPE_CONST
            p1.from.offset = n - n % loop_size
            p1.reg = src_reg
            p1.to.type = obj::TYPE_REG
            p1.to.reg = src_end_reg
            {
                off = 0
                while off < loop_size {
                    move8(s, src_reg, dst_reg, tmp_reg, off)
                    off += 8
                }
            }
            let mutable p2 = s.prog(loong64::AADDV)
            p2.from.type = obj::TYPE_CONST
            p2.from.offset = loop_size
            p2.to.type = obj::TYPE_REG
            p2.to.reg = src_reg
            let mutable p3 = s.prog(loong64::AADDV)
            p3.from.type = obj::TYPE_CONST
            p3.from.offset = loop_size
            p3.to.type = obj::TYPE_REG
            p3.to.reg = dst_reg
            let mutable p4 = s.prog(loong64::ABNE)
            p4.from.type = obj::TYPE_REG
            p4.from.reg = src_end_reg
            p4.reg = src_reg
            p4.to.type = obj::TYPE_BRANCH
            p4.to.set_target(p1.link)
            n %= loop_size
            {
                off = 0
                while n >= 8 {
                    move8(s, src_reg, dst_reg, tmp_reg, off)
                    n -= 8
                    off += 8
                }
            }
            if n != 0 {
                move8(s, src_reg, dst_reg, tmp_reg, off + n - 8)
            }
        }
        ssa::OP_LOONG64_CAL_LSTATIC | ssa::OP_LOONG64_CAL_LCLOSURE | ssa::OP_LOONG64_CAL_LINTER => {
            s.call(v)
        }
        ssa::OP_LOONG64_CAL_LTAIL | ssa::OP_LOONG64_CAL_LTAILINTER => {
            s.tail_call(v)
        }
        ssa::OP_LOONG64_LOWERED_WB => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.gc_write_barrier[v.aux_int - 1]
        }
        ssa::OP_LOONG64_LOWERED_PUB_BARRIER => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = 0x1A
        }
        ssa::OP_LOONG64_LOWERED_PANIC_BOUNDS_RR | ssa::OP_LOONG64_LOWERED_PANIC_BOUNDS_RC | ssa::OP_LOONG64_LOWERED_PANIC_BOUNDS_CR | ssa::OP_LOONG64_LOWERED_PANIC_BOUNDS_CC => {
            let (code, signed) = (v.aux_int as ssa::BoundsKind).code()
            let mutable x_is_reg = false
            let mutable y_is_reg = false
            let mutable x_val = 0
            let mutable y_val = 0
            when v.op is {
                ssa::OP_LOONG64_LOWERED_PANIC_BOUNDS_RR => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - loong64::REG_R4) as integer
                    y_is_reg = true
                    y_val = (v.args[1].reg() - loong64::REG_R4) as integer
                }
                ssa::OP_LOONG64_LOWERED_PANIC_BOUNDS_RC => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - loong64::REG_R4) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        if y_val == x_val {
                            y_val = 1
                        }
                        let mutable p = s.prog(loong64::AMOVV)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = loong64::REG_R4 + (y_val as int16)
                    }
                }
                ssa::OP_LOONG64_LOWERED_PANIC_BOUNDS_CR => {
                    y_is_reg = true
                    y_val = (v.args[0].reg() - loong64::REG_R4) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        x_is_reg = true
                        if x_val == y_val {
                            x_val = 1
                        }
                        let mutable p = s.prog(loong64::AMOVV)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = loong64::REG_R4 + (x_val as int16)
                    }
                }
                ssa::OP_LOONG64_LOWERED_PANIC_BOUNDS_CC => {
                    let mutable c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cx
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        x_is_reg = true
                        let mutable p = s.prog(loong64::AMOVV)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = loong64::REG_R4 + (x_val as int16)
                    }
                    c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cy
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        y_val = 1
                        let mutable p = s.prog(loong64::AMOVV)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = loong64::REG_R4 + (y_val as int16)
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
        ssa::OP_LOONG64_LOWERED_ATOMIC_LOAD8 | ssa::OP_LOONG64_LOWERED_ATOMIC_LOAD32 | ssa::OP_LOONG64_LOWERED_ATOMIC_LOAD64 => {
            let mutable as = loong64::AMOVV
            when v.op is {
                ssa::OP_LOONG64_LOWERED_ATOMIC_LOAD8 => {
                    as = loong64::AMOVB
                }
                ssa::OP_LOONG64_LOWERED_ATOMIC_LOAD32 => {
                    as = loong64::AMOVW
                }
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
            let mutable p1 = s.prog(loong64::ADBAR)
            p1.from.type = obj::TYPE_CONST
            p1.from.offset = 0x14
        }
        ssa::OP_LOONG64_LOWERED_ATOMIC_STORE8 | ssa::OP_LOONG64_LOWERED_ATOMIC_STORE32 | ssa::OP_LOONG64_LOWERED_ATOMIC_STORE64 => {
            let mutable movx = loong64::AMOVV
            when v.op is {
                ssa::OP_LOONG64_LOWERED_ATOMIC_STORE8 => {
                    movx = loong64::AMOVB
                }
                ssa::OP_LOONG64_LOWERED_ATOMIC_STORE32 => {
                    movx = loong64::AMOVW
                }
            }
            let mutable p = s.prog(loong64::ADBAR)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 0x12
            let mutable p1 = s.prog(movx)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = v.args[1].reg()
            p1.to.type = obj::TYPE_MEM
            p1.to.reg = v.args[0].reg()
            let mutable p2 = s.prog(loong64::ADBAR)
            p2.from.type = obj::TYPE_CONST
            p2.from.offset = 0x18
        }
        ssa::OP_LOONG64_LOWERED_ATOMIC_STORE8_VARIANT | ssa::OP_LOONG64_LOWERED_ATOMIC_STORE32_VARIANT | ssa::OP_LOONG64_LOWERED_ATOMIC_STORE64_VARIANT => {
            let mutable amswapx = loong64::AAMSWAPDBV
            when v.op is {
                ssa::OP_LOONG64_LOWERED_ATOMIC_STORE32_VARIANT => {
                    amswapx = loong64::AAMSWAPDBW
                }
                ssa::OP_LOONG64_LOWERED_ATOMIC_STORE8_VARIANT => {
                    amswapx = loong64::AAMSWAPDBB
                }
            }
            let mutable p = s.prog(amswapx)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.reg_to2 = loong64::REGZERO
        }
        ssa::OP_LOONG64_LOWERED_ATOMIC_EXCHANGE32 | ssa::OP_LOONG64_LOWERED_ATOMIC_EXCHANGE64 => {
            let mutable amswapx = loong64::AAMSWAPDBV
            if v.op == ssa::OP_LOONG64_LOWERED_ATOMIC_EXCHANGE32 {
                amswapx = loong64::AAMSWAPDBW
            }
            let mutable p = s.prog(amswapx)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.reg_to2 = v.reg0()
        }
        ssa::OP_LOONG64_LOWERED_ATOMIC_EXCHANGE8_VARIANT => {
            let mutable p = s.prog(loong64::AAMSWAPDBB)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.reg_to2 = v.reg0()
        }
        ssa::OP_LOONG64_LOWERED_ATOMIC_ADD32 | ssa::OP_LOONG64_LOWERED_ATOMIC_ADD64 => {
            let mutable amaddx = loong64::AAMADDDBV
            let addx = loong64::AADDV
            if v.op == ssa::OP_LOONG64_LOWERED_ATOMIC_ADD32 {
                amaddx = loong64::AAMADDDBW
            }
            let mutable p = s.prog(amaddx)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.reg_to2 = v.reg0()
            let mutable p1 = s.prog(addx)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = v.args[1].reg()
            p1.reg = v.reg0()
            p1.to.type = obj::TYPE_REG
            p1.to.reg = v.reg0()
        }
        ssa::OP_LOONG64_LOWERED_ATOMIC_CAS32 | ssa::OP_LOONG64_LOWERED_ATOMIC_CAS64 => {
            let mutable ll = loong64::ALLV
            let mutable sc = loong64::ASCV
            if v.op == ssa::OP_LOONG64_LOWERED_ATOMIC_CAS32 {
                ll = loong64::ALL
                sc = loong64::ASC
            }
            let mutable p = s.prog(loong64::AMOVV)
            p.from.type = obj::TYPE_REG
            p.from.reg = loong64::REGZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
            let mutable p1 = s.prog(loong64::ADBAR)
            p1.from.type = obj::TYPE_CONST
            p1.from.offset = 0x14
            let mutable p2 = s.prog(ll)
            p2.from.type = obj::TYPE_MEM
            p2.from.reg = v.args[0].reg()
            p2.to.type = obj::TYPE_REG
            p2.to.reg = loong64::REGTMP
            let mutable p3 = s.prog(loong64::ABNE)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = v.args[1].reg()
            p3.reg = loong64::REGTMP
            p3.to.type = obj::TYPE_BRANCH
            let mutable p4 = s.prog(loong64::AMOVV)
            p4.from.type = obj::TYPE_REG
            p4.from.reg = v.args[2].reg()
            p4.to.type = obj::TYPE_REG
            p4.to.reg = v.reg0()
            let mutable p5 = s.prog(sc)
            p5.from.type = obj::TYPE_REG
            p5.from.reg = v.reg0()
            p5.to.type = obj::TYPE_MEM
            p5.to.reg = v.args[0].reg()
            let mutable p6 = s.prog(loong64::ABEQ)
            p6.from.type = obj::TYPE_REG
            p6.from.reg = v.reg0()
            p6.to.type = obj::TYPE_BRANCH
            p6.to.set_target(p2)
            let mutable p7 = s.prog(loong64::ADBAR)
            p7.from.type = obj::TYPE_CONST
            p7.from.offset = 0x12
            p3.to.set_target(p7)
        }
        ssa::OP_LOONG64_LOWERED_ATOMIC_AND32 | ssa::OP_LOONG64_LOWERED_ATOMIC_OR32 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.reg_to2 = loong64::REGZERO
        }
        ssa::OP_LOONG64_LOWERED_ATOMIC_AND32VALUE | ssa::OP_LOONG64_LOWERED_ATOMIC_AND64VALUE | ssa::OP_LOONG64_LOWERED_ATOMIC_OR64VALUE | ssa::OP_LOONG64_LOWERED_ATOMIC_OR32VALUE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.reg_to2 = v.reg0()
        }
        ssa::OP_LOONG64_LOWERED_ATOMIC_CAS64_VARIANT | ssa::OP_LOONG64_LOWERED_ATOMIC_CAS32_VARIANT => {
            let mutable amcasx = loong64::AAMCASDBV
            if v.op == ssa::OP_LOONG64_LOWERED_ATOMIC_CAS32_VARIANT {
                amcasx = loong64::AAMCASDBW
            }
            let mutable p = s.prog(loong64::AMOVV)
            p.from.type = obj::TYPE_REG
            p.from.reg = loong64::REGZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
            let mutable p1 = s.prog(loong64::AMOVV)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = v.args[1].reg()
            p1.to.type = obj::TYPE_REG
            p1.to.reg = loong64::REGTMP
            let mutable p2 = s.prog(amcasx)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = v.args[2].reg()
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = v.args[0].reg()
            p2.reg_to2 = loong64::REGTMP
            let mutable p3 = s.prog(loong64::ABNE)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = v.args[1].reg()
            p3.reg = loong64::REGTMP
            p3.to.type = obj::TYPE_BRANCH
            let mutable p4 = s.prog(loong64::AMOVV)
            p4.from.type = obj::TYPE_CONST
            p4.from.offset = 0x1
            p4.to.type = obj::TYPE_REG
            p4.to.reg = v.reg0()
            let p5 = s.prog(obj::ANOP)
            p3.to.set_target(p5)
        }
        ssa::OP_LOONG64_LOWERED_NIL_CHECK => {
            let mutable p = s.prog(loong64::AMOVB)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = loong64::REGTMP
            if logopt::enabled() {
                logopt::log_opt(v.pos, "nilcheck", "genssa", v.block.func.name)
            }
            if base::debug.nil_val != 0 and v.pos.line() > 1 {
                base::warnf_at(v.pos, "generated nil check")
            }
        }
        ssa::OP_LOONG64_FP_FLAG_TRUE | ssa::OP_LOONG64_FP_FLAG_FALSE => {
            let mutable branch = loong64::ABFPF
            if v.op == ssa::OP_LOONG64_FP_FLAG_FALSE {
                branch = loong64::ABFPT
            }
            let mutable p = s.prog(loong64::AMOVV)
            p.from.type = obj::TYPE_REG
            p.from.reg = loong64::REGZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            let mutable p2 = s.prog(branch)
            p2.to.type = obj::TYPE_BRANCH
            let mutable p3 = s.prog(loong64::AMOVV)
            p3.from.type = obj::TYPE_CONST
            p3.from.offset = 1
            p3.to.type = obj::TYPE_REG
            p3.to.reg = v.reg()
            let p4 = s.prog(obj::ANOP)
            p2.to.set_target(p4)
        }
        ssa::OP_LOONG64_LOWERED_GET_CLOSURE_PTR => {
            ssagen::check_lowered_get_closure_ptr(v)
        }
        ssa::OP_LOONG64_LOWERED_GET_CALLER_SP => {
            let mutable p = s.prog(loong64::AMOVV)
            p.from.type = obj::TYPE_ADDR
            p.from.offset = -base::ctxt.arch.arch.fixed_frame_size
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_LOWERED_GET_CALLER_PC => {
            let mutable p = s.prog(obj::AGETCALLERPC)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_MASKEQZ | ssa::OP_LOONG64_MASKNEZ => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_LOONG64_PRELD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.add_rest_source_const(v.aux_int & 0x1f)
        }
        ssa::OP_LOONG64_PRELDX => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.add_rest_source_args([obj::Addr { type: obj::TYPE_CONST, offset: (v.aux_int >> 5) & 0x1fffffffff }, obj::Addr { type: obj::TYPE_CONST, offset: (v.aux_int >> 0) & 0x1f }])
        }
        ssa::OP_LOONG64_AD_DSHIFT_LLV => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[1].reg()
            p.add_rest_source_reg(v.args[0].reg())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_CLOBBER | ssa::OP_CLOBBER_REG => {
        }
        _ => {
            v.fatalf("genValue not implemented: %s", v.long_string())
        }
    }
}

let block_jump: {ssa::BlockKind: struct { asm: obj::As, invasm: obj::As }} = {
    ssa::BLOCK_LOONG64_EQZ: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABEQ, invasm: loong64::ABNE },
    ssa::BLOCK_LOONG64_NEZ: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABNE, invasm: loong64::ABEQ },
    ssa::BLOCK_LOONG64_LTZ: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABLTZ, invasm: loong64::ABGEZ },
    ssa::BLOCK_LOONG64_GEZ: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABGEZ, invasm: loong64::ABLTZ },
    ssa::BLOCK_LOONG64_LEZ: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABLEZ, invasm: loong64::ABGTZ },
    ssa::BLOCK_LOONG64_GTZ: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABGTZ, invasm: loong64::ABLEZ },
    ssa::BLOCK_LOONG64_FPT: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABFPT, invasm: loong64::ABFPF },
    ssa::BLOCK_LOONG64_FPF: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABFPF, invasm: loong64::ABFPT },
    ssa::BLOCK_LOONG64_BEQ: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABEQ, invasm: loong64::ABNE },
    ssa::BLOCK_LOONG64_BNE: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABNE, invasm: loong64::ABEQ },
    ssa::BLOCK_LOONG64_BGE: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABGE, invasm: loong64::ABLT },
    ssa::BLOCK_LOONG64_BLT: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABLT, invasm: loong64::ABGE },
    ssa::BLOCK_LOONG64_BLTU: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABLTU, invasm: loong64::ABGEU },
    ssa::BLOCK_LOONG64_BGEU: struct { asm: obj::As, invasm: obj::As } { asm: loong64::ABGEU, invasm: loong64::ABLTU },
}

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
        ssa::BLOCK_LOONG64_EQZ | ssa::BLOCK_LOONG64_NEZ | ssa::BLOCK_LOONG64_LTZ | ssa::BLOCK_LOONG64_GEZ | ssa::BLOCK_LOONG64_LEZ | ssa::BLOCK_LOONG64_GTZ | ssa::BLOCK_LOONG64_BEQ | ssa::BLOCK_LOONG64_BNE | ssa::BLOCK_LOONG64_BLT | ssa::BLOCK_LOONG64_BGE | ssa::BLOCK_LOONG64_BLTU | ssa::BLOCK_LOONG64_BGEU | ssa::BLOCK_LOONG64_FPT | ssa::BLOCK_LOONG64_FPF => {
            let jmp = block_jump[b.kind]
            let mutable p: &obj::Prog = nil
            when next is {
                b.succs[0].block() => {
                    p = s.br(jmp.invasm, b.succs[1].block())
                }
                b.succs[1].block() => {
                    p = s.br(jmp.asm, b.succs[0].block())
                }
                _ => {
                    if b.likely != ssa::BRANCH_UNLIKELY {
                        p = s.br(jmp.asm, b.succs[0].block())
                        s.br(obj::AJMP, b.succs[1].block())
                    } else {
                        p = s.br(jmp.invasm, b.succs[1].block())
                        s.br(obj::AJMP, b.succs[0].block())
                    }
                }
            }
            when b.kind is {
                ssa::BLOCK_LOONG64_BEQ | ssa::BLOCK_LOONG64_BNE | ssa::BLOCK_LOONG64_BGE | ssa::BLOCK_LOONG64_BLT | ssa::BLOCK_LOONG64_BGEU | ssa::BLOCK_LOONG64_BLTU => {
                    p.from.type = obj::TYPE_REG
                    p.from.reg = b.controls[0].reg()
                    p.reg = b.controls[1].reg()
                }
                ssa::BLOCK_LOONG64_EQZ | ssa::BLOCK_LOONG64_NEZ | ssa::BLOCK_LOONG64_LTZ | ssa::BLOCK_LOONG64_GEZ | ssa::BLOCK_LOONG64_LEZ | ssa::BLOCK_LOONG64_GTZ | ssa::BLOCK_LOONG64_FPT | ssa::BLOCK_LOONG64_FPF => {
                    if not b.controls[0].type.is_flags() {
                        p.from.type = obj::TYPE_REG
                        p.from.reg = b.controls[0].reg()
                    }
                }
            }
        }
        ssa::BLOCK_LOONG64_JUMPTABLE => {
            let mutable p = s.prog(loong64::AALSLV)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 3
            p.reg = b.controls[0].reg()
            p.add_rest_source_reg(b.controls[1].reg())
            p.to.type = obj::TYPE_REG
            p.to.reg = loong64::REGTMP
            let mutable p1 = s.prog(loong64::AMOVV)
            p1.from.type = obj::TYPE_MEM
            p1.from.reg = loong64::REGTMP
            p1.from.offset = 0
            p1.to.type = obj::TYPE_REG
            p1.to.reg = loong64::REGTMP
            let mutable p2 = s.prog(obj::AJMP)
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = loong64::REGTMP
            s.jump_tables = s.jump_tables.appending(b)
        }
        _ => {
            b.fatalf("branch not implemented: %s", b.long_string())
        }
    }
}

function load_reg_result(mutable s: &ssagen::State, f: &ssa::Func, t: &types::Type, reg: int16, mutable n: &ir::Name, off: int64) -> &obj::Prog {
    let mutable p = s.prog(load_by_type(t, reg))
    p.from.type = obj::TYPE_MEM
    p.from.name = obj::NAME_AUTO
    p.from.sym = n.linksym()
    p.from.offset = n.frame_offset() + off
    p.to.type = obj::TYPE_REG
    p.to.reg = reg
    return p
}

function spill_arg_reg(mutable pp: &objw::Progs, mutable p: &obj::Prog, f: &ssa::Func, t: &types::Type, reg: int16, mutable n: &ir::Name, off: int64) -> &obj::Prog {
    p = pp.append(p, store_by_type(t, reg), obj::TYPE_REG, reg, 0, obj::TYPE_MEM, 0, n.frame_offset() + off)
    p.to.name = obj::NAME_PARAM
    p.to.sym = n.linksym()
    p.pos = p.pos.with_not_stmt()
    return p
}

// move8 copies 8 bytes at src+off to dst+off.
function move8(mutable s: &ssagen::State, src: int16, dst: int16, tmp: int16, off: int64) {
    let mutable ld = s.prog(loong64::AMOVV)
    ld.from.type = obj::TYPE_MEM
    ld.from.reg = src
    ld.from.offset = off
    ld.to.type = obj::TYPE_REG
    ld.to.reg = tmp
    let mutable st = s.prog(loong64::AMOVV)
    st.from.type = obj::TYPE_REG
    st.from.reg = tmp
    st.to.type = obj::TYPE_MEM
    st.to.reg = dst
    st.to.offset = off
}

// zero8 zeroes 8 bytes at reg+off.
function zero8(mutable s: &ssagen::State, reg: int16, off: int64) {
    let mutable p = s.prog(loong64::AMOVV)
    p.from.type = obj::TYPE_REG
    p.from.reg = loong64::REGZERO
    p.to.type = obj::TYPE_MEM
    p.to.reg = reg
    p.to.offset = off
}

// zero16 zeroes 16 bytes at reg+off.
function zero16(mutable s: &ssagen::State, reg_zero: int16, reg_base: int16, off: int64) {
    let mutable p = s.prog(loong64::AVMOVQ)
    p.from.type = obj::TYPE_REG
    p.from.reg = reg_zero
    p.to.type = obj::TYPE_MEM
    p.to.reg = reg_base
    p.to.offset = off
}
