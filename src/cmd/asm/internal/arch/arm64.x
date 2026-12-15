// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file encapsulates some of the odd characteristics of the ARM64
// instruction set, to minimize its interaction with the core of the
// assembler.

// X 0.0.1 — src/cmd/asm/internal/arch/arm64.x
module arch

import cmd.internal.obj
import cmd.internal.obj.arm64
import errors

let arm64_ls: {string: uint8} = { "P": arm64::C_XPOST, "W": arm64::C_XPRE }

let arm64_jump: {string: boolean} = {
    "B": true,
    "BL": true,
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
    "CBZ": true,
    "CBZW": true,
    "CBNZ": true,
    "CBNZW": true,
    "JMP": true,
    "TBNZ": true,
    "TBZ": true,
    "ADR": true,
    "ADRP": true,
}

function jump_arm64(word: string) -> boolean {
    return arm64_jump[word]
}

let mutable arm64_special_operand_inner: {string: arm64::SpecialOperand}

// arm64_special_operand returns the internal representation of a special operand.
export function arm64_special_operand(name: string) -> arm64::SpecialOperand {
    if arm64_special_operand_inner == nil {
        arm64_special_operand_inner = ({string: arm64::SpecialOperand})::new()
        {
            let mutable opd = arm64::SPOP_BEGIN
            while opd < arm64::SPOP_END {
                arm64_special_operand_inner[opd.string()] = opd
                opd += 1
            }
        }
        let special_mapping: {string: arm64::SpecialOperand} = { "CS": arm64::SPOP_HS, "CC": arm64::SPOP_LO }
        for (s, opd) in special_mapping {
            arm64_special_operand_inner[s] = opd
        }
    }
    {
        let (opd, ok) = arm64_special_operand_inner[name]
        if ok {
            return opd
        }
    }
    return arm64::SPOP_END
}

// is_arm64_adr reports whether the op (as defined by an arm64.A* constant) is
// one of the comparison instructions that require special handling.
export function is_arm64_adr(op: obj::As) -> boolean {
    when op is {
        arm64::AADR | arm64::AADRP => {
            return true
        }
    }
    return false
}

// is_arm64_cmp reports whether the op (as defined by an arm64.A* constant) is
// one of the comparison instructions that require special handling.
export function is_arm64_cmp(op: obj::As) -> boolean {
    when op is {
        arm64::ACMN | arm64::ACMP | arm64::ATST | arm64::ACMNW | arm64::ACMPW | arm64::ATSTW | arm64::AFCMPS | arm64::AFCMPD | arm64::AFCMPES | arm64::AFCMPED => {
            return true
        }
    }
    return false
}

// is_arm64_stlxr reports whether the op (as defined by an arm64.A*
// constant) is one of the STLXR-like instructions that require special
// handling.
export function is_arm64_stlxr(op: obj::As) -> boolean {
    when op is {
        arm64::ASTLXRB | arm64::ASTLXRH | arm64::ASTLXRW | arm64::ASTLXR | arm64::ASTXRB | arm64::ASTXRH | arm64::ASTXRW | arm64::ASTXR | arm64::ASTXP | arm64::ASTXPW | arm64::ASTLXP | arm64::ASTLXPW => {
            return true
        }
    }
    return arm64::is_atomic_instruction(op)
}

// is_arm64_tbl reports whether the op (as defined by an arm64.A*
// constant) is one of the TBL-like instructions and one of its
// inputs does not fit into prog.Reg, so require special handling.
export function is_arm64_tbl(op: obj::As) -> boolean {
    when op is {
        arm64::AVTBL | arm64::AVTBX | arm64::AVMOVQ => {
            return true
        }
    }
    return false
}

// is_arm64_casp reports whether the op (as defined by an arm64.A*
// constant) is one of the CASP-like instructions, and its 2nd
// destination is a register pair that require special handling.
export function is_arm64_casp(op: obj::As) -> boolean {
    when op is {
        arm64::ACASPD | arm64::ACASPW => {
            return true
        }
    }
    return false
}

// arm64_suffix handles the special suffix for the ARM64.
// It returns a boolean to indicate success; failure means
// cond was unrecognized.
export function arm64_suffix(mutable prog: &obj::Prog, cond: string) -> boolean {
    if cond == "" {
        return true
    }
    let (bits, ok) = parse_arm64_suffix(cond)
    if not ok {
        return false
    }
    prog.scond = bits
    return true
}

// parse_arm64_suffix parses the suffix attached to an ARM64 instruction.
// The input is a single string consisting of period-separated condition
// codes, such as ".P.W". An initial period is ignored.
function parse_arm64_suffix(cond: string) -> (uint8, boolean) {
    if cond == "" {
        return (0, true)
    }
    return parse_arm_condition_inner(cond, arm64_ls, nil)
}

function arm64_register_number(name: string, n: int16) -> (int16, boolean) {
    when name is {
        "F" => {
            if 0 <= n and n <= 31 {
                return (arm64::REG_F0 + n, true)
            }
        }
        "R" => {
            if 0 <= n and n <= 30 {
                return (arm64::REG_R0 + n, true)
            }
        }
        "V" => {
            if 0 <= n and n <= 31 {
                return (arm64::REG_V0 + n, true)
            }
        }
        "Z" => {
            if 0 <= n and n <= 31 {
                return (arm64::REG_Z0 + n, true)
            }
        }
        "P" => {
            if 0 <= n and n <= 15 {
                return (arm64::REG_P0 + n, true)
            }
        }
        "PN" => {
            if 0 <= n and n <= 15 {
                return (arm64::REG_PN0 + n, true)
            }
        }
    }
    return (0, false)
}

// arm64_register_shift constructs an ARM64 register with shift operation.
export function arm64_register_shift(reg: int16, op: int16, count: int16) -> (int64, Error) {
    if reg > arm64::REG_R31 or reg < arm64::REG_R0 {
        return (0, errors::new("invalid register for shift operation"))
    }
    return ((((reg & 31) as int64) << 16) | ((op as int64) << 22) | (count as uint16 as int64), nil)
}

// arm64_register_arrangement constructs an ARM64 vector register arrangement.
export function arm64_register_arrangement(reg: int16, name: string, arng: string) -> (int64, Error) {
    let mutable cur_q: uint16 = 0
    let mutable cur_size: uint16 = 0
    let mutable prefix: uint16 = 0
    if name[0] != 'V' and name[0] != 'Z' and name[0] != 'P' {
        return (0, errors::new("expect V0-V31, Z0-Z31, or P0-P15; found: " + name))
    }
    when name[0] is {
        'V' => {
            prefix = 0
        }
        'Z' => {
            prefix = 1
        }
        'P' => {
            prefix = 2
        }
    }
    if reg < 0 {
        return (0, errors::new("invalid register number: " + name))
    }
    when arng is {
        "B8" => {
            cur_size = 0
            cur_q = 0
        }
        "B16" => {
            cur_size = 0
            cur_q = 1
        }
        "H4" => {
            cur_size = 1
            cur_q = 0
        }
        "H8" => {
            cur_size = 1
            cur_q = 1
        }
        "S2" => {
            cur_size = 2
            cur_q = 0
        }
        "S4" => {
            cur_size = 2
            cur_q = 1
        }
        "D1" => {
            cur_size = 3
            cur_q = 0
        }
        "D2" => {
            cur_size = 3
            cur_q = 1
        }
        "B" => {
            cur_size = 1
            cur_q = 2
        }
        "H" => {
            cur_size = 2
            cur_q = 2
        }
        "S" => {
            cur_size = 3
            cur_q = 2
        }
        "D" => {
            cur_size = 1
            cur_q = 3
        }
        "Q" => {
            cur_size = 2
            cur_q = 3
        }
        _ => {
            return (0, errors::new("invalid arrangement in ARM64 register list"))
        }
    }
    return (((prefix as int64) << 32) | (((cur_q as int64) & 3) << 30) | (((cur_size & 3) as int64) << 10), nil)
}
