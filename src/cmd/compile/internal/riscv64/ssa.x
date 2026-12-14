// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/riscv64/ssa.go
module riscv64

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.objw
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.riscv
import internal.abi

// ssa_reg_to_reg maps ssa register numbers to obj register numbers.
let ssa_reg_to_reg: [int16] = [
    riscv::REG_X0, riscv::REG_X2, riscv::REG_X3, riscv::REG_X4, riscv::REG_X5, riscv::REG_X6,
    riscv::REG_X7, riscv::REG_X8, riscv::REG_X9, riscv::REG_X10, riscv::REG_X11,
    riscv::REG_X12, riscv::REG_X13, riscv::REG_X14, riscv::REG_X15, riscv::REG_X16,
    riscv::REG_X17, riscv::REG_X18, riscv::REG_X19, riscv::REG_X20, riscv::REG_X21,
    riscv::REG_X22, riscv::REG_X23, riscv::REG_X24, riscv::REG_X25, riscv::REG_X26,
    riscv::REG_X27, riscv::REG_X28, riscv::REG_X29, riscv::REG_X30, riscv::REG_X31,
    riscv::REG_F0, riscv::REG_F1, riscv::REG_F2, riscv::REG_F3, riscv::REG_F4, riscv::REG_F5,
    riscv::REG_F6, riscv::REG_F7, riscv::REG_F8, riscv::REG_F9, riscv::REG_F10, riscv::REG_F11,
    riscv::REG_F12, riscv::REG_F13, riscv::REG_F14, riscv::REG_F15, riscv::REG_F16,
    riscv::REG_F17, riscv::REG_F18, riscv::REG_F19, riscv::REG_F20, riscv::REG_F21,
    riscv::REG_F22, riscv::REG_F23, riscv::REG_F24, riscv::REG_F25, riscv::REG_F26,
    riscv::REG_F27, riscv::REG_F28, riscv::REG_F29, riscv::REG_F30, riscv::REG_F31, 0
]

function load_by_type(mutable t: &types::Type) -> obj::As {
    let width = t.size()
    if t.is_float() {
        when width is {
            4 => {
                return riscv::AMOVF
            }
            8 => {
                return riscv::AMOVD
            }
            _ => {
                base::fatalf("unknown float width for load %d in type %v", width, t)
                return 0
            }
        }
    }
    when width is {
        1 => {
            if t.is_signed() {
                return riscv::AMOVB
            } else {
                return riscv::AMOVBU
            }
        }
        2 => {
            if t.is_signed() {
                return riscv::AMOVH
            } else {
                return riscv::AMOVHU
            }
        }
        4 => {
            if t.is_signed() {
                return riscv::AMOVW
            } else {
                return riscv::AMOVWU
            }
        }
        8 => {
            return riscv::AMOV
        }
        _ => {
            base::fatalf("unknown width for load %d in type %v", width, t)
            return 0
        }
    }
}

// store_by_type returns the store instruction of the given type.
function store_by_type(mutable t: &types::Type) -> obj::As {
    let width = t.size()
    if t.is_float() {
        when width is {
            4 => {
                return riscv::AMOVF
            }
            8 => {
                return riscv::AMOVD
            }
            _ => {
                base::fatalf("unknown float width for store %d in type %v", width, t)
                return 0
            }
        }
    }
    when width is {
        1 => {
            return riscv::AMOVB
        }
        2 => {
            return riscv::AMOVH
        }
        4 => {
            return riscv::AMOVW
        }
        8 => {
            return riscv::AMOV
        }
        _ => {
            base::fatalf("unknown width for store %d in type %v", width, t)
            return 0
        }
    }
}

// largest_move returns the largest move instruction possible and its size,
// given the alignment of the total size of the move.
// e.g., a 16-byte move may use MOV, but an 11-byte move must use MOVB.
// Note that the moves may not be on naturally aligned addresses depending on
// the source and destination.
// This matches the calculation in ssa.moveSize.
function largest_move(alignment: int64) -> (obj::As, int64) {
    when {
        alignment % 8 == 0 => {
            return (riscv::AMOV, 8)
        }
        alignment % 4 == 0 => {
            return (riscv::AMOVW, 4)
        }
        alignment % 2 == 0 => {
            return (riscv::AMOVH, 2)
        }
        _ => {
            return (riscv::AMOVB, 1)
        }
    }
}

let frac_mov_ops: [obj::As] = [riscv::AMOVB, riscv::AMOVH, riscv::AMOVW, riscv::AMOV]

// ssa_mark_moves marks any MOVXconst ops that need to avoid clobbering flags.
// RISC-V has no flags, so this is a no-op.
function ssa_mark_moves(s: &ssagen::State, b: &ssa::Block) {
}

function ssa_gen_value(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    s.set_pos(v.pos)
    when v.op is {
        ssa::OP_INIT_MEM => {
        }
        ssa::OP_ARG => {
        }
        ssa::OP_PHI => {
            ssagen::check_lowered_phi(v)
        }
        ssa::OP_COPY | ssa::OP_RISCV64_MOV_DREG => {
            if v.type.is_memory() {
                return
            }
            let rs = v.args[0].reg()
            let rd = v.reg()
            if rs == rd {
                return
            }
            let mutable as = riscv::AMOV
            if v.type.is_float() {
                as = riscv::AMOVD
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_REG
            p.from.reg = rs
            p.to.type = obj::TYPE_REG
            p.to.reg = rd
        }
        ssa::OP_RISCV64_MOV_DNOP => {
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
                let addr = ssagen::spill_slot_addr(a, riscv::REG_SP, base::ctxt.arch.arch.fixed_frame_size)
                s.func_info().add_spill(obj::RegSpill { reg: a.reg, addr: addr, unspill: load_by_type(a.type), spill: store_by_type(a.type) })
            }
            v.block.func.reg_args = nil
            ssagen::check_arg_reg(v)
        }
        ssa::OP_SP | ssa::OP_SB | ssa::OP_GET_G => {
        }
        ssa::OP_RISCV64_MOV_BREG | ssa::OP_RISCV64_MOV_HREG | ssa::OP_RISCV64_MOV_WREG | ssa::OP_RISCV64_MOVB_UREG | ssa::OP_RISCV64_MOVH_UREG | ssa::OP_RISCV64_MOVW_UREG => {
            let mutable a = v.args[0]
            while a.op == ssa::OP_COPY or a.op == ssa::OP_RISCV64_MOV_DREG {
                a = a.args[0]
            }
            let mutable as = v.op.asm()
            let rs = v.args[0].reg()
            let rd = v.reg()
            if a.op == ssa::OP_LOAD_REG {
                let mutable t = a.type
                when {
                    v.op == ssa::OP_RISCV64_MOV_BREG and t.size() == 1 and t.is_signed() | v.op == ssa::OP_RISCV64_MOV_HREG and t.size() == 2 and t.is_signed() | v.op == ssa::OP_RISCV64_MOV_WREG and t.size() == 4 and t.is_signed() | v.op == ssa::OP_RISCV64_MOVB_UREG and t.size() == 1 and not t.is_signed() | v.op == ssa::OP_RISCV64_MOVH_UREG and t.size() == 2 and not t.is_signed() | v.op == ssa::OP_RISCV64_MOVW_UREG and t.size() == 4 and not t.is_signed() => {
                        if rs == rd {
                            return
                        }
                        as = riscv::AMOV
                    }
                    _ => {
                    }
                }
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_REG
            p.from.reg = rs
            p.to.type = obj::TYPE_REG
            p.to.reg = rd
        }
        ssa::OP_RISCV64_ADD | ssa::OP_RISCV64_SUB | ssa::OP_RISCV64_SUBW | ssa::OP_RISCV64_XNOR | ssa::OP_RISCV64_XOR | ssa::OP_RISCV64_OR | ssa::OP_RISCV64_ORN | ssa::OP_RISCV64_AND | ssa::OP_RISCV64_ANDN | ssa::OP_RISCV64_SLL | ssa::OP_RISCV64_SLLW | ssa::OP_RISCV64_SRA | ssa::OP_RISCV64_SRAW | ssa::OP_RISCV64_SRL | ssa::OP_RISCV64_SRLW | ssa::OP_RISCV64_SLT | ssa::OP_RISCV64_SLTU | ssa::OP_RISCV64_MUL | ssa::OP_RISCV64_MULW | ssa::OP_RISCV64_MULH | ssa::OP_RISCV64_MULHU | ssa::OP_RISCV64_DIV | ssa::OP_RISCV64_DIVU | ssa::OP_RISCV64_DIVW | ssa::OP_RISCV64_DIVUW | ssa::OP_RISCV64_REM | ssa::OP_RISCV64_REMU | ssa::OP_RISCV64_REMW | ssa::OP_RISCV64_REMUW | ssa::OP_RISCV64_ROL | ssa::OP_RISCV64_ROLW | ssa::OP_RISCV64_ROR | ssa::OP_RISCV64_RORW | ssa::OP_RISCV64_FADDS | ssa::OP_RISCV64_FSUBS | ssa::OP_RISCV64_FMULS | ssa::OP_RISCV64_FDIVS | ssa::OP_RISCV64_FEQS | ssa::OP_RISCV64_FNES | ssa::OP_RISCV64_FLTS | ssa::OP_RISCV64_FLES | ssa::OP_RISCV64_FADDD | ssa::OP_RISCV64_FSUBD | ssa::OP_RISCV64_FMULD | ssa::OP_RISCV64_FDIVD | ssa::OP_RISCV64_FEQD | ssa::OP_RISCV64_FNED | ssa::OP_RISCV64_FLTD | ssa::OP_RISCV64_FLED | ssa::OP_RISCV64_FSGNJD | ssa::OP_RISCV64_MIN | ssa::OP_RISCV64_MAX | ssa::OP_RISCV64_MINU | ssa::OP_RISCV64_MAXU | ssa::OP_RISCV64_SH1_ADD | ssa::OP_RISCV64_SH2_ADD | ssa::OP_RISCV64_SH3_ADD | ssa::OP_RISCV64_CZEROEQZ | ssa::OP_RISCV64_CZERONEZ => {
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
        ssa::OP_RISCV64_LOWERED_FMAXD | ssa::OP_RISCV64_LOWERED_FMIND | ssa::OP_RISCV64_LOWERED_FMAXS | ssa::OP_RISCV64_LOWERED_FMINS => {
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg()
            let mutable add = riscv::AFADDD
            let mutable feq = riscv::AFEQD
            if v.op == ssa::OP_RISCV64_LOWERED_FMAXS or v.op == ssa::OP_RISCV64_LOWERED_FMINS {
                add = riscv::AFADDS
                feq = riscv::AFEQS
            }
            let mutable p1 = s.prog(add)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r0
            p1.reg = r1
            p1.to.type = obj::TYPE_REG
            p1.to.reg = out
            let mutable p2 = s.prog(feq)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = r0
            p2.reg = r0
            p2.to.type = obj::TYPE_REG
            p2.to.reg = riscv::REG_TMP
            let mutable p3 = s.prog(riscv::ABEQ)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = riscv::REG_ZERO
            p3.reg = riscv::REG_TMP
            p3.to.type = obj::TYPE_BRANCH
            let mutable p4 = s.prog(feq)
            p4.from.type = obj::TYPE_REG
            p4.from.reg = r1
            p4.reg = r1
            p4.to.type = obj::TYPE_REG
            p4.to.reg = riscv::REG_TMP
            let mutable p5 = s.prog(riscv::ABEQ)
            p5.from.type = obj::TYPE_REG
            p5.from.reg = riscv::REG_ZERO
            p5.reg = riscv::REG_TMP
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
        ssa::OP_RISCV64_LOWERED_MULUHILO => {
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let mutable p = s.prog(riscv::AMULHU)
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.reg = r0
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
            let mutable p1 = s.prog(riscv::AMUL)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r1
            p1.reg = r0
            p1.to.type = obj::TYPE_REG
            p1.to.reg = v.reg1()
        }
        ssa::OP_RISCV64_LOWERED_MULUOVER => {
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let mutable p = s.prog(riscv::AMULHU)
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.reg = r0
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg1()
            let mutable p1 = s.prog(riscv::AMUL)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r1
            p1.reg = r0
            p1.to.type = obj::TYPE_REG
            p1.to.reg = v.reg0()
            let mutable p2 = s.prog(riscv::ASNEZ)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = v.reg1()
            p2.to.type = obj::TYPE_REG
            p2.to.reg = v.reg1()
        }
        ssa::OP_RISCV64_FMADDD | ssa::OP_RISCV64_FMSUBD | ssa::OP_RISCV64_FNMADDD | ssa::OP_RISCV64_FNMSUBD | ssa::OP_RISCV64_FMADDS | ssa::OP_RISCV64_FMSUBS | ssa::OP_RISCV64_FNMADDS | ssa::OP_RISCV64_FNMSUBS => {
            let r = v.reg()
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            let r3 = v.args[2].reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r2
            p.reg = r1
            p.add_rest_source(obj::Addr { type: obj::TYPE_REG, reg: r3 })
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_RISCV64_FSQRTS | ssa::OP_RISCV64_FSQRTD | ssa::OP_RISCV64_FNEGS | ssa::OP_RISCV64_FNEGD | ssa::OP_RISCV64_FABSS | ssa::OP_RISCV64_FABSD | ssa::OP_RISCV64_FMVSX | ssa::OP_RISCV64_FMVXS | ssa::OP_RISCV64_FMVDX | ssa::OP_RISCV64_FMVXD | ssa::OP_RISCV64_FCVTSW | ssa::OP_RISCV64_FCVTSL | ssa::OP_RISCV64_FCVTWS | ssa::OP_RISCV64_FCVTLS | ssa::OP_RISCV64_FCVTDW | ssa::OP_RISCV64_FCVTDL | ssa::OP_RISCV64_FCVTWD | ssa::OP_RISCV64_FCVTLD | ssa::OP_RISCV64_FCVTDS | ssa::OP_RISCV64_FCVTSD | ssa::OP_RISCV64_FCLASSS | ssa::OP_RISCV64_FCLASSD | ssa::OP_RISCV64_NOT | ssa::OP_RISCV64_NEG | ssa::OP_RISCV64_NEGW | ssa::OP_RISCV64_CLZ | ssa::OP_RISCV64_CLZW | ssa::OP_RISCV64_CTZ | ssa::OP_RISCV64_CTZW | ssa::OP_RISCV64_REV8 | ssa::OP_RISCV64_CPOP | ssa::OP_RISCV64_CPOPW => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_RISCV64_ADDI | ssa::OP_RISCV64_ADDIW | ssa::OP_RISCV64_XORI | ssa::OP_RISCV64_ORI | ssa::OP_RISCV64_ANDI | ssa::OP_RISCV64_SLLI | ssa::OP_RISCV64_SLLIW | ssa::OP_RISCV64_SRAI | ssa::OP_RISCV64_SRAIW | ssa::OP_RISCV64_SRLI | ssa::OP_RISCV64_SRLIW | ssa::OP_RISCV64_SLTI | ssa::OP_RISCV64_SLTIU | ssa::OP_RISCV64_RORI | ssa::OP_RISCV64_RORIW => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_RISCV64_MOV_DCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_RISCV64_FMOV_DCONST | ssa::OP_RISCV64_FMOV_FCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_FCONST
            p.from.val = v.aux_float()
            p.from.name = obj::NAME_NONE
            p.from.reg = obj::REG_NONE
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_RISCV64_MO_VADDR => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_ADDR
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
                    p.from.reg = riscv::REG_SP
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
        ssa::OP_RISCV64_MOV_BLOAD | ssa::OP_RISCV64_MOV_HLOAD | ssa::OP_RISCV64_MOV_WLOAD | ssa::OP_RISCV64_MOV_DLOAD | ssa::OP_RISCV64_MOVB_ULOAD | ssa::OP_RISCV64_MOVH_ULOAD | ssa::OP_RISCV64_MOVW_ULOAD | ssa::OP_RISCV64_FMOV_WLOAD | ssa::OP_RISCV64_FMOV_DLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_RISCV64_MOV_BSTORE | ssa::OP_RISCV64_MOV_HSTORE | ssa::OP_RISCV64_MOV_WSTORE | ssa::OP_RISCV64_MOV_DSTORE | ssa::OP_RISCV64_FMOV_WSTORE | ssa::OP_RISCV64_FMOV_DSTORE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_RISCV64_MOV_BSTOREZERO | ssa::OP_RISCV64_MOV_HSTOREZERO | ssa::OP_RISCV64_MOV_WSTOREZERO | ssa::OP_RISCV64_MOV_DSTOREZERO => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = riscv::REG_ZERO
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_RISCV64_SEQZ | ssa::OP_RISCV64_SNEZ => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_RISCV64_CAL_LSTATIC | ssa::OP_RISCV64_CAL_LCLOSURE | ssa::OP_RISCV64_CAL_LINTER => {
            s.call(v)
        }
        ssa::OP_RISCV64_CAL_LTAIL | ssa::OP_RISCV64_CAL_LTAILINTER => {
            s.tail_call(v)
        }
        ssa::OP_RISCV64_LOWERED_WB => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.gc_write_barrier[v.aux_int - 1]
        }
        ssa::OP_RISCV64_LOWERED_PANIC_BOUNDS_RR | ssa::OP_RISCV64_LOWERED_PANIC_BOUNDS_RC | ssa::OP_RISCV64_LOWERED_PANIC_BOUNDS_CR | ssa::OP_RISCV64_LOWERED_PANIC_BOUNDS_CC => {
            let (code, signed) = (v.aux_int as ssa::BoundsKind).code()
            let mutable x_is_reg = false
            let mutable y_is_reg = false
            let mutable x_val = 0
            let mutable y_val = 0
            when v.op is {
                ssa::OP_RISCV64_LOWERED_PANIC_BOUNDS_RR => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - riscv::REG_X5) as integer
                    y_is_reg = true
                    y_val = (v.args[1].reg() - riscv::REG_X5) as integer
                }
                ssa::OP_RISCV64_LOWERED_PANIC_BOUNDS_RC => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - riscv::REG_X5) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        if y_val == x_val {
                            y_val = 1
                        }
                        let mutable p = s.prog(riscv::AMOV)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = riscv::REG_X5 + (y_val as int16)
                    }
                }
                ssa::OP_RISCV64_LOWERED_PANIC_BOUNDS_CR => {
                    y_is_reg = true
                    y_val = (v.args[0].reg() - riscv::REG_X5) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        if x_val == y_val {
                            x_val = 1
                        }
                        let mutable p = s.prog(riscv::AMOV)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = riscv::REG_X5 + (x_val as int16)
                    }
                }
                ssa::OP_RISCV64_LOWERED_PANIC_BOUNDS_CC => {
                    let mutable c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cx
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        x_is_reg = true
                        let mutable p = s.prog(riscv::AMOV)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = riscv::REG_X5 + (x_val as int16)
                    }
                    c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cy
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        y_val = 1
                        let mutable p = s.prog(riscv::AMOV)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = riscv::REG_X5 + (y_val as int16)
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
        ssa::OP_RISCV64_LOWERED_ATOMIC_LOAD8 => {
            let mutable p1 = s.prog(riscv::AFENCE)
            p1.from.type = obj::TYPE_SPECIAL
            p1.from.offset = riscv::SPOP_FENCE_RW as int64
            p1.to.type = obj::TYPE_SPECIAL
            p1.to.offset = riscv::SPOP_FENCE_RW as int64
            let mutable p = s.prog(riscv::AMOVBU)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
            let mutable p2 = s.prog(riscv::AFENCE)
            p2.from.type = obj::TYPE_SPECIAL
            p2.from.offset = riscv::SPOP_FENCE_R as int64
            p2.to.type = obj::TYPE_SPECIAL
            p2.to.offset = riscv::SPOP_FENCE_RW as int64
        }
        ssa::OP_RISCV64_LOWERED_ATOMIC_LOAD32 | ssa::OP_RISCV64_LOWERED_ATOMIC_LOAD64 => {
            let mutable as = riscv::ALRW
            if v.op == ssa::OP_RISCV64_LOWERED_ATOMIC_LOAD64 {
                as = riscv::ALRD
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_RISCV64_LOWERED_ATOMIC_STORE8 => {
            let mutable p1 = s.prog(riscv::AFENCE)
            p1.from.type = obj::TYPE_SPECIAL
            p1.from.offset = riscv::SPOP_FENCE_RW as int64
            p1.to.type = obj::TYPE_SPECIAL
            p1.to.offset = riscv::SPOP_FENCE_W as int64
            let mutable p = s.prog(riscv::AMOVB)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            let mutable p2 = s.prog(riscv::AFENCE)
            p2.from.type = obj::TYPE_SPECIAL
            p2.from.offset = riscv::SPOP_FENCE_RW as int64
            p2.to.type = obj::TYPE_SPECIAL
            p2.to.offset = riscv::SPOP_FENCE_RW as int64
        }
        ssa::OP_RISCV64_LOWERED_ATOMIC_STORE32 | ssa::OP_RISCV64_LOWERED_ATOMIC_STORE64 => {
            let mutable as = riscv::AAMOSWAPW
            if v.op == ssa::OP_RISCV64_LOWERED_ATOMIC_STORE64 {
                as = riscv::AAMOSWAPD
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.reg_to2 = riscv::REG_ZERO
        }
        ssa::OP_RISCV64_LOWERED_ATOMIC_ADD32 | ssa::OP_RISCV64_LOWERED_ATOMIC_ADD64 => {
            let mutable as = riscv::AAMOADDW
            if v.op == ssa::OP_RISCV64_LOWERED_ATOMIC_ADD64 {
                as = riscv::AAMOADDD
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.reg_to2 = riscv::REG_TMP
            let mutable p2 = s.prog(riscv::AADD)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = riscv::REG_TMP
            p2.reg = v.args[1].reg()
            p2.to.type = obj::TYPE_REG
            p2.to.reg = v.reg0()
        }
        ssa::OP_RISCV64_LOWERED_ATOMIC_EXCHANGE32 | ssa::OP_RISCV64_LOWERED_ATOMIC_EXCHANGE64 => {
            let mutable as = riscv::AAMOSWAPW
            if v.op == ssa::OP_RISCV64_LOWERED_ATOMIC_EXCHANGE64 {
                as = riscv::AAMOSWAPD
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.reg_to2 = v.reg0()
        }
        ssa::OP_RISCV64_LOWERED_ATOMIC_CAS32 | ssa::OP_RISCV64_LOWERED_ATOMIC_CAS64 => {
            let mutable lr = riscv::ALRW
            let mutable sc = riscv::ASCW
            if v.op == ssa::OP_RISCV64_LOWERED_ATOMIC_CAS64 {
                lr = riscv::ALRD
                sc = riscv::ASCD
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let r2 = v.args[2].reg()
            let out = v.reg0()
            let mutable p = s.prog(riscv::AMOV)
            p.from.type = obj::TYPE_REG
            p.from.reg = riscv::REG_ZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = out
            let mutable p1 = s.prog(lr)
            p1.from.type = obj::TYPE_MEM
            p1.from.reg = r0
            p1.to.type = obj::TYPE_REG
            p1.to.reg = riscv::REG_TMP
            let mutable p2 = s.prog(riscv::ABNE)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = r1
            p2.reg = riscv::REG_TMP
            p2.to.type = obj::TYPE_BRANCH
            let mutable p3 = s.prog(sc)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = r2
            p3.to.type = obj::TYPE_MEM
            p3.to.reg = r0
            p3.reg_to2 = riscv::REG_TMP
            let mutable p4 = s.prog(riscv::ABNE)
            p4.from.type = obj::TYPE_REG
            p4.from.reg = riscv::REG_TMP
            p4.reg = riscv::REG_ZERO
            p4.to.type = obj::TYPE_BRANCH
            p4.to.set_target(p1)
            let mutable p5 = s.prog(riscv::AMOV)
            p5.from.type = obj::TYPE_CONST
            p5.from.offset = 1
            p5.to.type = obj::TYPE_REG
            p5.to.reg = out
            let p6 = s.prog(obj::ANOP)
            p2.to.set_target(p6)
        }
        ssa::OP_RISCV64_LOWERED_ATOMIC_AND32 | ssa::OP_RISCV64_LOWERED_ATOMIC_OR32 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            p.reg_to2 = riscv::REG_ZERO
        }
        ssa::OP_RISCV64_LOWERED_ZERO => {
            let ptr = v.args[0].reg()
            let (mutable n, align) = v.aux_size_and_align()
            let (mov, sz) = largest_move(align)
            let mutable off: int64 = 0
            while n >= sz {
                zero_op(s, mov, ptr, off)
                off += sz
                n -= sz
            }
            {
                let mutable i = frac_mov_ops.length() - 1
                while i >= 0 {
                    let tsz = (1 << i) as int64
                    if n < tsz {
                        i -= 1
                        continue
                    }
                    zero_op(s, frac_mov_ops[i], ptr, off)
                    off += tsz
                    n -= tsz
                    i -= 1
                }
            }
        }
        ssa::OP_RISCV64_LOWERED_ZERO_LOOP => {
            let ptr = v.args[0].reg()
            let (mutable n, align) = v.aux_size_and_align()
            let (mov, sz) = largest_move(align)
            let chunk = 8 * sz
            if n <= 3 * chunk {
                v.fatalf("ZeroLoop too small:%d, expect:%d", n, 3 * chunk)
            }
            let tmp = v.reg_tmp()
            if n >= 1 << 31 {
                let mutable p = s.prog(riscv::AMOV)
                p.from.type = obj::TYPE_CONST
                p.from.offset = n - n % chunk
                p.to.type = obj::TYPE_REG
                p.to.reg = tmp
            }
            let mutable p = s.prog(riscv::AADD)
            if n >= 1 << 31 {
                p.from.type = obj::TYPE_REG
                p.from.reg = tmp
            } else {
                p.from.type = obj::TYPE_CONST
                p.from.offset = n - n % chunk
            }
            p.reg = ptr
            p.to.type = obj::TYPE_REG
            p.to.reg = tmp
            {
                let mutable i = 0 as int64
                while i < 8 {
                    zero_op(s, mov, ptr, sz * i)
                    i += 1
                }
            }
            let mutable p2 = s.prog(riscv::AADD)
            p2.from.type = obj::TYPE_CONST
            p2.from.offset = chunk
            p2.to.type = obj::TYPE_REG
            p2.to.reg = ptr
            let mutable p3 = s.prog(riscv::ABNE)
            p3.from.reg = tmp
            p3.from.type = obj::TYPE_REG
            p3.reg = ptr
            p3.to.type = obj::TYPE_BRANCH
            p3.to.set_target(p.link)
            n %= chunk
            let mutable off: int64 = 0
            while n >= sz {
                zero_op(s, mov, ptr, off)
                off += sz
                n -= sz
            }
            {
                let mutable i = frac_mov_ops.length() - 1
                while i >= 0 {
                    let tsz = (1 << i) as int64
                    if n < tsz {
                        i -= 1
                        continue
                    }
                    zero_op(s, frac_mov_ops[i], ptr, off)
                    off += tsz
                    n -= tsz
                    i -= 1
                }
            }
        }
        ssa::OP_RISCV64_LOWERED_MOVE => {
            let dst = v.args[0].reg()
            let src = v.args[1].reg()
            if dst == src {
                break
            }
            let (mutable n, align) = v.aux_size_and_align()
            let (mov, sz) = largest_move(align)
            let mutable off: int64 = 0
            let tmp = riscv::REG_X5 as int16
            while n >= sz {
                move_op(s, mov, dst, src, tmp, off)
                off += sz
                n -= sz
            }
            {
                let mutable i = frac_mov_ops.length() - 1
                while i >= 0 {
                    let tsz = (1 << i) as int64
                    if n < tsz {
                        i -= 1
                        continue
                    }
                    move_op(s, frac_mov_ops[i], dst, src, tmp, off)
                    off += tsz
                    n -= tsz
                    i -= 1
                }
            }
        }
        ssa::OP_RISCV64_LOWERED_MOVE_LOOP => {
            let dst = v.args[0].reg()
            let src = v.args[1].reg()
            if dst == src {
                break
            }
            let (mutable n, align) = v.aux_size_and_align()
            let (mov, sz) = largest_move(align)
            let chunk = 8 * sz
            if n <= 3 * chunk {
                v.fatalf("MoveLoop too small:%d, expect:%d", n, 3 * chunk)
            }
            let tmp = riscv::REG_X5 as int16
            if n >= 1 << 31 {
                let mutable p = s.prog(riscv::AMOV)
                p.from.type = obj::TYPE_CONST
                p.from.offset = n - n % chunk
                p.to.type = obj::TYPE_REG
                p.to.reg = riscv::REG_X6
            }
            let mutable p = s.prog(riscv::AADD)
            if n >= 1 << 31 {
                p.from.type = obj::TYPE_REG
                p.from.reg = riscv::REG_X6
            } else {
                p.from.type = obj::TYPE_CONST
                p.from.offset = n - n % chunk
            }
            p.reg = src
            p.to.type = obj::TYPE_REG
            p.to.reg = riscv::REG_X6
            {
                let mutable i = 0 as int64
                while i < 8 {
                    move_op(s, mov, dst, src, tmp, sz * i)
                    i += 1
                }
            }
            let mutable p1 = s.prog(riscv::AADD)
            p1.from.type = obj::TYPE_CONST
            p1.from.offset = chunk
            p1.to.type = obj::TYPE_REG
            p1.to.reg = src
            let mutable p2 = s.prog(riscv::AADD)
            p2.from.type = obj::TYPE_CONST
            p2.from.offset = chunk
            p2.to.type = obj::TYPE_REG
            p2.to.reg = dst
            let mutable p3 = s.prog(riscv::ABNE)
            p3.from.reg = riscv::REG_X6
            p3.from.type = obj::TYPE_REG
            p3.reg = src
            p3.to.type = obj::TYPE_BRANCH
            p3.to.set_target(p.link)
            n %= chunk
            let mutable off: int64 = 0
            while n >= sz {
                move_op(s, mov, dst, src, tmp, off)
                off += sz
                n -= sz
            }
            {
                let mutable i = frac_mov_ops.length() - 1
                while i >= 0 {
                    let tsz = (1 << i) as int64
                    if n < tsz {
                        i -= 1
                        continue
                    }
                    move_op(s, frac_mov_ops[i], dst, src, tmp, off)
                    off += tsz
                    n -= tsz
                    i -= 1
                }
            }
        }
        ssa::OP_RISCV64_LOWERED_NIL_CHECK => {
            let mutable p = s.prog(riscv::AMOVB)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = riscv::REG_ZERO
            if logopt::enabled() {
                logopt::log_opt(v.pos, "nilcheck", "genssa", v.block.func.name)
            }
            if base::debug.nil_val != 0 and v.pos.lico.line() > 1 {
                base::warnf_at(v.pos, "generated nil check")
            }
        }
        ssa::OP_RISCV64_LOWERED_GET_CLOSURE_PTR => {
            ssagen::check_lowered_get_closure_ptr(v)
        }
        ssa::OP_RISCV64_LOWERED_GET_CALLER_SP => {
            let mutable p = s.prog(riscv::AMOV)
            p.from.type = obj::TYPE_ADDR
            p.from.offset = -base::ctxt.arch.arch.fixed_frame_size
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_RISCV64_LOWERED_GET_CALLER_PC => {
            let mutable p = s.prog(obj::AGETCALLERPC)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_RISCV64_LOWERED_PUB_BARRIER => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_SPECIAL
            p.from.offset = riscv::SPOP_FENCE_W as int64
            p.to.type = obj::TYPE_SPECIAL
            p.to.offset = riscv::SPOP_FENCE_W as int64
        }
        ssa::OP_RISCV64_LOWERED_ROUND32_F | ssa::OP_RISCV64_LOWERED_ROUND64_F => {
        }
        ssa::OP_CLOBBER | ssa::OP_CLOBBER_REG => {
        }
        _ => {
            v.fatalf("Unhandled op %v", v.op)
        }
    }
}

let block_branch: [obj::As; 126] = [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, riscv::ABEQ,
    riscv::ABNE, riscv::ABLT, riscv::ABGE, riscv::ABLTU, riscv::ABGEU, riscv::ABEQZ,
    riscv::ABNEZ, riscv::ABLEZ, riscv::ABGEZ, riscv::ABLTZ, riscv::ABGTZ
]

function ssa_gen_block(mutable s: &ssagen::State, mutable b: &ssa::Block, next: &ssa::Block) {
    s.set_pos(b.pos)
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
        ssa::BLOCK_RISCV64_BEQ | ssa::BLOCK_RISCV64_BEQZ | ssa::BLOCK_RISCV64_BNE | ssa::BLOCK_RISCV64_BNEZ | ssa::BLOCK_RISCV64_BLT | ssa::BLOCK_RISCV64_BLEZ | ssa::BLOCK_RISCV64_BGE | ssa::BLOCK_RISCV64_BGEZ | ssa::BLOCK_RISCV64_BLTZ | ssa::BLOCK_RISCV64_BGTZ | ssa::BLOCK_RISCV64_BLTU | ssa::BLOCK_RISCV64_BGEU => {
            let as = block_branch[b.kind]
            let inv_as = riscv::invert_branch(as)
            let mutable p: &obj::Prog = nil
            when next is {
                b.succs[0].block() => {
                    p = s.br(inv_as, b.succs[1].block())
                }
                b.succs[1].block() => {
                    p = s.br(as, b.succs[0].block())
                }
                _ => {
                    if b.likely != ssa::BRANCH_UNLIKELY {
                        p = s.br(as, b.succs[0].block())
                        s.br(obj::AJMP, b.succs[1].block())
                    } else {
                        p = s.br(inv_as, b.succs[1].block())
                        s.br(obj::AJMP, b.succs[0].block())
                    }
                }
            }
            p.from.type = obj::TYPE_REG
            when b.kind is {
                ssa::BLOCK_RISCV64_BEQ | ssa::BLOCK_RISCV64_BNE | ssa::BLOCK_RISCV64_BLT | ssa::BLOCK_RISCV64_BGE | ssa::BLOCK_RISCV64_BLTU | ssa::BLOCK_RISCV64_BGEU => {
                    if b.num_controls() != 2 {
                        b.fatalf("Unexpected number of controls (%d != 2): %s", b.num_controls(), b.long_string())
                    }
                    p.from.reg = b.controls[0].reg()
                    p.reg = b.controls[1].reg()
                }
                ssa::BLOCK_RISCV64_BEQZ | ssa::BLOCK_RISCV64_BNEZ | ssa::BLOCK_RISCV64_BGEZ | ssa::BLOCK_RISCV64_BLEZ | ssa::BLOCK_RISCV64_BLTZ | ssa::BLOCK_RISCV64_BGTZ => {
                    if b.num_controls() != 1 {
                        b.fatalf("Unexpected number of controls (%d != 1): %s", b.num_controls(), b.long_string())
                    }
                    p.from.reg = b.controls[0].reg()
                }
            }
        }
        _ => {
            b.fatalf("Unhandled block: %s", b.long_string())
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

function zero_op(mutable s: &ssagen::State, mov: obj::As, reg: int16, off: int64) {
    let mutable p = s.prog(mov)
    p.from.type = obj::TYPE_REG
    p.from.reg = riscv::REG_ZERO
    p.to.type = obj::TYPE_MEM
    p.to.reg = reg
    p.to.offset = off
    return
}

function move_op(mutable s: &ssagen::State, mov: obj::As, dst: int16, src: int16, tmp: int16, off: int64) {
    let mutable p = s.prog(mov)
    p.from.type = obj::TYPE_MEM
    p.from.reg = src
    p.from.offset = off
    p.to.type = obj::TYPE_REG
    p.to.reg = tmp
    let mutable p1 = s.prog(mov)
    p1.from.type = obj::TYPE_REG
    p1.from.reg = tmp
    p1.to.type = obj::TYPE_MEM
    p1.to.reg = dst
    p1.to.offset = off
    return
}
