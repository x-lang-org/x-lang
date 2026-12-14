// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/ppc64/ppc64asm/decode.go
module ppc64asm

import encoding.binary
import fmt
import log
import sort
import sync

const DEBUG_DECODE = false

const PREFIX_OPCODE = 1

// InstFormat is a decoding rule for one specific instruction form.
// an instruction ins matches the rule if ins&Mask == Value
// DontCare bits should be zero, but the machine might not reject
// ones in those bits, they are mainly reserved for future expansion
// of the instruction set.
// The Args are stored in the same order as the instruction manual.
// Prefixed instructions are stored as:
// prefix << 32 | suffix,
// Regular instructions are:
// inst << 32
struct InstFormat {
    export op: Op,
    export mask: uint64,
    export value: uint64,
    export dont_care: uint64,
    export args: [&ArgField; 6],
}

// ArgField indicate how to decode an argument to an instruction.
// First parse the value from the BitFields, shift it left by Shift
// bits to get the actual numerical value.
struct ArgField {
    export type: ArgType,
    export shift: uint8,
    export bit_fields: BitFields,
}

export function (self_recv: &ArgField).append(b: BitField) {
    self_recv.bit_fields.append(b)
}

export function (self_recv: ArgField).num_bits() -> integer {
    return self_recv.bit_fields.num_bits()
}

export function (self_recv: ArgField).parse_signed(i: [uint32; 2]) -> int64 {
    return self_recv.bit_fields.parse_signed(i)
}

export function (self_recv: ArgField).string() -> string {
    return self_recv.bit_fields.string()
}

function (self_recv: ArgField).parse_inner(i: [uint32; 2]) -> (uint64, byte) {
    return self_recv.bit_fields.parse_inner(i)
}

// ArgField.parse parses the Arg out from the given binary instruction i.
export function (a: ArgField).parse(i: [uint32; 2]) -> Arg {
    when a.type is {
        TYPE_UNKNOWN => {
            return nil
        }
        TYPE_REG => {
            return R0 + (a.bit_fields.parse(i) as Reg)
        }
        TYPE_COND_REG_BIT => {
            return COND0_LT + (a.bit_fields.parse(i) as CondReg)
        }
        TYPE_COND_REG_FIELD => {
            return CR0 + (a.bit_fields.parse(i) as CondReg)
        }
        TYPE_FP_REG => {
            return F0 + (a.bit_fields.parse(i) as Reg)
        }
        TYPE_VEC_REG => {
            return V0 + (a.bit_fields.parse(i) as Reg)
        }
        TYPE_VEC_S_REG => {
            return VS0 + (a.bit_fields.parse(i) as Reg)
        }
        TYPE_VEC_SP_REG => {
            return VS0 + (a.bit_fields.parse(i) as Reg) * 2
        }
        TYPE_MMA_REG => {
            return A0 + (a.bit_fields.parse(i) as Reg)
        }
        TYPE_SP_REG => {
            return a.bit_fields.parse(i) as SpReg
        }
        TYPE_IMM_SIGNED => {
            return (a.bit_fields.parse_signed(i) << a.shift) as Imm
        }
        TYPE_IMM_UNSIGNED => {
            return (a.bit_fields.parse(i) << a.shift) as Imm
        }
        TYPE_PC_REL => {
            return (a.bit_fields.parse_signed(i) << a.shift) as PCRel
        }
        TYPE_LABEL => {
            return (a.bit_fields.parse_signed(i) << a.shift) as Label
        }
        TYPE_OFFSET => {
            return (a.bit_fields.parse_signed(i) << a.shift) as Offset
        }
        TYPE_NEG_OFFSET => {
            let off = a.bit_fields.parse_signed(i) << a.shift
            let neg = ((-1) as int64) << ((a.shift as integer) + a.bit_fields.num_bits())
            return (neg | off) as Offset
        }
        _ => {
            return nil
        }
    }
}

export type ArgType = int8

export const TYPE_UNKNOWN: ArgType = 0

export const TYPE_PC_REL: ArgType = 1

export const TYPE_LABEL: ArgType = 2

export const TYPE_REG: ArgType = 3

export const TYPE_COND_REG_BIT: ArgType = 4

export const TYPE_COND_REG_FIELD: ArgType = 5

export const TYPE_FP_REG: ArgType = 6

export const TYPE_VEC_REG: ArgType = 7

export const TYPE_VEC_S_REG: ArgType = 8

export const TYPE_VEC_SP_REG: ArgType = 9

export const TYPE_MMA_REG: ArgType = 10

export const TYPE_SP_REG: ArgType = 11

export const TYPE_IMM_SIGNED: ArgType = 12

export const TYPE_IMM_UNSIGNED: ArgType = 13

export const TYPE_OFFSET: ArgType = 14

export const TYPE_NEG_OFFSET: ArgType = 15

export const TYPE_LAST: ArgType = 16

export struct InstMaskMap {
    mask: uint64,
    insn: {uint64: &InstFormat},
}

// Note, plxv/pstxv have a 5 bit opcode in the second instruction word. Only match the most significant 5 of 6 bits of the second primary opcode.
const LOOKUP_OPCODE_MASK = 0xFC000000F8000000 as uint64

// Three level lookup for any instruction:
// 1. Primary opcode map to a list of secondary opcode maps.
// 2. A list of opcodes with distinct masks, sorted by largest to smallest mask.
// 3. A map to a specific opcodes with a given mask.
let get_lookup_map = sync::once_value(function() -> {uint64: [InstMaskMap]} {
    let mutable l_map = ({uint64: [InstMaskMap]})::new()
    for idx in 0..<inst_formats.length() {
        let i = &inst_formats[idx]
        let pop = i.value & LOOKUP_OPCODE_MASK
        let mutable me: &InstMaskMap = nil
        let mutable masks = l_map[pop]
        for (im, m) in masks {
            if m.mask == i.mask {
                me = &masks[im]
                break
            }
        }
        if me == nil {
            me = &InstMaskMap { mask: i.mask, insn: ({uint64: &InstFormat})::new() }
            masks = masks.appending(*me)
        }
        me.insn[i.value] = i
        l_map[pop] = masks
    }
    for v in l_map.values() {
        sort::slice(v, function(i: integer, j: integer) -> boolean {
            return v[i].mask > v[j].mask
        })
    }
    return l_map
})

export function (t: ArgType).string() -> string {
    when t is {
        TYPE_UNKNOWN => {
            return "Unknown"
        }
        TYPE_REG => {
            return "Reg"
        }
        TYPE_COND_REG_BIT => {
            return "CondRegBit"
        }
        TYPE_COND_REG_FIELD => {
            return "CondRegField"
        }
        TYPE_FP_REG => {
            return "FPReg"
        }
        TYPE_VEC_REG => {
            return "VecReg"
        }
        TYPE_VEC_S_REG => {
            return "VecSReg"
        }
        TYPE_VEC_SP_REG => {
            return "VecSpReg"
        }
        TYPE_MMA_REG => {
            return "MMAReg"
        }
        TYPE_SP_REG => {
            return "SpReg"
        }
        TYPE_IMM_SIGNED => {
            return "ImmSigned"
        }
        TYPE_IMM_UNSIGNED => {
            return "ImmUnsigned"
        }
        TYPE_PC_REL => {
            return "PCRel"
        }
        TYPE_LABEL => {
            return "Label"
        }
        TYPE_OFFSET => {
            return "Offset"
        }
        TYPE_NEG_OFFSET => {
            return "NegOffset"
        }
        _ => {
            return fmt::sprintf("ArgType(%d)", t as integer)
        }
    }
}

export function (t: ArgType).go_string() -> string {
    let s = t.string()
    if t > 0 and t < TYPE_LAST {
        return "Type" + s
    }
    return s
}

// Errors
let err_short = fmt::errorf("truncated instruction")

let err_unknown = fmt::errorf("unknown instruction")

let mutable decoder_cover: [boolean] = nil

// decode decodes the leading bytes in src as a single instruction using
// byte order ord.
export function decode(src: [byte], ord: binary::ByteOrder) -> (Inst, Error) {
    let mutable inst = Inst {}
    if src.length() < 4 {
        return (inst, err_short)
    }
    if decoder_cover == nil {
        decoder_cover = ([boolean])::with_length(inst_formats.length())
    }
    inst.len = 4
    let mutable ui_extn: [uint32; 2] = [ord.uint32(src[..<inst.len]), 0]
    let mutable ui = (ui_extn[0] as uint64) << 32
    inst.enc = ui_extn[0]
    let opcode = inst.enc >> 26
    if opcode == PREFIX_OPCODE {
        inst.len = 8
        if src.length() < 8 {
            return (inst, err_short)
        }
        ui_extn[1] = ord.uint32(src[4..<inst.len])
        ui |= ui_extn[1] as uint64
        inst.suffix_enc = ui_extn[1]
    }
    let fmts = get_lookup_map()[ui & LOOKUP_OPCODE_MASK]
    for (i, masks) in fmts {
        {
            let (_, fnd) = masks.insn[masks.mask & ui]
            if not fnd {
                continue
            }
        }
        let iform = masks.insn[masks.mask & ui]
        if ui & iform.dont_care != 0 {
            if DEBUG_DECODE {
                log::printf("Decode(%#x): unused bit is 1 for Op %s", ui, iform.op)
            }
        }
        for (i, argfield) in iform.args {
            if argfield == nil {
                break
            }
            inst.args[i] = argfield.parse(ui_extn)
        }
        inst.op = iform.op
        if DEBUG_DECODE {
            log::printf("%#x: search entry %d", ui, i)
            continue
        }
        break
    }
    if inst.op == 0 and inst.enc != 0 {
        return (inst, err_unknown)
    }
    return (inst, nil)
}
