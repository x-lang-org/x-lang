// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/arm64/inst.go
module arm64

import cmd.internal.obj
import fmt
import iter
import math
import math.bits
import unsafe as _

// InstEncoder represents an instruction encoder.
struct InstEncoder {
    go_op: obj::As,
    fixed_bits: uint32,
    args: [Operand],
}

struct VarBits {
    lo: integer,
    hi: integer,
    encoded: boolean,
    bits: uint32,
}

// Component is the component of an binary encoding.
// e.g. for operand <Zda>.<T>, <T>'s encoding function might be described as:
// For the "Byte and halfword" variant: is the size specifier,
// sz	<T>
// 0	B
// 1	H
// bit range mappings:
// sz: [22:23)
// Then sz is the component of the binary encoding.
type Component = uint16

struct ElemEncoder {
    fn: (uint32) -> (uint32, boolean),
    comp: Component,
}

// Operand is the operand type of an instruction.
struct Operand {
    class: AClass,
    elem_encoders: [ElemEncoder],
}

//go:linkname ops_in_prog cmd/internal/obj/arm64.opsInProg
// ops_in_prog returns an iterator over the operands ([Addr]) of p
function ops_in_prog(mutable p: &obj::Prog) -> iter::Seq<&obj::Addr> {
    return function(yield: (&obj::Addr) -> boolean) {
        if p.from.type != obj::TYPE_NONE {
            if not yield(&p.from) {
                return
            }
        }
        for j in 0..<p.rest_args.length() {
            if not yield(&p.rest_args[j].addr) {
                return
            }
        }
        if p.to.type != obj::TYPE_NONE {
            if not yield(&p.to) {
                return
            }
        }
    }
}

// aclass returns the AClass of an Addr.
function aclass(a: &obj::Addr) -> AClass {
    if a.type == obj::TYPE_REG {
        if a.offset & ((1 as int64) << 62) != 0 {
            return AC_PREGSEL
        }
        if a.reg >= REG_Z0 and a.reg <= REG_Z31 {
            return AC_ZREG
        }
        if a.reg >= REG_P0 and a.reg <= REG_PN15 {
            return AC_PREG
        }
        if a.reg >= REG_ARNG and a.reg < REG_ELEM {
            return AC_ARNG
        }
        if a.reg >= REG_ZARNG and a.reg < REG_ZARNGELEM {
            return AC_ARNG
        }
        if a.reg >= REG_ZARNGELEM and a.reg < REG_PZELEM {
            return AC_ARNGIDX
        }
        if a.reg >= REG_PZELEM and a.reg < REG_PARNGZM {
            if a.reg & (1 << 5) == 0 {
                return AC_ZREGIDX
            } else {
                return AC_PREGIDX
            }
        }
        if a.reg >= REG_PARNGZM and a.reg < REG_PARNGZM_END {
            when (a.reg >> 5) & 15 is {
                PRED_M | PRED_Z => {
                    return AC_PREGZM
                }
                _ => {
                    return AC_ARNG
                }
            }
        }
        if a.reg >= REG_V0 and a.reg <= REG_V31 {
            return AC_VREG
        }
        if (a.reg >= REG_R0 and a.reg <= REG_R31) or a.reg == REG_RSP {
            return AC_SPZGREG
        }
    }
    if a.type == obj::TYPE_CONST or a.type == obj::TYPE_FCONST {
        return AC_IMM
    }
    if a.type == obj::TYPE_REGLIST {
        if a.scale > 0 {
            return AC_REGLIST_RANGE
        }
        when (a.offset >> 12) & 0xf is {
            0x7 => {
                return AC_REGLIST1
            }
            0xa => {
                return AC_REGLIST2
            }
            0x6 => {
                return AC_REGLIST3
            }
            0x2 => {
                return AC_REGLIST4
            }
        }
    }
    if a.type == obj::TYPE_MEM {
        if a.index == 0 {
            if a.scale & -32768 != 0 {
                return AC_MEMOFFMULVL
            }
            return AC_MEMOFF
        }
        return AC_MEMEXT
    }
    if a.type == obj::TYPE_SPECIAL {
        return AC_SPECIAL
    }
    panic(fmt::errorf("unknown AClass, addr = %v\n", a))
}

//go:linkname addr_component cmd/internal/obj/arm64.addrComponent
// addr_component returns the binary (component) of the stored element in a at index, for operand
// of type aclass.
// For example, for operand of type AC_ARNG, it has 2 permissible components (identified by index)
// 0. register: <reg>
// 1. arrangement: <T>
// They are stored in a.Reg as:
// reg | (arrangement << 5)
// More details are in the comments in the switch cases of this function.
function addr_component(a: &obj::Addr, acl: AClass, index: integer) -> uint32 {
    when acl is {
        AC_PREGSEL => {
            when index is {
                0 => {
                    return (a.offset & 31) as uint32
                }
                1 => {
                    return ((a.offset >> 5) & 15) as uint32
                }
                2 => {
                    return (((a.offset >> 9) & 31) + REG_R0) as uint32
                }
                3 => {
                    return 0
                }
                4 => {
                    return ((a.offset >> 14) & 63) as uint32
                }
                _ => {
                    panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                }
            }
        }
        AC_ARNG | AC_PREG | AC_PREGZM | AC_ZREG => {
            when index is {
                0 => {
                    return (a.reg & 31) as uint32
                }
                1 => {
                    return ((a.reg >> 5) & 15) as uint32
                }
                _ => {
                    panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                }
            }
        }
        AC_ARNGIDX | AC_PREGIDX | AC_ZREGIDX => {
            when index is {
                0 => {
                    return (a.reg & 31) as uint32
                }
                1 => {
                    return ((a.reg >> 5) & 15) as uint32
                }
                2 => {
                    return a.index as uint32
                }
                _ => {
                    panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                }
            }
        }
        AC_SPZGREG | AC_VREG => {
            when index is {
                0 => {
                    return 0
                }
                1 => {
                    return a.reg as uint32
                }
                _ => {
                    panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                }
            }
        }
        AC_IMM => {
            when index is {
                0 => {
                    if a.type == obj::TYPE_FCONST {
                        when a.val is {
                            float as v => {
                                return math::float32bits(v as float32)
                            }
                            _ => {
                                panic(fmt::errorf("unknown float immediate value %v", a.val))
                            }
                        }
                    }
                    return a.offset as uint32
                }
                _ => {
                    panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                }
            }
        }
        AC_REGLIST1 | AC_REGLIST2 | AC_REGLIST3 | AC_REGLIST4 | AC_REGLIST_RANGE => {
            let first_reg = (a.offset & 31) as integer
            let prefix = (a.offset >> 32) & 0b11
            let mutable sum = 32
            if prefix == 2 {
                sum = 16
            }
            when acl is {
                AC_REGLIST1 => {
                    if index > 2 {
                        panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                    }
                }
                AC_REGLIST2 => {
                    if index > 4 {
                        panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                    }
                }
                AC_REGLIST3 => {
                    if index > 6 {
                        panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                    }
                }
                AC_REGLIST4 => {
                    if index > 8 {
                        panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                    }
                }
                AC_REGLIST_RANGE => {
                    if index > 4 {
                        panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                    }
                }
            }
            when index % 2 is {
                0 => {
                    if a.scale > 0 {
                        return ((first_reg + index / 2 * (a.scale as integer)) % sum) as uint32
                    }
                    return ((first_reg + index / 2) % sum) as uint32
                }
                1 => {
                    let cur_q = (a.offset >> 30) & 0b11
                    let cur_size = (a.offset >> 10) & 0b11
                    when cur_q is {
                        0 => {
                            when cur_size is {
                                0 => {
                                    return ARNG_8_B
                                }
                                1 => {
                                    return ARNG_4_H
                                }
                                2 => {
                                    return ARNG_2_S
                                }
                                3 => {
                                    return ARNG_1_D
                                }
                                _ => {
                                    panic(fmt::errorf("unknown size value at %d in AClass %d", index, acl))
                                }
                            }
                        }
                        1 => {
                            when cur_size is {
                                0 => {
                                    return ARNG_16_B
                                }
                                1 => {
                                    return ARNG_8_H
                                }
                                2 => {
                                    return ARNG_4_S
                                }
                                3 => {
                                    return ARNG_2_D
                                }
                                _ => {
                                    panic(fmt::errorf("unknown size value at %d in AClass %d", index, acl))
                                }
                            }
                        }
                        2 => {
                            when cur_size is {
                                1 => {
                                    return ARNG_B
                                }
                                2 => {
                                    return ARNG_H
                                }
                                3 => {
                                    return ARNG_S
                                }
                                _ => {
                                    panic(fmt::errorf("unknown size value at %d in AClass %d", index, acl))
                                }
                            }
                        }
                        3 => {
                            when cur_size is {
                                1 => {
                                    return ARNG_D
                                }
                                2 => {
                                    return ARNG_Q
                                }
                                _ => {
                                    panic(fmt::errorf("unknown size value at %d in AClass %d", index, acl))
                                }
                            }
                        }
                        _ => {
                            panic(fmt::errorf("unknown Q value at %d in AClass %d", index, acl))
                        }
                    }
                }
                _ => {
                    panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                }
            }
        }
        AC_SPECIAL => {
            when index is {
                0 => {
                    return a.offset as uint32
                }
                _ => {
                    panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                }
            }
        }
        AC_MEMOFF | AC_MEMOFFMULVL => {
            when index is {
                0 => {
                    return (a.reg & 31) as uint32
                }
                1 => {
                    return ((a.reg >> 5) & 15) as uint32
                }
                2 => {
                    return a.offset as uint32
                }
                _ => {
                    panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                }
            }
        }
        AC_MEMEXT => {
            when index is {
                0 => {
                    return a.index as uint32
                }
                1 => {
                    return ((a.index >> 5) & 15) as uint32
                }
                2 => {
                    return a.reg as uint32
                }
                3 => {
                    return ((a.reg >> 5) & 15) as uint32
                }
                4 => {
                    let mutable mod = ((a.scale >> 9) & 0x7) as uint32
                    let amount = ((a.scale >> 12) & 0x7) as uint32
                    if mod == 0 and amount > 0 {
                        mod |= 1 << 2
                    }
                    return mod
                }
                5 => {
                    return ((a.scale >> 12) & 0x7) as uint32
                }
                _ => {
                    panic(fmt::errorf("unknown elm index at %d in AClass %d", index, acl))
                }
            }
        }
    }
    panic(fmt::errorf("unknown AClass %d", acl))
}

//go:linkname code_i1_tsz cmd/internal/obj/arm64.codeI1Tsz
let code_i1_tsz: uint32 = 0xffffffff

//go:linkname code_imm2_tsz cmd/internal/obj/arm64.codeImm2Tsz
let code_imm2_tsz: uint32 = 0xfffffffe

//go:linkname code_shift161919212223 cmd/internal/obj/arm64.codeShift161919212223
let code_shift161919212223: uint32 = 0xfffffffd

//go:linkname code_shift161919212224 cmd/internal/obj/arm64.codeShift161919212224
let code_shift161919212224: uint32 = 0xfffffffc

//go:linkname code_shift588102224 cmd/internal/obj/arm64.codeShift588102224
let code_shift588102224: uint32 = 0xfffffffb

//go:linkname code_logical_imm_arr_encoding cmd/internal/obj/arm64.codeLogicalImmArrEncoding
let code_logical_imm_arr_encoding: uint32 = 0xfffffffa

//go:linkname code_imm3_tsize1621 cmd/internal/obj/arm64.codeImm3Tsize1621
let code_imm3_tsize1621: uint32 = 0xfffffff9

//go:linkname code_shift_i1_tszh_tszl cmd/internal/obj/arm64.codeShiftI1TszhTszl
let code_shift_i1_tszh_tszl: uint32 = 0xfffffff8

//go:linkname code_no_op cmd/internal/obj/arm64.codeNoOp
let code_no_op: uint32 = 0xfffffff7

//go:linkname encode_i1_tsz cmd/internal/obj/arm64.encodeI1Tsz
// encode_i1_tsz is the implementation of the following encoding logic:
// Is the immediate index, in the range 0 to one less than the number of elements in 128 bits, encoded in "i1:tsz".
// bit range mappings:
// i1: [20:21)
// tsz: [16:20)
// Note:
// arr is the arrangement.
// This encoding is aligned to the high bit of the box, according to the spec.
function encode_i1_tsz(v: uint32, arr: uint32) -> (uint32, boolean) {
    when arr is {
        ARNG_B => {
            if v > 15 {
                return (0, false)
            }
            return (v << 17, true)
        }
        ARNG_H => {
            if v > 7 {
                return (0, false)
            }
            return (v << 18, true)
        }
        ARNG_S => {
            if v > 3 {
                return (0, false)
            }
            return (v << 19, true)
        }
        ARNG_D => {
            if v > 1 {
                return (0, false)
            }
            return (v << 20, true)
        }
        ARNG_Q => {
            if v > 0 {
                return (0, false)
            }
            return (0, true)
        }
        _ => {
            return (0, false)
        }
    }
}

//go:linkname encode_imm2_tsz cmd/internal/obj/arm64.encodeImm2Tsz
// encode_imm2_tsz is the implementation of the following encoding logic:
// Is the immediate index, in the range 0 to one less than the number of elements in 512 bits, encoded in "imm2:tsz".
// bit range mappings:
// imm2: [22:24)
// tsz: [16:21)
// Note:
// arr is the arrangement.
// This encoding is aligned to the high bit of the box, according to the spec.
function encode_imm2_tsz(mutable v: uint32, arr: uint32) -> (uint32, boolean) {
    when arr is {
        ARNG_B => {
            if v > 63 {
                return (0, false)
            }
            v <<= 1
            return (((v & 31) << 16) | ((v >> 5) << 22), true)
        }
        ARNG_H => {
            if v > 31 {
                return (0, false)
            }
            v <<= 2
            return (((v & 31) << 16) | ((v >> 5) << 22), true)
        }
        ARNG_S => {
            if v > 15 {
                return (0, false)
            }
            v <<= 3
            return (((v & 31) << 16) | ((v >> 5) << 22), true)
        }
        ARNG_D => {
            if v > 7 {
                return (0, false)
            }
            v <<= 4
            return (((v & 31) << 16) | ((v >> 5) << 22), true)
        }
        ARNG_Q => {
            if v > 3 {
                return (0, false)
            }
            v <<= 5
            return (((v & 31) << 16) | ((v >> 5) << 22), true)
        }
        _ => {
            return (0, false)
        }
    }
}

type ArrAlignType = integer

const ARR_ALIGN_BHSD: ArrAlignType = 0

const ARR_ALIGN_HSD: ArrAlignType = 1

const ARR_ALIGN_BHS: ArrAlignType = 2

//go:linkname encode_shift_triple cmd/internal/obj/arm64.encodeShiftTriple
// encode_shift_triple encodes an shift immediate value in "tszh:tszl:imm3".
// tszh, tszl, imm3 are in ranges, sorted by bit position.
// These shifts are also bounded by arrangement element size.
function encode_shift_triple(v: uint32, r: [integer; 6], prev_addr: &obj::Addr, op: obj::As) -> (uint32, boolean) {
    let acl = aclass(prev_addr)
    if acl != AC_ARNG {
        return (0, false)
    }
    let arr = addr_component(prev_addr, acl, 1)
    let mutable elem_bits = 0 as uint32
    when arr is {
        ARNG_B => {
            elem_bits = 8
        }
        ARNG_H => {
            elem_bits = 16
        }
        ARNG_S => {
            elem_bits = 32
        }
        ARNG_D => {
            elem_bits = 64
        }
        _ => {
            return (0, false)
        }
    }
    if v >= elem_bits {
        return (0, false)
    }
    let mutable c: uint32 = 0
    let mutable effective_esize = elem_bits
    when op is {
        AZRSHRNB | AZRSHRNT | AZSHRNB | AZSHRNT | AZSQRSHRNB | AZSQRSHRNT | AZSQRSHRUNB | AZSQRSHRUNT | AZSQSHRNB | AZSQSHRNT | AZSQSHRUNB | AZSQSHRUNT | AZUQRSHRNB | AZUQRSHRNT | AZUQSHRNB | AZUQSHRNT => {
            effective_esize = elem_bits / 2
        }
    }
    when op is {
        AZASR | AZLSR | AZURSHR | AZASRD | AZRSHRNB | AZRSHRNT | AZSHRNB | AZSHRNT | AZSQRSHRNB | AZSQRSHRNT | AZSQRSHRUNB | AZSQRSHRUNT | AZSQSHRNB | AZSQSHRNT | AZSQSHRUNB | AZSQSHRUNT | AZSRSHR | AZUQRSHRNB | AZUQRSHRNT | AZUQSHRNB | AZUQSHRNT | AZURSRA | AZUSRA | AZXAR | AZSRI | AZSRSRA | AZSSRA => {
            if v == 0 {
                return (0, false)
            }
            c = 2 * effective_esize - v
        }
        _ => {
            c = effective_esize + v
        }
    }
    let mutable chunks: [uint32; 3] = ([uint32; 3])::zero()
    {
        let mutable i = 0
        while i < 6 {
            chunks[i / 2] = c & ((1 << (r[i + 1] - r[i])) - 1)
            c >>= r[i + 1] - r[i]
            i += 2
        }
    }
    return (((chunks[0] << r[0]) | (chunks[1] << r[2]) | (chunks[2] << r[4])) as uint32, true)
}

//go:linkname encode_logical_imm_arr_encoding cmd/internal/obj/arm64.encodeLogicalImmArrEncoding
// encodeLogicalImmEncoding is the implementation of the following encoding logic:
// Is the size specifier,
// imm13	<T>
// 0xxxxxx0xxxxx	S
// 0xxxxxx10xxxx	H
// 0xxxxxx110xxx	B
// 0xxxxxx1110xx	B
// 0xxxxxx11110x	B
// 0xxxxxx11111x	RESERVED
// 1xxxxxxxxxxxx	D
// At the meantime:
// Is a 64, 32, 16 or 8-bit bitmask consisting of replicated 2, 4, 8, 16, 32 or 64 bit fields,
// each field containing a rotated run of non-zero bits, encoded in the "imm13" field.
// bit range mappings:
// imm13: [5:18)
// ARM created a "clever" recipe that can generate useful repeating 8-64 bit bitmasks.
// Instead of storing the literal binary number, the processor reads a 13-bit recipe
// using three fields (bits from high to low):
// N (1 bit), immr (6 bits), and imms (6 bits).
// How the recipe works:
// Every logical immediate represents a repeating pattern (like repeating tiles). The processor
// uses the three fields to figure out the size of the tile, how many 1s are in the tile, and
// how far to rotate it.
// The N bit combined with the upper bits of imms determines the width of the repeating block.
// Depending on these bits, the fundamental block can be 2, 4, 8, 16, 32, or 64 bits wide.
// The lower bits of imms dictate exactly how many contiguous 1s exist inside that block.
// The immr value tells the processor how many bits to rotate that block to the right.
// Finally, the resulting block is duplicated to fill a standard 64-bit lane.
function encode_logical_imm_arr_encoding(v: uint64, adjacent_addr: &obj::Addr) -> (uint32, boolean) {
    let acl = aclass(adjacent_addr)
    if acl != AC_ARNG {
        return (0, false)
    }
    let arr = addr_component(adjacent_addr, acl, 1)
    let mutable val: uint64 = 0
    when arr is {
        ARNG_B => {
            let v8 = (v & 0xFF) as uint64
            val = v8 * 0x0101010101010101
        }
        ARNG_H => {
            let v16 = (v & 0xFFFF) as uint64
            val = v16 * 0x0001000100010001
        }
        ARNG_S => {
            let v32 = v as uint64
            val = v32 | (v32 << 32)
        }
        ARNG_D => {
            val = v as uint64
        }
        _ => {
            return (0, false)
        }
    }
    if val == 0 or val == ~(0 as uint64) {
        return (0, false)
    }
    let mutable size = 64 as uint64
    while size > 2 {
        let half = size / 2
        let mask = ((1 as uint64) << half) - 1
        let lower = val & mask
        let upper = (val >> half) & mask
        if lower == upper {
            size = half
            val = lower
        } else {
            break
        }
    }
    let mask = ((1 as uint64) << size) - 1
    val &= mask
    let ones = bits::ones_count64(val)
    let expected = ((1 as uint64) << ones) - 1
    let mutable rot = -1
    {
        let mutable r = 0
        while r < size as integer {
            let rotated = ((val >> r) | (val << ((size as integer) - r))) & mask
            if rotated == expected {
                rot = r
                break
            }
            r += 1
        }
    }
    if rot == -1 {
        return (0, false)
    }
    let immr = (((size as integer) - rot) % (size as integer)) as uint32
    if rot == -1 {
        return (0, false)
    }
    let mutable n = 0 as uint32
    if size == 64 {
        n = 1
    }
    let imms = (((~(size * 2 - 1)) as uint32) & 0x3F) | ((ones - 1) as uint32)
    let imm13 = (n << 12) | (immr << 6) | imms
    return (imm13 << 5, true)
}

//go:linkname encode_imm3_tsize1621 cmd/internal/obj/arm64.encodeImm3Tsize1621
// encode_imm3_tsize1621 is the implementation of the following encoding logic:
// Is the immediate shift amount, in the range 1 to number of bits per element, encoded in "tsize:imm3".
// bit range mappings:
// imm3: [16:19)
// tsize: [19:21)
// srcArr is the <Tb> in the source reglist (ranged).
function encode_imm3_tsize1621(v: uint32, src_arr: uint32) -> (uint32, boolean) {
    let mutable size: uint32 = 0
    when src_arr is {
        ARNG_H => {
            size = 8
        }
        ARNG_S => {
            size = 16
        }
        _ => {
            return (0, false)
        }
    }
    if v < 1 or v > size {
        return (0, false)
    }
    return (((2 * size - v) & 0x1f) << 16, true)
}

//go:linkname encode_shift_i1_tszh_tszl cmd/internal/obj/arm64.encodeShiftI1TszhTszl
// encode_shift_i1_tszh_tszl is the implementation of the following encoding logic:
// Is the element index, in the range 0 to one less than the number of vector elements in a 128-bit vector register, encoded in "i1:tszh:tszl".
// bit range mappings:
// i1: [23:24)
// tszh: [22:23)
// tszl: [18:21)
// arr is the arrangement
function encode_shift_i1_tszh_tszl(mutable v: uint32, arr: uint32) -> (uint32, boolean) {
    let mutable shift: uint32 = 0
    let mutable max: uint32 = 0
    when arr is {
        ARNG_B => {
            shift = 1
            max = 16
        }
        ARNG_H => {
            shift = 2
            max = 8
        }
        ARNG_S => {
            shift = 3
            max = 4
        }
        ARNG_D => {
            shift = 4
            max = 2
        }
        _ => {
            return (0, false)
        }
    }
    if v >= max {
        return (0, false)
    }
    v <<= shift
    return (((v & 0x7) << 18) | ((v >> 3) << 22), true)
}

// InstEncoder.try_encode tries to encode p with i, it returns the encoded binary and ok signal.
function (i: &InstEncoder).try_encode(p: &obj::Prog) -> (uint32, boolean) {
    let mutable bin = i.fixed_bits
    let mutable encoded = ({Component: uint32})::new()
    let mutable addrs: [&obj::Addr] = nil
    for addr in ops_in_prog(p) {
        addrs = addrs.appending(addr)
    }
    if addrs.length() != i.args.length() {
        return (0, false)
    }
    for (op_idx, addr) in addrs {
        if op_idx >= i.args.length() {
            return (0, false)
        }
        let op = i.args[op_idx]
        let acl = aclass(addr)
        if acl != op.class {
            return (0, false)
        }
        for (i, enc) in op.elem_encoders {
            let mutable val = addr_component(addr, acl, i)
            if (p.as == AZFCPY or p.as == AZFDUP) and acl == AC_IMM {
                let fval = math::float32frombits(val) as float
                let encode = (&Ctxt7 {}).chipfloat7(fval)
                if encode == -1 {
                    return (0, false)
                }
                val = encode as uint32
            }
            {
                let (mutable b, mutable ok) = enc.fn(val)
                if ok or b != 0 {
                    let mutable special_b = b as uint32
                    if not ok {
                        special_b = b
                        when b is {
                            code_i1_tsz => {
                                (b, ok) = encode_i1_tsz(val, addr_component(addr, acl, i - 1))
                            }
                            code_imm2_tsz => {
                                (b, ok) = encode_imm2_tsz(val, addr_component(addr, acl, i - 1))
                            }
                            code_shift161919212223 => {
                                (b, ok) = encode_shift_triple(val, ([integer; 6]) { 16, 19, 19, 21, 22, 23 }, addrs[op_idx + 1], p.as)
                            }
                            code_shift161919212224 => {
                                (b, ok) = encode_shift_triple(val, ([integer; 6]) { 16, 19, 19, 21, 22, 24 }, addrs[op_idx + 1], p.as)
                            }
                            code_shift588102224 => {
                                (b, ok) = encode_shift_triple(val, ([integer; 6]) { 5, 8, 8, 10, 22, 24 }, addrs[op_idx + 1], p.as)
                            }
                            code_logical_imm_arr_encoding => {
                                (b, ok) = encode_logical_imm_arr_encoding(addr.offset as uint64, addrs[op_idx + 1])
                            }
                            code_imm3_tsize1621 => {
                                (b, ok) = encode_imm3_tsize1621(val, addr_component(addrs[op_idx + 1], aclass(addrs[op_idx + 1]), 1))
                            }
                            code_shift_i1_tszh_tszl => {
                                (b, ok) = encode_shift_i1_tszh_tszl(val, addr_component(addr, AC_PREGSEL, 1))
                            }
                            code_no_op => {
                                (b, ok) = (0, true)
                            }
                            _ => {
                                panic(fmt::errorf("unknown encoding function code %d", b))
                            }
                        }
                    }
                    if not ok {
                        return (0, false)
                    }
                    bin |= b
                    {
                        let (_, ok) = encoded[enc.comp]
                        if ok and b != encoded[enc.comp] {
                            if special_b == code_no_op {
                                continue
                            }
                            return (0, false)
                        }
                    }
                    if enc.comp != ENC_NIL and special_b != code_no_op {
                        encoded[enc.comp] = b
                    }
                } else {
                    return (0, false)
                }
            }
        }
    }
    return (bin, true)
}
