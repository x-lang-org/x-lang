// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/arm64/ssa.x
module arm64

import math
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.objw
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.arm64
import internal.abi

// load_by_type returns the load instruction of the given type.
function load_by_type(mutable t: &types::Type) -> obj::As {
    if t.is_simd() {
        if t.size() == 16 {
            return arm64::AFMOVQ
        }
    } else if t.is_float() {
        when t.size() is {
            4 => {
                return arm64::AFMOVS
            }
            8 => {
                return arm64::AFMOVD
            }
        }
    } else {
        when t.size() is {
            1 => {
                if t.is_signed() {
                    return arm64::AMOVB
                } else {
                    return arm64::AMOVBU
                }
            }
            2 => {
                if t.is_signed() {
                    return arm64::AMOVH
                } else {
                    return arm64::AMOVHU
                }
            }
            4 => {
                if t.is_signed() {
                    return arm64::AMOVW
                } else {
                    return arm64::AMOVWU
                }
            }
            8 => {
                return arm64::AMOVD
            }
        }
    }
    panic("bad load type")
}

// store_by_type returns the store instruction of the given type.
function store_by_type(mutable t: &types::Type) -> obj::As {
    if t.is_simd() {
        if t.size() == 16 {
            return arm64::AFMOVQ
        }
    } else if t.is_float() {
        when t.size() is {
            4 => {
                return arm64::AFMOVS
            }
            8 => {
                return arm64::AFMOVD
            }
        }
    } else {
        when t.size() is {
            1 => {
                return arm64::AMOVB
            }
            2 => {
                return arm64::AMOVH
            }
            4 => {
                return arm64::AMOVW
            }
            8 => {
                return arm64::AMOVD
            }
        }
    }
    panic("bad store type")
}

// load_by_type2 returns an opcode that can load consecutive memory locations into 2 registers with type t.
// returns obj.AXXX if no such opcode exists.
function load_by_type2(mutable t: &types::Type) -> obj::As {
    if t.is_float() {
        when t.size() is {
            4 => {
                return arm64::AFLDPS
            }
            8 => {
                return arm64::AFLDPD
            }
        }
    } else {
        when t.size() is {
            4 => {
                return arm64::ALDPW
            }
            8 => {
                return arm64::ALDP
            }
        }
    }
    return obj::AXXX
}

// store_by_type2 returns an opcode that can store registers with type t into 2 consecutive memory locations.
// returns obj.AXXX if no such opcode exists.
function store_by_type2(mutable t: &types::Type) -> obj::As {
    if t.is_float() {
        when t.size() is {
            4 => {
                return arm64::AFSTPS
            }
            8 => {
                return arm64::AFSTPD
            }
        }
    } else {
        when t.size() is {
            4 => {
                return arm64::ASTPW
            }
            8 => {
                return arm64::ASTP
            }
        }
    }
    return obj::AXXX
}

// makeshift encodes a register shifted by a constant, used as an Offset in Prog.
function makeshift(mutable v: &ssa::Value, reg: int16, typ: int64, s: int64) -> int64 {
    if s < 0 or s >= 64 {
        v.fatalf("shift out of range: %d", s)
    }
    return (((reg & 31) as int64) << 16) | typ | ((s & 63) << 10)
}

// genshift generates a Prog for r = r0 op (r1 shifted by n).
function genshift(mutable s: &ssagen::State, v: &ssa::Value, as: obj::As, r0: int16, r1: int16, r: int16, typ: int64, n: int64) -> &obj::Prog {
    let mutable p = s.prog(as)
    p.from.type = obj::TYPE_SHIFT
    p.from.offset = makeshift(v, r1, typ, n)
    p.reg = r0
    if r != 0 {
        p.to.type = obj::TYPE_REG
        p.to.reg = r
    }
    return p
}

// generate the memory operand for the indexed load/store instructions.
// base and idx are registers.
function gen_indexed_operand(op: ssa::Op, base: int16, idx: int16) -> obj::Addr {
    let mutable mop = obj::Addr { type: obj::TYPE_MEM, reg: base }
    when op is {
        ssa::OP_ARM64_MOV_DLOADIDX8 | ssa::OP_ARM64_MOV_DSTOREIDX8 | ssa::OP_ARM64_FMOV_DLOADIDX8 | ssa::OP_ARM64_FMOV_DSTOREIDX8 => {
            mop.index = arm64::REG_LSL | (3 << 5) | (idx & 31)
        }
        ssa::OP_ARM64_MOV_WLOADIDX4 | ssa::OP_ARM64_MOVW_ULOADIDX4 | ssa::OP_ARM64_MOV_WSTOREIDX4 | ssa::OP_ARM64_FMOV_SLOADIDX4 | ssa::OP_ARM64_FMOV_SSTOREIDX4 => {
            mop.index = arm64::REG_LSL | (2 << 5) | (idx & 31)
        }
        ssa::OP_ARM64_MOV_HLOADIDX2 | ssa::OP_ARM64_MOVH_ULOADIDX2 | ssa::OP_ARM64_MOV_HSTOREIDX2 => {
            mop.index = arm64::REG_LSL | (1 << 5) | (idx & 31)
        }
        _ => {
            mop.index = idx
        }
    }
    return mop
}

// simd_reg_arng encodes ssa value's register with specified simd arrangement
function simd_reg_arng(mutable reg: int16, arng: int16) -> int16 {
    if reg < arm64::REG_F0 or arm64::REG_F31 < reg {
        base::fatalf("expected fp register: r%d", reg)
    }
    let mutable err: Error = nil
    {
        (reg, err) = arm64::register_arrangement(reg, arng, false)
        if err != nil {
            base::fatalf("bad simd register arrangement: %v", err)
        }
    }
    return reg
}

// simd_reg_elem encodes ssa value's reference to a vector register element
function simd_reg_elem(reg: int16, arng: int16, idx: int16) -> obj::Addr {
    let mutable res = obj::Addr {}
    if reg < arm64::REG_F0 or arm64::REG_F31 < reg {
        base::fatalf("expected fp register: r%d", reg)
    }
    let (elem, err) = arm64::register_arrangement(reg, arng, true)
    if err != nil {
        base::fatalf("bad simd register indexing arrangement: %v", err)
    }
    res.type = obj::TYPE_REG
    res.class = arm64::C_ELEM
    res.index = idx
    res.reg = elem
    return res
}

// all_lanes converts an element arrangement to its 128-bit vector arrangement.
// e.g., ARNG_B -> ARNG_16B, ARNG_S -> ARNG_4S
function all_lanes(arng: int16) -> int16 {
    when arng is {
        arm64::ARNG_B => {
            return arm64::ARNG_16_B
        }
        arm64::ARNG_H => {
            return arm64::ARNG_8_H
        }
        arm64::ARNG_S => {
            return arm64::ARNG_4_S
        }
        arm64::ARNG_D => {
            return arm64::ARNG_2_D
        }
        _ => {
            base::fatalf("unsupported element arrangement: %d", arng)
            return 0
        }
    }
}

// arng_narrow converts arng to its narrow (halved element width and vector width) arrangement.
function arng_narrow(arng: int16) -> int16 {
    when arng is {
        arm64::ARNG_8_H => {
            return arm64::ARNG_8_B
        }
        arm64::ARNG_4_S => {
            return arm64::ARNG_4_H
        }
        arm64::ARNG_2_D => {
            return arm64::ARNG_2_S
        }
        _ => {
            base::fatalf("unsupported narrow input arrangement: %d", arng)
            return 0
        }
    }
}

// arng_long converts a half-lane arrangement to its long (doubled element width and vector width) arrangement.
function arng_long(arng: int16) -> int16 {
    when arng is {
        arm64::ARNG_8_B => {
            return arm64::ARNG_8_H
        }
        arm64::ARNG_4_H => {
            return arm64::ARNG_4_S
        }
        arm64::ARNG_2_S => {
            return arm64::ARNG_2_D
        }
        arm64::ARNG_1_D => {
            return arm64::ARNG_1_Q
        }
        _ => {
            base::fatalf("unsupported long input arrangement: %d", arng)
            return 0
        }
    }
}

// arng_half_lanes converts a full-width arrangement to its half-lane (64-bit) arrangement.
// Same element width, half the lanes. Used for long base variant sources.
function arng_half_lanes(arng: int16) -> int16 {
    when arng is {
        arm64::ARNG_16_B => {
            return arm64::ARNG_8_B
        }
        arm64::ARNG_8_H => {
            return arm64::ARNG_4_H
        }
        arm64::ARNG_4_S => {
            return arm64::ARNG_2_S
        }
        arm64::ARNG_2_D => {
            return arm64::ARNG_1_D
        }
        _ => {
            base::fatalf("unsupported halfLanes input arrangement: %d", arng)
            return 0
        }
    }
}

// arng_twice_lanes converts a half-lane (64-bit) arrangement to its full-width arrangement.
// Same element width, double the lanes. Inverse of arngHalfLanes.
function arng_twice_lanes(arng: int16) -> int16 {
    when arng is {
        arm64::ARNG_8_B => {
            return arm64::ARNG_16_B
        }
        arm64::ARNG_4_H => {
            return arm64::ARNG_8_H
        }
        arm64::ARNG_2_S => {
            return arm64::ARNG_4_S
        }
        _ => {
            base::fatalf("unsupported twiceLanes input arrangement: %d", arng)
            return 0
        }
    }
}

// simd_v01_imm generates a VMOVI-like instruction, e.g. VMOVI $0, V0.B16
function simd_v01_imm(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = v.aux_u_int8() as int64
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arrangement)
    return p
}

// simd_v11_asm generates element-wise unary vector operations with explicit asm, e.g. VMOV V1.B16, V0.B16
function simd_v11_asm(mutable s: &ssagen::State, asm: obj::As, src: int16, dst: int16, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(asm)
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(src, arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(dst, arrangement)
    return p
}

// simd_v11 generates element-wise unary vector operations, e.g. VCNT V1.B8, V0.B8
function simd_v11(s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    return simd_v11_asm(s, v.op.asm(), v.args[0].reg(), v.reg(), arrangement)
}

// simd_v11_imm generates a unary vector operation with immediate constant,
// e.g. VUSHR $3, V1.B16, V0.B16
function simd_v11_imm(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = v.aux_u_int8() as int64
    p.reg = simd_reg_arng(v.args[0].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arrangement)
    return p
}

// simd_v11_imm_in1 generates a broadcast1ToN instruction,
// e.g. VDUP V1.S[0], V0.S4 (duplicate element 0 to all lanes)
// The arrangement parameter specifies the element arrangement (e.g., ARNG_S, ARNG_D)
function simd_v11_imm_in1(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from = simd_reg_elem(v.args[0].reg(), arrangement, v.aux_u_int8() as int16)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), all_lanes(arrangement))
    return p
}

// simd_v11_scalar generates vector-to-scalar reduction operations, e.g. VUADDLV V1.B8, V0
function simd_v11_scalar(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[0].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = v.reg() - arm64::REG_F0 + arm64::REG_V0
    return p
}

// simd_v11_scalar_imm_in1 generates a SIMD instruction with indexed input and
// scalar-in-vector-register output, e.g. VDUP V1.S[1], V0
// The arrangement parameter specifies the source arrangement (e.g., S, D)
function simd_v11_scalar_imm_in1(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from = simd_reg_elem(v.args[0].reg(), arrangement, v.aux_u_int8() as int16)
    p.to.type = obj::TYPE_REG
    p.to.reg = v.reg() - arm64::REG_F0 + arm64::REG_V0
    p.to.class = arm64::C_VREG
    return p
}

// simd_v21 generates element-wise binary vector operations, e.g. VFADD V1.S4, V2.S4, V0.S4
function simd_v21(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[1].reg(), arrangement)
    p.reg = simd_reg_arng(v.args[0].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arrangement)
    return p
}

// simd_v21_imm generates a binary instruction with immediate, e.g. EXT $imm, Vm.16B, Vn.16B, Vd.16B
function simd_v21_imm(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = v.aux_u_int8() as int64
    p.reg = simd_reg_arng(v.args[0].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arrangement)
    p.add_rest_source(obj::Addr { type: obj::TYPE_REG, reg: simd_reg_arng(v.args[1].reg(), arrangement) })
    return p
}

// simd_v31_result_in_arg0 generates a destructive 3-register instruction,
// e.g. VBIT Vm.16B, Vn.16B, Vd.16B.
function simd_v31_result_in_arg0(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[2].reg(), arrangement)
    p.reg = simd_reg_arng(v.args[1].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arrangement)
    return p
}

// simd_v21_list generates a binary instruction with register list, e.g. TBL Vm.Ta, {Vn.B16}, Vd.Ta.
function simd_v21_list(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    if v.op.asm() != arm64::AVTBL {
        panic("simdV21List: expected VTBL")
    }
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[1].reg(), arrangement)
    // TBL requires B16 table arrangement.
    // Also, multi-element register lists are not supported by regalloc.
    const LIST_B16 = (1 << 30) as int64
    let (reg_list, _) = arm64::register_list_offset((v.args[0].reg() & 31) as integer, 1, LIST_B16, 0)
    p.add_rest_source(obj::Addr { type: obj::TYPE_REGLIST, offset: reg_list })
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arrangement)
    return p
}

// simd_v31_result_in_arg0_list generates a destructive 3-register instruction
// with register list, e.g. TBX Vm.Ta, {Vn.B16}, Vd.Ta.
function simd_v31_result_in_arg0_list(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    if v.op.asm() != arm64::AVTBX {
        panic("simdV31ResultInArg0List: expected VTBX")
    }
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[2].reg(), arrangement)
    // TBX requires B16 table arrangement.
    // Also, multi-element register lists are not supported by regalloc.
    const LIST_B16 = (1 << 30) as int64
    let (reg_list, _) = arm64::register_list_offset((v.args[1].reg() & 31) as integer, 1, LIST_B16, 0)
    p.add_rest_source(obj::Addr { type: obj::TYPE_REGLIST, offset: reg_list })
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arrangement)
    return p
}

// simd_vfpv_result_in_arg0_imm_out_in1 generates vector floating-point SetElem,
// e.g. VMOV V2.S[0], V1.S[3] (INS element instruction)
// The arrangement parameter specifies the vector element arrangement (e.g., S, D)
function simd_vfpv_result_in_arg0_imm_out_in1(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.to = simd_reg_elem(v.reg(), arrangement, v.aux_u_int8() as int16)
    p.from = simd_reg_elem(v.args[1].reg(), arrangement, 0)
    return p
}

// simd_vgp_imm_in1 generates vector GetElem instruction VMOV V1.S[2], R0
// The arrangement parameter specifies the vector element arrangement (e.g., S, D)
function simd_vgp_imm_in1(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from = simd_reg_elem(v.args[0].reg(), arrangement, v.aux_u_int8() as int16)
    p.to.reg = v.reg()
    p.to.type = obj::TYPE_REG
    return p
}

// simd_vgpv_result_in_arg0_imm_out_in0 generates vector SetElem, e.g. VMOV R0, V1.S[2] (INS general instruction)
// The arrangement parameter specifies the vector element arrangement (e.g., S, D)
function simd_vgpv_result_in_arg0_imm_out_in0(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.to = simd_reg_elem(v.reg(), arrangement, v.aux_u_int8() as int16)
    p.from.reg = v.args[1].reg()
    p.from.type = obj::TYPE_REG
    return p
}

// simd_v11_narrow generates a pure narrowing instruction, e.g. XTN Vn.8H, Vd.8B
function simd_v11_narrow(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[0].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arng_narrow(arrangement))
    return p
}

// simd_v21_narrow2 generates a a destructive (updating upper half only) narrow "2" instruction,
// e.g. XTN2 V1.4S, V0.8H. The arrangement parameter specifies the source arrangement.
function simd_v21_narrow2(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[1].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arng_twice_lanes(arng_narrow(arrangement)))
    return p
}

// simd_v11_imm_narrow generates a pure narrowing instruction with immediate, e.g. SHRN $imm, V1.4S, V0.8B
// The arrangement parameter specifies the source arrangement.
function simd_v11_imm_narrow(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = v.aux_u_int8() as int64
    p.reg = simd_reg_arng(v.args[0].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arng_narrow(arrangement))
    return p
}

// simd_v21_imm_narrow2 generates a destructive (updating upper half only) narrow "2" instruction
// with immediate, e.g. SHRN2 $imm, V1.4S, V0.16B. The arrangement parameter specifies the source arrangement.
function simd_v21_imm_narrow2(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = v.aux_u_int8() as int64
    p.reg = simd_reg_arng(v.args[1].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arng_twice_lanes(arng_narrow(arrangement)))
    return p
}

// simd_v11_long generates a unary long instruction, e.g. SXTL V1.4H, V0.8H
// The instruction reads the lower half of the source, the destination has 2x element size.
function simd_v11_long(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let src = arng_half_lanes(arrangement)
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[0].reg(), src)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arng_long(src))
    return p
}

// simd_v11_long2 generates a unary long "2" instruction, e.g. SXTL2 V1.4S, V0.2D
// The instruction reads the upper half of the source, the destination has 2x element size.
function simd_v11_long2(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[0].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arng_long(arng_half_lanes(arrangement)))
    return p
}

// simd_v11_imm_long generates a long instruction with immediate, e.g. USHLL $imm, V1.4H, V0.8H
// The instruction reads the lower half of the source, the destination has 2x element size.
function simd_v11_imm_long(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let src = arng_half_lanes(arrangement)
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = v.aux_u_int8() as int64
    p.reg = simd_reg_arng(v.args[0].reg(), src)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arng_long(src))
    return p
}

// simd_v11_imm_long2 generates a long "2" instruction with immediate, e.g. USHLL2 $imm, V1.4S, V0.2D
// The instruction reads the upper half of the source, the destination has 2x element size.
function simd_v11_imm_long2(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = v.aux_u_int8() as int64
    p.reg = simd_reg_arng(v.args[0].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arng_long(arng_half_lanes(arrangement)))
    return p
}

// simd_v21_long generates a binary long instruction, e.g. UMULL V1.4H, V2.4H, V0.8H
// The instruction reads lower halves of its sources, the destination has 2x element size.
function simd_v21_long(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let src = arng_half_lanes(arrangement)
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[1].reg(), src)
    p.reg = simd_reg_arng(v.args[0].reg(), src)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arng_long(src))
    return p
}

// simd_v21_long2 generates a binary long "2" instruction, e.g. UMULL2 V1.4S, V2.4S, V0.2D
// The instruction reads upper halves of its sources, the destination has 2x element size.
function simd_v21_long2(mutable s: &ssagen::State, mutable v: &ssa::Value, arrangement: int16) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg_arng(v.args[1].reg(), arrangement)
    p.reg = simd_reg_arng(v.args[0].reg(), arrangement)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg_arng(v.reg(), arng_long(arng_half_lanes(arrangement)))
    return p
}

function ssa_gen_value(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    when v.op is {
        ssa::OP_COPY | ssa::OP_ARM64_MOV_DREG => {
            if v.type.is_memory() {
                return
            }
            let x = v.args[0].reg()
            let y = v.reg()
            if x == y {
                return
            }
            let mutable as = arm64::AMOVD
            if v.type.is_float() {
                when v.type.size() is {
                    4 => {
                        as = arm64::AFMOVS
                    }
                    8 => {
                        as = arm64::AFMOVD
                    }
                    _ => {
                        panic("bad float size")
                    }
                }
            } else if v.type.is_simd() {
                if v.type.size() == 16 {
                    simd_v11_asm(s, arm64::AVMOV, x, y, arm64::ARNG_16_B)
                    return
                } else {
                    panic("bad simd size")
                }
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_REG
            p.from.reg = x
            p.to.type = obj::TYPE_REG
            p.to.reg = y
        }
        ssa::OP_ARM64_MOV_DNOP | ssa::OP_ARM64_ZERO => {
        }
        ssa::OP_ARM64_VMOVI16_B => {
            simd_v01_imm(s, v, arm64::ARNG_16_B)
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
            ssagen::check_arg_reg(v)
            let args = v.block.func.reg_args
            if args.length() == 0 {
                break
            }
            v.block.func.reg_args = nil
            {
                let mutable i = 0
                while i < args.length() {
                    let mutable a = args[i]
                    let addr = ssagen::spill_slot_addr(a, arm64::REGSP, base::ctxt.arch.arch.fixed_frame_size)
                    if i < args.length() - 1 {
                        let mutable b = args[i + 1]
                        if a.type.size() == b.type.size() and a.type.is_float() == b.type.is_float() and b.offset == a.offset + a.type.size() {
                            let ld = load_by_type2(a.type)
                            let st = store_by_type2(a.type)
                            if ld != obj::AXXX and st != obj::AXXX {
                                s.func_info().add_spill(obj::RegSpill { reg: a.reg, reg2: b.reg, addr: addr, unspill: ld, spill: st })
                                i += 1
                                i += 1
                                continue
                            }
                        }
                    }
                    s.func_info().add_spill(obj::RegSpill { reg: a.reg, addr: addr, unspill: load_by_type(a.type), spill: store_by_type(a.type) })
                    i += 1
                }
            }
        }
        ssa::OP_ARM64_ADD | ssa::OP_ARM64_SUB | ssa::OP_ARM64_AND | ssa::OP_ARM64_OR | ssa::OP_ARM64_XOR | ssa::OP_ARM64_BIC | ssa::OP_ARM64_EON | ssa::OP_ARM64_ORN | ssa::OP_ARM64_MUL | ssa::OP_ARM64_MULW | ssa::OP_ARM64_MNEG | ssa::OP_ARM64_MNEGW | ssa::OP_ARM64_MULH | ssa::OP_ARM64_UMULH | ssa::OP_ARM64_MULL | ssa::OP_ARM64_UMULL | ssa::OP_ARM64_DIV | ssa::OP_ARM64_UDIV | ssa::OP_ARM64_DIVW | ssa::OP_ARM64_UDIVW | ssa::OP_ARM64_MOD | ssa::OP_ARM64_UMOD | ssa::OP_ARM64_MODW | ssa::OP_ARM64_UMODW | ssa::OP_ARM64_SLL | ssa::OP_ARM64_SRL | ssa::OP_ARM64_SRA | ssa::OP_ARM64_FADDS | ssa::OP_ARM64_FADDD | ssa::OP_ARM64_FSUBS | ssa::OP_ARM64_FSUBD | ssa::OP_ARM64_FMULS | ssa::OP_ARM64_FMULD | ssa::OP_ARM64_FNMULS | ssa::OP_ARM64_FNMULD | ssa::OP_ARM64_FDIVS | ssa::OP_ARM64_FDIVD | ssa::OP_ARM64_FMINS | ssa::OP_ARM64_FMIND | ssa::OP_ARM64_FMAXS | ssa::OP_ARM64_FMAXD | ssa::OP_ARM64_ROR | ssa::OP_ARM64_RORW => {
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
        ssa::OP_ARM64_FMADDS | ssa::OP_ARM64_FMADDD | ssa::OP_ARM64_FNMADDS | ssa::OP_ARM64_FNMADDD | ssa::OP_ARM64_FMSUBS | ssa::OP_ARM64_FMSUBD | ssa::OP_ARM64_FNMSUBS | ssa::OP_ARM64_FNMSUBD | ssa::OP_ARM64_MADD | ssa::OP_ARM64_MADDW | ssa::OP_ARM64_MSUB | ssa::OP_ARM64_MSUBW => {
            let rt = v.reg()
            let ra = v.args[0].reg()
            let rm = v.args[1].reg()
            let rn = v.args[2].reg()
            let mutable p = s.prog(v.op.asm())
            p.reg = ra
            p.from.type = obj::TYPE_REG
            p.from.reg = rm
            p.add_rest_source_reg(rn)
            p.to.type = obj::TYPE_REG
            p.to.reg = rt
        }
        ssa::OP_ARM64_AD_DCONST | ssa::OP_ARM64_SU_BCONST | ssa::OP_ARM64_AN_DCONST | ssa::OP_ARM64_O_RCONST | ssa::OP_ARM64_XO_RCONST | ssa::OP_ARM64_SL_LCONST | ssa::OP_ARM64_SR_LCONST | ssa::OP_ARM64_SR_ACONST | ssa::OP_ARM64_RO_RCONST | ssa::OP_ARM64_ROR_WCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_ADD_SCONSTFLAGS => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_ARM64_AD_CZEROCARRY => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = arm64::REGZERO
            p.reg = arm64::REGZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_ADC_SFLAGS | ssa::OP_ARM64_ADD_SFLAGS | ssa::OP_ARM64_SBC_SFLAGS | ssa::OP_ARM64_SUB_SFLAGS => {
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
        ssa::OP_ARM64_NEG_SFLAGS => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_ARM64_NG_CZEROCARRY => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = arm64::REGZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_EXT_RCONST | ssa::OP_ARM64_EXTR_WCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.add_rest_source_reg(v.args[0].reg())
            p.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_MV_NSHIFT_LL | ssa::OP_ARM64_NE_GSHIFT_LL => {
            genshift(s, v, v.op.asm(), 0, v.args[0].reg(), v.reg(), arm64::SHIFT_LL, v.aux_int)
        }
        ssa::OP_ARM64_MV_NSHIFT_RL | ssa::OP_ARM64_NE_GSHIFT_RL => {
            genshift(s, v, v.op.asm(), 0, v.args[0].reg(), v.reg(), arm64::SHIFT_LR, v.aux_int)
        }
        ssa::OP_ARM64_MV_NSHIFT_RA | ssa::OP_ARM64_NE_GSHIFT_RA => {
            genshift(s, v, v.op.asm(), 0, v.args[0].reg(), v.reg(), arm64::SHIFT_AR, v.aux_int)
        }
        ssa::OP_ARM64_MV_NSHIFT_RO => {
            genshift(s, v, v.op.asm(), 0, v.args[0].reg(), v.reg(), arm64::SHIFT_ROR, v.aux_int)
        }
        ssa::OP_ARM64_AD_DSHIFT_LL | ssa::OP_ARM64_SU_BSHIFT_LL | ssa::OP_ARM64_AN_DSHIFT_LL | ssa::OP_ARM64_O_RSHIFT_LL | ssa::OP_ARM64_XO_RSHIFT_LL | ssa::OP_ARM64_EO_NSHIFT_LL | ssa::OP_ARM64_OR_NSHIFT_LL | ssa::OP_ARM64_BI_CSHIFT_LL => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg(), arm64::SHIFT_LL, v.aux_int)
        }
        ssa::OP_ARM64_AD_DSHIFT_RL | ssa::OP_ARM64_SU_BSHIFT_RL | ssa::OP_ARM64_AN_DSHIFT_RL | ssa::OP_ARM64_O_RSHIFT_RL | ssa::OP_ARM64_XO_RSHIFT_RL | ssa::OP_ARM64_EO_NSHIFT_RL | ssa::OP_ARM64_OR_NSHIFT_RL | ssa::OP_ARM64_BI_CSHIFT_RL => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg(), arm64::SHIFT_LR, v.aux_int)
        }
        ssa::OP_ARM64_AD_DSHIFT_RA | ssa::OP_ARM64_SU_BSHIFT_RA | ssa::OP_ARM64_AN_DSHIFT_RA | ssa::OP_ARM64_O_RSHIFT_RA | ssa::OP_ARM64_XO_RSHIFT_RA | ssa::OP_ARM64_EO_NSHIFT_RA | ssa::OP_ARM64_OR_NSHIFT_RA | ssa::OP_ARM64_BI_CSHIFT_RA => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg(), arm64::SHIFT_AR, v.aux_int)
        }
        ssa::OP_ARM64_AN_DSHIFT_RO | ssa::OP_ARM64_O_RSHIFT_RO | ssa::OP_ARM64_XO_RSHIFT_RO | ssa::OP_ARM64_EO_NSHIFT_RO | ssa::OP_ARM64_OR_NSHIFT_RO | ssa::OP_ARM64_BI_CSHIFT_RO => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), v.reg(), arm64::SHIFT_ROR, v.aux_int)
        }
        ssa::OP_ARM64_MOV_DCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_FMOV_SCONST | ssa::OP_ARM64_FMOV_DCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_FCONST
            p.from.val = math::float64frombits(v.aux_int as uint64)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_FCMPS0 | ssa::OP_ARM64_FCMPD0 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_FCONST
            p.from.val = math::float64frombits(0)
            p.reg = v.args[0].reg()
        }
        ssa::OP_ARM64_CMP | ssa::OP_ARM64_CMPW | ssa::OP_ARM64_CMN | ssa::OP_ARM64_CMNW | ssa::OP_ARM64_TST | ssa::OP_ARM64_TSTW | ssa::OP_ARM64_FCMPS | ssa::OP_ARM64_FCMPD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.reg = v.args[0].reg()
        }
        ssa::OP_ARM64_CM_PCONST | ssa::OP_ARM64_CMP_WCONST | ssa::OP_ARM64_CM_NCONST | ssa::OP_ARM64_CMN_WCONST | ssa::OP_ARM64_TS_TCONST | ssa::OP_ARM64_TST_WCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[0].reg()
        }
        ssa::OP_ARM64_CM_PSHIFT_LL | ssa::OP_ARM64_CM_NSHIFT_LL | ssa::OP_ARM64_TS_TSHIFT_LL => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), 0, arm64::SHIFT_LL, v.aux_int)
        }
        ssa::OP_ARM64_CM_PSHIFT_RL | ssa::OP_ARM64_CM_NSHIFT_RL | ssa::OP_ARM64_TS_TSHIFT_RL => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), 0, arm64::SHIFT_LR, v.aux_int)
        }
        ssa::OP_ARM64_CM_PSHIFT_RA | ssa::OP_ARM64_CM_NSHIFT_RA | ssa::OP_ARM64_TS_TSHIFT_RA => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), 0, arm64::SHIFT_AR, v.aux_int)
        }
        ssa::OP_ARM64_TS_TSHIFT_RO => {
            genshift(s, v, v.op.asm(), v.args[0].reg(), v.args[1].reg(), 0, arm64::SHIFT_ROR, v.aux_int)
        }
        ssa::OP_ARM64_MOV_DADDR => {
            let mutable p = s.prog(arm64::AMOVD)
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
        ssa::OP_ARM64_MOV_BLOAD | ssa::OP_ARM64_MOVB_ULOAD | ssa::OP_ARM64_MOV_HLOAD | ssa::OP_ARM64_MOVH_ULOAD | ssa::OP_ARM64_MOV_WLOAD | ssa::OP_ARM64_MOVW_ULOAD | ssa::OP_ARM64_MOV_DLOAD | ssa::OP_ARM64_FMOV_SLOAD | ssa::OP_ARM64_FMOV_DLOAD | ssa::OP_ARM64_FMOV_QLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_LDP | ssa::OP_ARM64_LDPW | ssa::OP_ARM64_LDPSW | ssa::OP_ARM64_FLDPD | ssa::OP_ARM64_FLDPS | ssa::OP_ARM64_FLDPQ => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REGREG
            p.to.reg = v.reg0()
            p.to.offset = v.reg1() as int64
        }
        ssa::OP_ARM64_MOV_BLOADIDX | ssa::OP_ARM64_MOVB_ULOADIDX | ssa::OP_ARM64_MOV_HLOADIDX | ssa::OP_ARM64_MOVH_ULOADIDX | ssa::OP_ARM64_MOV_WLOADIDX | ssa::OP_ARM64_MOVW_ULOADIDX | ssa::OP_ARM64_MOV_DLOADIDX | ssa::OP_ARM64_FMOV_SLOADIDX | ssa::OP_ARM64_FMOV_DLOADIDX | ssa::OP_ARM64_MOV_HLOADIDX2 | ssa::OP_ARM64_MOVH_ULOADIDX2 | ssa::OP_ARM64_MOV_WLOADIDX4 | ssa::OP_ARM64_MOVW_ULOADIDX4 | ssa::OP_ARM64_MOV_DLOADIDX8 | ssa::OP_ARM64_FMOV_DLOADIDX8 | ssa::OP_ARM64_FMOV_SLOADIDX4 => {
            let mutable p = s.prog(v.op.asm())
            p.from = gen_indexed_operand(v.op, v.args[0].reg(), v.args[1].reg())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_LDAR | ssa::OP_ARM64_LDARB | ssa::OP_ARM64_LDARW => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_ARM64_MOV_BSTORE | ssa::OP_ARM64_MOV_HSTORE | ssa::OP_ARM64_MOV_WSTORE | ssa::OP_ARM64_MOV_DSTORE | ssa::OP_ARM64_FMOV_SSTORE | ssa::OP_ARM64_FMOV_DSTORE | ssa::OP_ARM64_FMOV_QSTORE | ssa::OP_ARM64_STLRB | ssa::OP_ARM64_STLR | ssa::OP_ARM64_STLRW => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_ARM64_MOV_BSTOREIDX | ssa::OP_ARM64_MOV_HSTOREIDX | ssa::OP_ARM64_MOV_WSTOREIDX | ssa::OP_ARM64_MOV_DSTOREIDX | ssa::OP_ARM64_FMOV_SSTOREIDX | ssa::OP_ARM64_FMOV_DSTOREIDX | ssa::OP_ARM64_MOV_HSTOREIDX2 | ssa::OP_ARM64_MOV_WSTOREIDX4 | ssa::OP_ARM64_FMOV_SSTOREIDX4 | ssa::OP_ARM64_MOV_DSTOREIDX8 | ssa::OP_ARM64_FMOV_DSTOREIDX8 => {
            let mutable p = s.prog(v.op.asm())
            p.to = gen_indexed_operand(v.op, v.args[0].reg(), v.args[1].reg())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
        }
        ssa::OP_ARM64_STP | ssa::OP_ARM64_STPW | ssa::OP_ARM64_FSTPD | ssa::OP_ARM64_FSTPS | ssa::OP_ARM64_FSTPQ => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REGREG
            p.from.reg = v.args[1].reg()
            p.from.offset = v.args[2].reg() as int64
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_ARM64_BFI | ssa::OP_ARM64_BFXIL => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int >> 8
            p.add_rest_source_const(v.aux_int & 0xff)
            p.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_SBFIZ | ssa::OP_ARM64_SBFX | ssa::OP_ARM64_UBFIZ | ssa::OP_ARM64_UBFX => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int >> 8
            p.add_rest_source_const(v.aux_int & 0xff)
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE64 | ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE32 | ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE8 => {
            let mutable ld: obj::As = 0
            let mutable st: obj::As = 0
            when v.op is {
                ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE8 => {
                    ld = arm64::ALDAXRB
                    st = arm64::ASTLXRB
                }
                ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE32 => {
                    ld = arm64::ALDAXRW
                    st = arm64::ASTLXRW
                }
                ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE64 => {
                    ld = arm64::ALDAXR
                    st = arm64::ASTLXR
                }
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg0()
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
            p1.reg_to2 = arm64::REGTMP
            let mutable p2 = s.prog(arm64::ACBNZ)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = arm64::REGTMP
            p2.to.type = obj::TYPE_BRANCH
            p2.to.set_target(p)
        }
        ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE64_VARIANT | ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE32_VARIANT | ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE8_VARIANT => {
            let mutable swap: obj::As = 0
            when v.op is {
                ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE8_VARIANT => {
                    swap = arm64::ASWPALB
                }
                ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE32_VARIANT => {
                    swap = arm64::ASWPALW
                }
                ssa::OP_ARM64_LOWERED_ATOMIC_EXCHANGE64_VARIANT => {
                    swap = arm64::ASWPALD
                }
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg0()
            let mutable p = s.prog(swap)
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.to.type = obj::TYPE_MEM
            p.to.reg = r0
            p.reg_to2 = out
        }
        ssa::OP_ARM64_LOWERED_ATOMIC_ADD64 | ssa::OP_ARM64_LOWERED_ATOMIC_ADD32 => {
            let mutable ld = arm64::ALDAXR
            let mutable st = arm64::ASTLXR
            if v.op == ssa::OP_ARM64_LOWERED_ATOMIC_ADD32 {
                ld = arm64::ALDAXRW
                st = arm64::ASTLXRW
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg0()
            let mutable p = s.prog(ld)
            p.from.type = obj::TYPE_MEM
            p.from.reg = r0
            p.to.type = obj::TYPE_REG
            p.to.reg = out
            let mutable p1 = s.prog(arm64::AADD)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r1
            p1.to.type = obj::TYPE_REG
            p1.to.reg = out
            let mutable p2 = s.prog(st)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = out
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = r0
            p2.reg_to2 = arm64::REGTMP
            let mutable p3 = s.prog(arm64::ACBNZ)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = arm64::REGTMP
            p3.to.type = obj::TYPE_BRANCH
            p3.to.set_target(p)
        }
        ssa::OP_ARM64_LOWERED_ATOMIC_ADD64_VARIANT | ssa::OP_ARM64_LOWERED_ATOMIC_ADD32_VARIANT => {
            let mutable op = arm64::ALDADDALD
            if v.op == ssa::OP_ARM64_LOWERED_ATOMIC_ADD32_VARIANT {
                op = arm64::ALDADDALW
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg0()
            let mutable p = s.prog(op)
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.to.type = obj::TYPE_MEM
            p.to.reg = r0
            p.reg_to2 = out
            let mutable p1 = s.prog(arm64::AADD)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r1
            p1.to.type = obj::TYPE_REG
            p1.to.reg = out
        }
        ssa::OP_ARM64_LOWERED_ATOMIC_CAS64 | ssa::OP_ARM64_LOWERED_ATOMIC_CAS32 => {
            let mutable ld = arm64::ALDAXR
            let mutable st = arm64::ASTLXR
            let mutable cmp = arm64::ACMP
            if v.op == ssa::OP_ARM64_LOWERED_ATOMIC_CAS32 {
                ld = arm64::ALDAXRW
                st = arm64::ASTLXRW
                cmp = arm64::ACMPW
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let r2 = v.args[2].reg()
            let out = v.reg0()
            let mutable p = s.prog(ld)
            p.from.type = obj::TYPE_MEM
            p.from.reg = r0
            p.to.type = obj::TYPE_REG
            p.to.reg = arm64::REGTMP
            let mutable p1 = s.prog(cmp)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r1
            p1.reg = arm64::REGTMP
            let mutable p2 = s.prog(arm64::ABNE)
            p2.to.type = obj::TYPE_BRANCH
            let mutable p3 = s.prog(st)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = r2
            p3.to.type = obj::TYPE_MEM
            p3.to.reg = r0
            p3.reg_to2 = arm64::REGTMP
            let mutable p4 = s.prog(arm64::ACBNZ)
            p4.from.type = obj::TYPE_REG
            p4.from.reg = arm64::REGTMP
            p4.to.type = obj::TYPE_BRANCH
            p4.to.set_target(p)
            let mutable p5 = s.prog(arm64::ACSET)
            p5.from.type = obj::TYPE_SPECIAL
            p5.from.offset = arm64::SPOP_EQ as int64
            p5.to.type = obj::TYPE_REG
            p5.to.reg = out
            p2.to.set_target(p5)
        }
        ssa::OP_ARM64_LOWERED_ATOMIC_CAS64_VARIANT | ssa::OP_ARM64_LOWERED_ATOMIC_CAS32_VARIANT => {
            let mutable cas = arm64::ACASALD
            let mutable cmp = arm64::ACMP
            let mutable mov = arm64::AMOVD
            if v.op == ssa::OP_ARM64_LOWERED_ATOMIC_CAS32_VARIANT {
                cas = arm64::ACASALW
                cmp = arm64::ACMPW
                mov = arm64::AMOVW
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let r2 = v.args[2].reg()
            let out = v.reg0()
            let mutable p = s.prog(mov)
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = arm64::REGTMP
            let mutable p1 = s.prog(cas)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = arm64::REGTMP
            p1.to.type = obj::TYPE_MEM
            p1.to.reg = r0
            p1.reg_to2 = r2
            let mutable p2 = s.prog(cmp)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = r1
            p2.reg = arm64::REGTMP
            let mutable p3 = s.prog(arm64::ACSET)
            p3.from.type = obj::TYPE_SPECIAL
            p3.from.offset = arm64::SPOP_EQ as int64
            p3.to.type = obj::TYPE_REG
            p3.to.reg = out
        }
        ssa::OP_ARM64_LOWERED_ATOMIC_AND64 | ssa::OP_ARM64_LOWERED_ATOMIC_OR64 | ssa::OP_ARM64_LOWERED_ATOMIC_AND32 | ssa::OP_ARM64_LOWERED_ATOMIC_OR32 | ssa::OP_ARM64_LOWERED_ATOMIC_AND8 | ssa::OP_ARM64_LOWERED_ATOMIC_OR8 => {
            let mutable ld = arm64::ALDAXR
            let mutable st = arm64::ASTLXR
            if v.op == ssa::OP_ARM64_LOWERED_ATOMIC_AND32 or v.op == ssa::OP_ARM64_LOWERED_ATOMIC_OR32 {
                ld = arm64::ALDAXRW
                st = arm64::ASTLXRW
            }
            if v.op == ssa::OP_ARM64_LOWERED_ATOMIC_AND8 or v.op == ssa::OP_ARM64_LOWERED_ATOMIC_OR8 {
                ld = arm64::ALDAXRB
                st = arm64::ASTLXRB
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg0()
            let tmp = v.reg_tmp()
            let mutable p = s.prog(ld)
            p.from.type = obj::TYPE_MEM
            p.from.reg = r0
            p.to.type = obj::TYPE_REG
            p.to.reg = out
            let mutable p1 = s.prog(v.op.asm())
            p1.from.type = obj::TYPE_REG
            p1.from.reg = r1
            p1.reg = out
            p1.to.type = obj::TYPE_REG
            p1.to.reg = tmp
            let mutable p2 = s.prog(st)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = tmp
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = r0
            p2.reg_to2 = arm64::REGTMP
            let mutable p3 = s.prog(arm64::ACBNZ)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = arm64::REGTMP
            p3.to.type = obj::TYPE_BRANCH
            p3.to.set_target(p)
        }
        ssa::OP_ARM64_LOWERED_ATOMIC_AND8_VARIANT | ssa::OP_ARM64_LOWERED_ATOMIC_AND32_VARIANT | ssa::OP_ARM64_LOWERED_ATOMIC_AND64_VARIANT => {
            let mutable atomic_clear = arm64::ALDCLRALD
            if v.op == ssa::OP_ARM64_LOWERED_ATOMIC_AND32_VARIANT {
                atomic_clear = arm64::ALDCLRALW
            }
            if v.op == ssa::OP_ARM64_LOWERED_ATOMIC_AND8_VARIANT {
                atomic_clear = arm64::ALDCLRALB
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg0()
            let mutable p = s.prog(arm64::AMVN)
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.to.type = obj::TYPE_REG
            p.to.reg = arm64::REGTMP
            let mutable p1 = s.prog(atomic_clear)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = arm64::REGTMP
            p1.to.type = obj::TYPE_MEM
            p1.to.reg = r0
            p1.reg_to2 = out
        }
        ssa::OP_ARM64_LOWERED_ATOMIC_OR8_VARIANT | ssa::OP_ARM64_LOWERED_ATOMIC_OR32_VARIANT | ssa::OP_ARM64_LOWERED_ATOMIC_OR64_VARIANT => {
            let mutable atomic_or = arm64::ALDORALD
            if v.op == ssa::OP_ARM64_LOWERED_ATOMIC_OR32_VARIANT {
                atomic_or = arm64::ALDORALW
            }
            if v.op == ssa::OP_ARM64_LOWERED_ATOMIC_OR8_VARIANT {
                atomic_or = arm64::ALDORALB
            }
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            let out = v.reg0()
            let mutable p = s.prog(atomic_or)
            p.from.type = obj::TYPE_REG
            p.from.reg = r1
            p.to.type = obj::TYPE_MEM
            p.to.reg = r0
            p.reg_to2 = out
        }
        ssa::OP_ARM64_MOV_BREG | ssa::OP_ARM64_MOVB_UREG | ssa::OP_ARM64_MOV_HREG | ssa::OP_ARM64_MOVH_UREG | ssa::OP_ARM64_MOV_WREG | ssa::OP_ARM64_MOVW_UREG => {
            let mutable a = v.args[0]
            while a.op == ssa::OP_COPY or a.op == ssa::OP_ARM64_MOV_DREG {
                a = a.args[0]
            }
            if a.op == ssa::OP_LOAD_REG {
                let mutable t = a.type
                when {
                    v.op == ssa::OP_ARM64_MOV_BREG and t.size() == 1 and t.is_signed() | v.op == ssa::OP_ARM64_MOVB_UREG and t.size() == 1 and not t.is_signed() | v.op == ssa::OP_ARM64_MOV_HREG and t.size() == 2 and t.is_signed() | v.op == ssa::OP_ARM64_MOVH_UREG and t.size() == 2 and not t.is_signed() | v.op == ssa::OP_ARM64_MOV_WREG and t.size() == 4 and t.is_signed() | v.op == ssa::OP_ARM64_MOVW_UREG and t.size() == 4 and not t.is_signed() => {
                        if v.reg() == v.args[0].reg() {
                            return
                        }
                        let mutable p = s.prog(arm64::AMOVD)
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
        ssa::OP_ARM64_MVN | ssa::OP_ARM64_NEG | ssa::OP_ARM64_FABSD | ssa::OP_ARM64_FABSS | ssa::OP_ARM64_FMOV_DFPGP | ssa::OP_ARM64_FMOV_DGPFP | ssa::OP_ARM64_FMOV_SFPGP | ssa::OP_ARM64_FMOV_SGPFP | ssa::OP_ARM64_FNEGS | ssa::OP_ARM64_FNEGD | ssa::OP_ARM64_FSQRTS | ssa::OP_ARM64_FSQRTD | ssa::OP_ARM64_FCVTZSSW | ssa::OP_ARM64_FCVTZSDW | ssa::OP_ARM64_FCVTZUSW | ssa::OP_ARM64_FCVTZUDW | ssa::OP_ARM64_FCVTZSS | ssa::OP_ARM64_FCVTZSD | ssa::OP_ARM64_FCVTZUS | ssa::OP_ARM64_FCVTZUD | ssa::OP_ARM64_SCVTFWS | ssa::OP_ARM64_SCVTFWD | ssa::OP_ARM64_SCVTFS | ssa::OP_ARM64_SCVTFD | ssa::OP_ARM64_UCVTFWS | ssa::OP_ARM64_UCVTFWD | ssa::OP_ARM64_UCVTFS | ssa::OP_ARM64_UCVTFD | ssa::OP_ARM64_FCVTSD | ssa::OP_ARM64_FCVTDS | ssa::OP_ARM64_REV | ssa::OP_ARM64_REVW | ssa::OP_ARM64_REV16 | ssa::OP_ARM64_REV16_W | ssa::OP_ARM64_RBIT | ssa::OP_ARM64_RBITW | ssa::OP_ARM64_CLZ | ssa::OP_ARM64_CLZW | ssa::OP_ARM64_FRINTAD | ssa::OP_ARM64_FRINTMD | ssa::OP_ARM64_FRINTND | ssa::OP_ARM64_FRINTPD | ssa::OP_ARM64_FRINTZD | ssa::OP_ARM64_FRINTAS | ssa::OP_ARM64_FRINTMS | ssa::OP_ARM64_FRINTNS | ssa::OP_ARM64_FRINTPS | ssa::OP_ARM64_FRINTZS => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_LOWERED_ROUND32_F | ssa::OP_ARM64_LOWERED_ROUND64_F => {
        }
        ssa::OP_ARM64_VCNT => {
            simd_v11(s, v, arm64::ARNG_8_B)
        }
        ssa::OP_ARM64_VUADDLV => {
            simd_v11_scalar(s, v, arm64::ARNG_8_B)
        }
        ssa::OP_ARM64_CSEL | ssa::OP_ARM64_CSEL0 => {
            let mutable r1 = arm64::REGZERO as int16
            if v.op != ssa::OP_ARM64_CSEL0 {
                r1 = v.args[1].reg()
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_SPECIAL
            let cond_code = cond_bits[v.aux_int as ssa::Op]
            p.from.offset = cond_code as int64
            p.reg = v.args[0].reg()
            p.add_rest_source_reg(r1)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_CSINC | ssa::OP_ARM64_CSINV | ssa::OP_ARM64_CSNEG => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_SPECIAL
            let cond_code = cond_bits[v.aux_int as ssa::Op]
            p.from.offset = cond_code as int64
            p.reg = v.args[0].reg()
            p.add_rest_source_reg(v.args[1].reg())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_CSETM => {
            let mutable p = s.prog(arm64::ACSETM)
            p.from.type = obj::TYPE_SPECIAL
            let cond_code = cond_bits[v.aux_int as ssa::Op]
            p.from.offset = cond_code as int64
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_CCMP | ssa::OP_ARM64_CCMN | ssa::OP_ARM64_CCM_PCONST | ssa::OP_ARM64_CCM_NCONST | ssa::OP_ARM64_CCMPW | ssa::OP_ARM64_CCMNW | ssa::OP_ARM64_CCMP_WCONST | ssa::OP_ARM64_CCMN_WCONST => {
            let mutable p = s.prog(v.op.asm())
            p.reg = v.args[0].reg()
            let params = v.aux_arm64_conditional_params()
            p.from.type = obj::TYPE_SPECIAL
            p.from.offset = cond_bits[params.cond()] as int64
            let (const_value, ok) = params.const_value()
            if ok {
                p.add_rest_source_const(const_value)
            } else {
                p.add_rest_source_reg(v.args[1].reg())
            }
            p.to.type = obj::TYPE_CONST
            p.to.offset = params.nzcv()
        }
        ssa::OP_ARM64_LOWERED_ZERO => {
            let ptr_reg = v.args[0].reg()
            let mutable n = v.aux_int
            if n < 16 {
                v.fatalf("Zero too small %d", n)
            }
            let mutable off: int64 = 0
            while n >= 16 {
                zero16(s, ptr_reg, off, false)
                off += 16
                n -= 16
            }
            if n > 8 {
                zero8(s, ptr_reg, off)
                off += 8
                n -= 8
            }
            if n != 0 {
                zero8(s, ptr_reg, off + n - 8)
            }
        }
        ssa::OP_ARM64_LOWERED_ZERO_LOOP => {
            let ptr_reg = v.args[0].reg()
            let count_reg = v.reg_tmp()
            let mutable n = v.aux_int
            let loop_size = 64 as int64
            if n < 3 * loop_size {
                v.fatalf("ZeroLoop size too small %d", n)
            }
            let mutable p = s.prog(arm64::AMOVD)
            p.from.type = obj::TYPE_CONST
            p.from.offset = n / loop_size
            p.to.type = obj::TYPE_REG
            p.to.reg = count_reg
            let cnt_init = p
            for _ in 0..<loop_size / 16 {
                zero16(s, ptr_reg, 0, true)
            }
            p = s.prog(arm64::ASUB)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 1
            p.to.type = obj::TYPE_REG
            p.to.reg = count_reg
            p = s.prog(arm64::ACBNZ)
            p.from.type = obj::TYPE_REG
            p.from.reg = count_reg
            p.to.type = obj::TYPE_BRANCH
            p.to.set_target(cnt_init.link)
            n %= loop_size
            let mutable off: int64 = 0
            while n >= 16 {
                zero16(s, ptr_reg, off, false)
                off += 16
                n -= 16
            }
            if n > 8 {
                zero8(s, ptr_reg, off)
                off += 8
                n -= 8
            }
            if n != 0 {
                zero8(s, ptr_reg, off + n - 8)
            }
        }
        ssa::OP_ARM64_LOWERED_MOVE => {
            let dst_reg = v.args[0].reg()
            let src_reg = v.args[1].reg()
            if dst_reg == src_reg {
                break
            }
            let tmp_reg1 = arm64::REG_R25 as int16
            let tmp_f_reg1 = arm64::REG_F16 as int16
            let tmp_f_reg2 = arm64::REG_F17 as int16
            let mutable n = v.aux_int
            if n < 16 {
                v.fatalf("Move too small %d", n)
            }
            let mutable off: int64 = 0
            while n >= 32 {
                move32(s, src_reg, dst_reg, tmp_f_reg1, tmp_f_reg2, off, false)
                off += 32
                n -= 32
            }
            while n >= 16 {
                move16(s, src_reg, dst_reg, tmp_f_reg1, off, false)
                off += 16
                n -= 16
            }
            if n > 8 {
                move8(s, src_reg, dst_reg, tmp_reg1, off)
                off += 8
                n -= 8
            }
            if n != 0 {
                move8(s, src_reg, dst_reg, tmp_reg1, off + n - 8)
            }
        }
        ssa::OP_ARM64_LOWERED_MOVE_LOOP => {
            let dst_reg = v.args[0].reg()
            let src_reg = v.args[1].reg()
            if dst_reg == src_reg {
                break
            }
            let count_reg = arm64::REG_R24 as int16
            let tmp_reg1 = arm64::REG_R25 as int16
            let tmp_f_reg1 = arm64::REG_F16 as int16
            let tmp_f_reg2 = arm64::REG_F17 as int16
            let mutable n = v.aux_int
            let loop_size = 64 as int64
            if n < 3 * loop_size {
                v.fatalf("ZeroLoop size too small %d", n)
            }
            let mutable p = s.prog(arm64::AMOVD)
            p.from.type = obj::TYPE_CONST
            p.from.offset = n / loop_size
            p.to.type = obj::TYPE_REG
            p.to.reg = count_reg
            let cnt_init = p
            for _ in 0..<loop_size / 32 {
                move32(s, src_reg, dst_reg, tmp_f_reg1, tmp_f_reg2, 0, true)
            }
            p = s.prog(arm64::ASUB)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 1
            p.to.type = obj::TYPE_REG
            p.to.reg = count_reg
            p = s.prog(arm64::ACBNZ)
            p.from.type = obj::TYPE_REG
            p.from.reg = count_reg
            p.to.type = obj::TYPE_BRANCH
            p.to.set_target(cnt_init.link)
            n %= loop_size
            let mutable off: int64 = 0
            while n >= 32 {
                move32(s, src_reg, dst_reg, tmp_f_reg1, tmp_f_reg2, off, false)
                off += 32
                n -= 32
            }
            while n >= 16 {
                move16(s, src_reg, dst_reg, tmp_f_reg1, off, false)
                off += 16
                n -= 16
            }
            if n > 8 {
                move8(s, src_reg, dst_reg, tmp_reg1, off)
                off += 8
                n -= 8
            }
            if n != 0 {
                move8(s, src_reg, dst_reg, tmp_reg1, off + n - 8)
            }
        }
        ssa::OP_ARM64_CAL_LSTATIC | ssa::OP_ARM64_CAL_LCLOSURE | ssa::OP_ARM64_CAL_LINTER => {
            s.call(v)
        }
        ssa::OP_ARM64_CAL_LTAIL | ssa::OP_ARM64_CAL_LTAILINTER => {
            s.tail_call(v)
        }
        ssa::OP_ARM64_LOWERED_WB => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.gc_write_barrier[v.aux_int - 1]
        }
        ssa::OP_ARM64_LOWERED_MEM_EQ => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.memequal
        }
        ssa::OP_ARM64_LOWERED_PANIC_BOUNDS_RR | ssa::OP_ARM64_LOWERED_PANIC_BOUNDS_RC | ssa::OP_ARM64_LOWERED_PANIC_BOUNDS_CR | ssa::OP_ARM64_LOWERED_PANIC_BOUNDS_CC => {
            let (code, signed) = (v.aux_int as ssa::BoundsKind).code()
            let mutable x_is_reg = false
            let mutable y_is_reg = false
            let mutable x_val = 0
            let mutable y_val = 0
            when v.op is {
                ssa::OP_ARM64_LOWERED_PANIC_BOUNDS_RR => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - arm64::REG_R0) as integer
                    y_is_reg = true
                    y_val = (v.args[1].reg() - arm64::REG_R0) as integer
                }
                ssa::OP_ARM64_LOWERED_PANIC_BOUNDS_RC => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - arm64::REG_R0) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        if y_val == x_val {
                            y_val = 1
                        }
                        let mutable p = s.prog(arm64::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm64::REG_R0 + (y_val as int16)
                    }
                }
                ssa::OP_ARM64_LOWERED_PANIC_BOUNDS_CR => {
                    y_is_reg = true
                    y_val = (v.args[0].reg() - arm64::REG_R0) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        if x_val == y_val {
                            x_val = 1
                        }
                        let mutable p = s.prog(arm64::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm64::REG_R0 + (x_val as int16)
                    }
                }
                ssa::OP_ARM64_LOWERED_PANIC_BOUNDS_CC => {
                    let mutable c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cx
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        x_is_reg = true
                        let mutable p = s.prog(arm64::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm64::REG_R0 + (x_val as int16)
                    }
                    c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cy
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        y_val = 1
                        let mutable p = s.prog(arm64::AMOVD)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = arm64::REG_R0 + (y_val as int16)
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
        ssa::OP_ARM64_LOWERED_NIL_CHECK => {
            let mutable p = s.prog(arm64::AMOVB)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = arm64::REGTMP
            if logopt::enabled() {
                logopt::log_opt(v.pos, "nilcheck", "genssa", v.block.func.name)
            }
            if base::debug.nil_val != 0 and v.pos.line() > 1 {
                base::warnf_at(v.pos, "generated nil check")
            }
        }
        ssa::OP_ARM64_EQUAL | ssa::OP_ARM64_NOT_EQUAL | ssa::OP_ARM64_LESS_THAN | ssa::OP_ARM64_LESS_EQUAL | ssa::OP_ARM64_GREATER_THAN | ssa::OP_ARM64_GREATER_EQUAL | ssa::OP_ARM64_LESS_THAN_U | ssa::OP_ARM64_LESS_EQUAL_U | ssa::OP_ARM64_GREATER_THAN_U | ssa::OP_ARM64_GREATER_EQUAL_U | ssa::OP_ARM64_LESS_THAN_F | ssa::OP_ARM64_LESS_EQUAL_F | ssa::OP_ARM64_GREATER_THAN_F | ssa::OP_ARM64_GREATER_EQUAL_F | ssa::OP_ARM64_NOT_LESS_THAN_F | ssa::OP_ARM64_NOT_LESS_EQUAL_F | ssa::OP_ARM64_NOT_GREATER_THAN_F | ssa::OP_ARM64_NOT_GREATER_EQUAL_F | ssa::OP_ARM64_LESS_THAN_NOOV | ssa::OP_ARM64_GREATER_EQUAL_NOOV => {
            let mutable p = s.prog(arm64::ACSET)
            p.from.type = obj::TYPE_SPECIAL
            let cond_code = cond_bits[v.op]
            p.from.offset = cond_code as int64
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_PRFM => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_CONST
            p.to.offset = v.aux_int
        }
        ssa::OP_ARM64_LOWERED_GET_CLOSURE_PTR => {
            ssagen::check_lowered_get_closure_ptr(v)
        }
        ssa::OP_ARM64_LOWERED_GET_CALLER_SP => {
            let mutable p = s.prog(arm64::AMOVD)
            p.from.type = obj::TYPE_ADDR
            p.from.offset = -base::ctxt.arch.arch.fixed_frame_size
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_LOWERED_GET_CALLER_PC => {
            let mutable p = s.prog(obj::AGETCALLERPC)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARM64_DMB => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
        }
        ssa::OP_ARM64_FLAG_CONSTANT => {
            v.fatalf("FlagConstant op should never make it to codegen %v", v.long_string())
        }
        ssa::OP_ARM64_INVERT_FLAGS => {
            v.fatalf("InvertFlags should never make it to codegen %v", v.long_string())
        }
        ssa::OP_CLOBBER => {
            let mutable p = s.prog(arm64::AMOVW)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 0xdeaddead
            p.to.type = obj::TYPE_REG
            p.to.reg = arm64::REGTMP
            p = s.prog(arm64::AMOVW)
            p.from.type = obj::TYPE_REG
            p.from.reg = arm64::REGTMP
            p.to.type = obj::TYPE_MEM
            p.to.reg = arm64::REGSP
            ssagen::add_aux(&p.to, v)
            p = s.prog(arm64::AMOVW)
            p.from.type = obj::TYPE_REG
            p.from.reg = arm64::REGTMP
            p.to.type = obj::TYPE_MEM
            p.to.reg = arm64::REGSP
            ssagen::add_aux2(&p.to, v, v.aux_int + 4)
        }
        ssa::OP_CLOBBER_REG => {
            let x = 0xdeaddeaddeaddead as uint64
            let mutable p = s.prog(arm64::AMOVD)
            p.from.type = obj::TYPE_CONST
            p.from.offset = x as int64
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        _ => {
            if not ssa_gen_simd_value(s, v) {
                v.fatalf("genValue not implemented: %s", v.long_string())
            }
        }
    }
}

let cond_bits: {ssa::Op: arm64::SpecialOperand} = {
    ssa::OP_ARM64_EQUAL: arm64::SPOP_EQ,
    ssa::OP_ARM64_NOT_EQUAL: arm64::SPOP_NE,
    ssa::OP_ARM64_LESS_THAN: arm64::SPOP_LT,
    ssa::OP_ARM64_LESS_THAN_U: arm64::SPOP_LO,
    ssa::OP_ARM64_LESS_EQUAL: arm64::SPOP_LE,
    ssa::OP_ARM64_LESS_EQUAL_U: arm64::SPOP_LS,
    ssa::OP_ARM64_GREATER_THAN: arm64::SPOP_GT,
    ssa::OP_ARM64_GREATER_THAN_U: arm64::SPOP_HI,
    ssa::OP_ARM64_GREATER_EQUAL: arm64::SPOP_GE,
    ssa::OP_ARM64_GREATER_EQUAL_U: arm64::SPOP_HS,
    ssa::OP_ARM64_LESS_THAN_F: arm64::SPOP_MI,
    ssa::OP_ARM64_LESS_EQUAL_F: arm64::SPOP_LS,
    ssa::OP_ARM64_GREATER_THAN_F: arm64::SPOP_GT,
    ssa::OP_ARM64_GREATER_EQUAL_F: arm64::SPOP_GE,
    ssa::OP_ARM64_NOT_LESS_THAN_F: arm64::SPOP_PL,
    ssa::OP_ARM64_NOT_LESS_EQUAL_F: arm64::SPOP_HI,
    ssa::OP_ARM64_NOT_GREATER_THAN_F: arm64::SPOP_LE,
    ssa::OP_ARM64_NOT_GREATER_EQUAL_F: arm64::SPOP_LT,
    ssa::OP_ARM64_LESS_THAN_NOOV: arm64::SPOP_MI,
    ssa::OP_ARM64_GREATER_EQUAL_NOOV: arm64::SPOP_PL,
}

let block_jump: {ssa::BlockKind: struct { asm: obj::As, invasm: obj::As }} = {
    ssa::BLOCK_ARM64_EQ: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABEQ, invasm: arm64::ABNE },
    ssa::BLOCK_ARM64_NE: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABNE, invasm: arm64::ABEQ },
    ssa::BLOCK_ARM64_LT: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABLT, invasm: arm64::ABGE },
    ssa::BLOCK_ARM64_GE: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABGE, invasm: arm64::ABLT },
    ssa::BLOCK_ARM64_LE: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABLE, invasm: arm64::ABGT },
    ssa::BLOCK_ARM64_GT: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABGT, invasm: arm64::ABLE },
    ssa::BLOCK_ARM64_ULT: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABLO, invasm: arm64::ABHS },
    ssa::BLOCK_ARM64_UGE: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABHS, invasm: arm64::ABLO },
    ssa::BLOCK_ARM64_UGT: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABHI, invasm: arm64::ABLS },
    ssa::BLOCK_ARM64_ULE: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABLS, invasm: arm64::ABHI },
    ssa::BLOCK_ARM64_Z: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ACBZ, invasm: arm64::ACBNZ },
    ssa::BLOCK_ARM64_NZ: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ACBNZ, invasm: arm64::ACBZ },
    ssa::BLOCK_ARM64_ZW: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ACBZW, invasm: arm64::ACBNZW },
    ssa::BLOCK_ARM64_NZW: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ACBNZW, invasm: arm64::ACBZW },
    ssa::BLOCK_ARM64_TBZ: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ATBZ, invasm: arm64::ATBNZ },
    ssa::BLOCK_ARM64_TBNZ: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ATBNZ, invasm: arm64::ATBZ },
    ssa::BLOCK_ARM64_FLT: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABMI, invasm: arm64::ABPL },
    ssa::BLOCK_ARM64_FGE: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABGE, invasm: arm64::ABLT },
    ssa::BLOCK_ARM64_FLE: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABLS, invasm: arm64::ABHI },
    ssa::BLOCK_ARM64_FGT: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABGT, invasm: arm64::ABLE },
    ssa::BLOCK_ARM64_L_TNOOV: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABMI, invasm: arm64::ABPL },
    ssa::BLOCK_ARM64_G_ENOOV: struct { asm: obj::As, invasm: obj::As } { asm: arm64::ABPL, invasm: arm64::ABMI },
}

// To model a 'LEnoov' ('<=' without overflow checking) branching.
let mutable le_jumps = ([[ssagen::IndexJump; 2]; 2]) { ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: arm64::ABEQ, index: 0 }, ssagen::IndexJump { jump: arm64::ABPL, index: 1 } }, ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: arm64::ABMI, index: 0 }, ssagen::IndexJump { jump: arm64::ABEQ, index: 0 } } }

// To model a 'GTnoov' ('>' without overflow checking) branching.
let mutable gt_jumps = ([[ssagen::IndexJump; 2]; 2]) { ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: arm64::ABMI, index: 1 }, ssagen::IndexJump { jump: arm64::ABEQ, index: 1 } }, ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: arm64::ABEQ, index: 1 }, ssagen::IndexJump { jump: arm64::ABPL, index: 0 } } }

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
        ssa::BLOCK_ARM64_EQ | ssa::BLOCK_ARM64_NE | ssa::BLOCK_ARM64_LT | ssa::BLOCK_ARM64_GE | ssa::BLOCK_ARM64_LE | ssa::BLOCK_ARM64_GT | ssa::BLOCK_ARM64_ULT | ssa::BLOCK_ARM64_UGT | ssa::BLOCK_ARM64_ULE | ssa::BLOCK_ARM64_UGE | ssa::BLOCK_ARM64_Z | ssa::BLOCK_ARM64_NZ | ssa::BLOCK_ARM64_ZW | ssa::BLOCK_ARM64_NZW | ssa::BLOCK_ARM64_FLT | ssa::BLOCK_ARM64_FGE | ssa::BLOCK_ARM64_FLE | ssa::BLOCK_ARM64_FGT | ssa::BLOCK_ARM64_L_TNOOV | ssa::BLOCK_ARM64_G_ENOOV => {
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
            if not b.controls[0].type.is_flags() {
                p.from.type = obj::TYPE_REG
                p.from.reg = b.controls[0].reg()
            }
        }
        ssa::BLOCK_ARM64_TBZ | ssa::BLOCK_ARM64_TBNZ => {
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
            p.from.offset = b.aux_int
            p.from.type = obj::TYPE_CONST
            p.reg = b.controls[0].reg()
        }
        ssa::BLOCK_ARM64_L_ENOOV => {
            s.comb_jump(b, next, &le_jumps)
        }
        ssa::BLOCK_ARM64_G_TNOOV => {
            s.comb_jump(b, next, &gt_jumps)
        }
        ssa::BLOCK_ARM64_JUMPTABLE => {
            let mutable p = s.prog(arm64::AMOVD)
            p.from = gen_indexed_operand(ssa::OP_ARM64_MOV_DLOADIDX8, b.controls[1].reg(), b.controls[0].reg())
            p.to.type = obj::TYPE_REG
            p.to.reg = arm64::REGTMP
            p = s.prog(obj::AJMP)
            p.to.type = obj::TYPE_MEM
            p.to.reg = arm64::REGTMP
            s.jump_tables = s.jump_tables.appending(b)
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

// zero16 zeroes 16 bytes at reg+off.
// If postInc is true, increment reg by 16.
function zero16(mutable s: &ssagen::State, reg: int16, off: int64, post_inc: boolean) {
    let mutable p = s.prog(arm64::ASTP)
    p.from.type = obj::TYPE_REGREG
    p.from.reg = arm64::REGZERO
    p.from.offset = arm64::REGZERO as int64
    p.to.type = obj::TYPE_MEM
    p.to.reg = reg
    p.to.offset = off
    if post_inc {
        if off != 0 {
            panic("can't postinc with non-zero offset")
        }
        p.scond = arm64::C_XPOST
        p.to.offset = 16
    }
}

// zero8 zeroes 8 bytes at reg+off.
function zero8(mutable s: &ssagen::State, reg: int16, off: int64) {
    let mutable p = s.prog(arm64::AMOVD)
    p.from.type = obj::TYPE_REG
    p.from.reg = arm64::REGZERO
    p.to.type = obj::TYPE_MEM
    p.to.reg = reg
    p.to.offset = off
}

// move32 copies 32 bytes at src+off to dst+off.
// Uses registers tmp1 and tmp2.
// If postInc is true, increment src and dst by 32.
function move32(mutable s: &ssagen::State, src: int16, dst: int16, tmp1: int16, tmp2: int16, off: int64, post_inc: boolean) {
    let mutable ld = s.prog(arm64::AFLDPQ)
    ld.from.type = obj::TYPE_MEM
    ld.from.reg = src
    ld.from.offset = off
    ld.to.type = obj::TYPE_REGREG
    ld.to.reg = tmp1
    ld.to.offset = tmp2 as int64
    let mutable st = s.prog(arm64::AFSTPQ)
    st.from.type = obj::TYPE_REGREG
    st.from.reg = tmp1
    st.from.offset = tmp2 as int64
    st.to.type = obj::TYPE_MEM
    st.to.reg = dst
    st.to.offset = off
    if post_inc {
        if off != 0 {
            panic("can't postinc with non-zero offset")
        }
        ld.scond = arm64::C_XPOST
        st.scond = arm64::C_XPOST
        ld.from.offset = 32
        st.to.offset = 32
    }
}

// move16 copies 16 bytes at src+off to dst+off.
// Uses register tmp1
// If postInc is true, increment src and dst by 16.
function move16(mutable s: &ssagen::State, src: int16, dst: int16, tmp1: int16, off: int64, post_inc: boolean) {
    let mutable ld = s.prog(arm64::AFMOVQ)
    ld.from.type = obj::TYPE_MEM
    ld.from.reg = src
    ld.from.offset = off
    ld.to.type = obj::TYPE_REG
    ld.to.reg = tmp1
    let mutable st = s.prog(arm64::AFMOVQ)
    st.from.type = obj::TYPE_REG
    st.from.reg = tmp1
    st.to.type = obj::TYPE_MEM
    st.to.reg = dst
    st.to.offset = off
    if post_inc {
        if off != 0 {
            panic("can't postinc with non-zero offset")
        }
        ld.scond = arm64::C_XPOST
        st.scond = arm64::C_XPOST
        ld.from.offset = 16
        st.to.offset = 16
    }
}

// move8 copies 8 bytes at src+off to dst+off.
// Uses register tmp.
function move8(mutable s: &ssagen::State, src: int16, dst: int16, tmp: int16, off: int64) {
    let mutable ld = s.prog(arm64::AMOVD)
    ld.from.type = obj::TYPE_MEM
    ld.from.reg = src
    ld.from.offset = off
    ld.to.type = obj::TYPE_REG
    ld.to.reg = tmp
    let mutable st = s.prog(arm64::AMOVD)
    st.from.type = obj::TYPE_REG
    st.from.reg = tmp
    st.to.type = obj::TYPE_MEM
    st.to.reg = dst
    st.to.offset = off
}
