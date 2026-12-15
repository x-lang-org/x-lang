// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file encapsulates some of the odd characteristics of the ARM
// instruction set, to minimize its interaction with the core of the
// assembler.

// X 0.0.1 — src/cmd/asm/internal/arch/arm.x
module arch

import strings
import cmd.internal.obj
import cmd.internal.obj.arm

let arm_ls: {string: uint8} = {
    "U": arm::C_UBIT,
    "S": arm::C_SBIT,
    "W": arm::C_WBIT,
    "P": arm::C_PBIT,
    "PW": arm::C_WBIT | arm::C_PBIT,
    "WP": arm::C_WBIT | arm::C_PBIT,
}

let arm_scond: {string: uint8} = {
    "EQ": arm::C_SCOND_EQ,
    "NE": arm::C_SCOND_NE,
    "CS": arm::C_SCOND_HS,
    "HS": arm::C_SCOND_HS,
    "CC": arm::C_SCOND_LO,
    "LO": arm::C_SCOND_LO,
    "MI": arm::C_SCOND_MI,
    "PL": arm::C_SCOND_PL,
    "VS": arm::C_SCOND_VS,
    "VC": arm::C_SCOND_VC,
    "HI": arm::C_SCOND_HI,
    "LS": arm::C_SCOND_LS,
    "GE": arm::C_SCOND_GE,
    "LT": arm::C_SCOND_LT,
    "GT": arm::C_SCOND_GT,
    "LE": arm::C_SCOND_LE,
    "AL": arm::C_SCOND_NONE,
    "U": arm::C_UBIT,
    "S": arm::C_SBIT,
    "W": arm::C_WBIT,
    "P": arm::C_PBIT,
    "PW": arm::C_WBIT | arm::C_PBIT,
    "WP": arm::C_WBIT | arm::C_PBIT,
    "F": arm::C_FBIT,
    "IBW": arm::C_WBIT | arm::C_PBIT | arm::C_UBIT,
    "IAW": arm::C_WBIT | arm::C_UBIT,
    "DBW": arm::C_WBIT | arm::C_PBIT,
    "DAW": arm::C_WBIT,
    "IB": arm::C_PBIT | arm::C_UBIT,
    "IA": arm::C_UBIT,
    "DB": arm::C_PBIT,
    "DA": 0,
}

let arm_jump: {string: boolean} = {
    "B": true,
    "BL": true,
    "BX": true,
    "BEQ": true,
    "BNE": true,
    "BCS": true,
    "BHS": true,
    "BCC": true,
    "BLO": true,
    "BMI": true,
    "BPL": true,
    "BVS": true,
    "BVC": true,
    "BHI": true,
    "BLS": true,
    "BGE": true,
    "BLT": true,
    "BGT": true,
    "BLE": true,
    "CALL": true,
    "JMP": true,
}

function jump_arm(word: string) -> boolean {
    return arm_jump[word]
}

// is_armcmp reports whether the op (as defined by an arm.A* constant) is
// one of the comparison instructions that require special handling.
export function is_armcmp(op: obj::As) -> boolean {
    when op is {
        arm::ACMN | arm::ACMP | arm::ATEQ | arm::ATST => {
            return true
        }
    }
    return false
}

// is_armstrex reports whether the op (as defined by an arm.A* constant) is
// one of the STREX-like instructions that require special handling.
export function is_armstrex(op: obj::As) -> boolean {
    when op is {
        arm::ASTREX | arm::ASTREXD | arm::ASTREXB | arm::ASWPW | arm::ASWPBU => {
            return true
        }
    }
    return false
}

// MCR is not defined by the obj/arm; instead we define it privately here.
// It is encoded as an MRC with a bit inside the instruction word,
// passed to arch.ARMMRCOffset.
const A_MCR = arm::ALAST + 1

// is_armmrc reports whether the op (as defined by an arm.A* constant) is
// MRC or MCR.
export function is_armmrc(op: obj::As) -> boolean {
    when op is {
        arm::AMRC | A_MCR => {
            return true
        }
    }
    return false
}

// is_armbfx reports whether the op (as defined by an arm.A* constant) is one the
// BFX-like instructions which are in the form of "op $width, $LSB, (Reg,) Reg".
export function is_armbfx(op: obj::As) -> boolean {
    when op is {
        arm::ABFX | arm::ABFXU | arm::ABFC | arm::ABFI => {
            return true
        }
    }
    return false
}

// is_arm_float_cmp reports whether the op is a floating comparison instruction.
export function is_arm_float_cmp(op: obj::As) -> boolean {
    when op is {
        arm::ACMPF | arm::ACMPD => {
            return true
        }
    }
    return false
}

// armmrc_offset implements the peculiar encoding of the MRC and MCR instructions.
// The difference between MRC and MCR is represented by a bit high in the word, not
// in the usual way by the opcode itself. Asm must use AMRC for both instructions, so
// we return the opcode for MRC so that asm doesn't need to import obj/arm.
export function armmrc_offset(op: obj::As, cond: string, x0: int64, x1: int64, x2: int64, x3: int64, x4: int64, x5: int64) -> (int64, obj::As, boolean) {
    let mutable offset: int64 = 0
    let op0: obj::As = 0
    let mutable ok: boolean = false
    let mutable op1 = 0 as int64
    if op == arm::AMRC {
        op1 = 1
    }
    let (bits, _re_0_1) = parse_arm_condition(cond)
    ok = _re_0_1
    if not ok {
        return (offset, op0, ok)
    }
    offset = (0xe << 24) | (op1 << 20) | (((bits as int64) ^ arm::C_SCOND_XOR) << 28) | ((x0 & 15) << 8) | ((x1 & 7) << 21) | ((x2 & 15) << 12) | ((x3 & 15) << 16) | ((x4 & 15) << 0) | ((x5 & 7) << 5) | (1 << 4)
    return (offset, arm::AMRC, true)
}

// is_armmula reports whether the op (as defined by an arm.A* constant) is
// MULA, MULS, MMULA, MMULS, MULABB, MULAWB or MULAWT, the 4-operand instructions.
export function is_armmula(op: obj::As) -> boolean {
    when op is {
        arm::AMULA | arm::AMULS | arm::AMMULA | arm::AMMULS | arm::AMULABB | arm::AMULAWB | arm::AMULAWT => {
            return true
        }
    }
    return false
}

let bcode: [obj::As] = [
    arm::ABEQ, arm::ABNE, arm::ABCS, arm::ABCC, arm::ABMI, arm::ABPL, arm::ABVS, arm::ABVC,
    arm::ABHI, arm::ABLS, arm::ABGE, arm::ABLT, arm::ABGT, arm::ABLE, arm::AB, obj::ANOP
]

// arm_condition_codes handles the special condition code situation for the ARM.
// It returns a boolean to indicate success; failure means cond was unrecognized.
export function arm_condition_codes(mutable prog: &obj::Prog, cond: string) -> boolean {
    if cond == "" {
        return true
    }
    let (mutable bits, ok) = parse_arm_condition(cond)
    if not ok {
        return false
    }
    if prog.as == arm::AB {
        prog.as = bcode[(bits ^ arm::C_SCOND_XOR) & 0xf]
        bits = (bits & ~(0xf as byte)) | arm::C_SCOND_NONE
    }
    prog.scond = bits
    return true
}

// parse_arm_condition parses the conditions attached to an ARM instruction.
// The input is a single string consisting of period-separated condition
// codes, such as ".P.W". An initial period is ignored.
export function parse_arm_condition(cond: string) -> (uint8, boolean) {
    return parse_arm_condition_inner(cond, arm_ls, arm_scond)
}

function parse_arm_condition_inner(mutable cond: string, ls: {string: uint8}, scond: {string: uint8}) -> (uint8, boolean) {
    cond = strings::trim_prefix(cond, ".")
    if cond == "" {
        return (arm::C_SCOND_NONE, true)
    }
    let names = strings::split(cond, ".")
    let mutable bits = 0 as uint8
    for name in names {
        {
            let (b, present) = ls[name]
            if present {
                bits |= b
                continue
            }
        }
        {
            let (b, present) = scond[name]
            if present {
                bits = (bits & ~(arm::C_SCOND as byte)) | b
                continue
            }
        }
        return (0, false)
    }
    return (bits, true)
}

function arm_register_number(name: string, n: int16) -> (int16, boolean) {
    if n < 0 or 15 < n {
        return (0, false)
    }
    when name is {
        "R" => {
            return (arm::REG_R0 + n, true)
        }
        "F" => {
            return (arm::REG_F0 + n, true)
        }
    }
    return (0, false)
}
