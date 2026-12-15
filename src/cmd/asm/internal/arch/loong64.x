// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file encapsulates some of the odd characteristics of the
// Loong64 (LoongArch64) instruction set, to minimize its interaction
// with the core of the assembler.

// X 0.0.2 — src/cmd/asm/internal/arch/loong64.x
module arch

import cmd.internal.obj
import cmd.internal.obj.loong64
import errors
import fmt

function jump_loong64(word: string) -> boolean {
    when word is {
        "BEQ" | "BFPF" | "BFPT" | "BLTZ" | "BGEZ" | "BLEZ" | "BGTZ" | "BLT" | "BLTU" | "JIRL" | "BNE" | "BGE" | "BGEU" | "JMP" | "JAL" | "CALL" => {
            return true
        }
    }
    return false
}

// is_loong64_rdtime reports whether the op (as defined by an loong64.A*
// constant) is one of the RDTIMELW/RDTIMEHW/RDTIMED instructions that
// require special handling.
export function is_loong64_rdtime(op: obj::As) -> boolean {
    when op is {
        loong64::ARDTIMELW | loong64::ARDTIMEHW | loong64::ARDTIMED => {
            return true
        }
    }
    return false
}

export function is_loong64_preld(op: obj::As) -> boolean {
    when op is {
        loong64::APRELD | loong64::APRELDX => {
            return true
        }
    }
    return false
}

export function is_loong64_amo(op: obj::As) -> boolean {
    return loong64::is_atomic_inst(op)
}

let loong64_elem_ext_map: {string: int16} = {
    "B": loong64::ARNG_B,
    "H": loong64::ARNG_H,
    "W": loong64::ARNG_W,
    "V": loong64::ARNG_V,
    "BU": loong64::ARNG_BU,
    "HU": loong64::ARNG_HU,
    "WU": loong64::ARNG_WU,
    "VU": loong64::ARNG_VU,
}

let loong64_lsx_arng_ext_map: {string: int16} = {
    "B16": loong64::ARNG_16_B,
    "H8": loong64::ARNG_8_H,
    "W4": loong64::ARNG_4_W,
    "V2": loong64::ARNG_2_V,
}

let loong64_lasx_arng_ext_map: {string: int16} = {
    "B32": loong64::ARNG_32_B,
    "H16": loong64::ARNG_16_H,
    "W8": loong64::ARNG_8_W,
    "V4": loong64::ARNG_4_V,
    "Q2": loong64::ARNG_2_Q,
}

// loong64_register_extension constructs an Loong64 register with extension or arrangement.
export function loong64_register_extension(mutable a: &obj::Addr, ext: string, reg: int16, num: int16, is_amount: boolean, is_index: boolean) -> Error {
    let mutable ok: boolean = false
    let mutable arng_type: int16 = 0
    let mutable simd_type: int16 = 0
    let mutable simd_reg: int16 = 0
    when {
        reg >= loong64::REG_V0 and reg <= loong64::REG_V31 => {
            simd_type = loong64::LSX
            simd_reg = reg - loong64::REG_V0
        }
        reg >= loong64::REG_X0 and reg <= loong64::REG_X31 => {
            simd_type = loong64::LASX
            simd_reg = reg - loong64::REG_X0
        }
        _ => {
            return errors::new("Loong64 extension: invalid LSX/LASX register: " + fmt::sprintf("%d", reg))
        }
    }
    if is_index {
        (arng_type, ok) = loong64_elem_ext_map[ext]
        if not ok {
            return errors::new("Loong64 extension: invalid LSX/LASX arrangement type: " + ext)
        }
        a.reg = loong64::REG_ELEM
        a.reg += (simd_reg & loong64::EXT_REG_MASK) << loong64::EXT_REG_SHIFT
        a.reg += (arng_type & loong64::EXT_TYPE_MASK) << loong64::EXT_TYPE_SHIFT
        a.reg += (simd_type & loong64::EXT_SIMDTYPE_MASK) << loong64::EXT_SIMDTYPE_SHIFT
        a.index = num
    } else {
        when simd_type is {
            loong64::LSX => {
                (arng_type, ok) = loong64_lsx_arng_ext_map[ext]
                if not ok {
                    return errors::new("Loong64 extension: invalid LSX arrangement type: " + ext)
                }
            }
            loong64::LASX => {
                (arng_type, ok) = loong64_lasx_arng_ext_map[ext]
                if not ok {
                    return errors::new("Loong64 extension: invalid LASX arrangement type: " + ext)
                }
            }
        }
        a.reg = loong64::REG_ARNG
        a.reg += (simd_reg & loong64::EXT_REG_MASK) << loong64::EXT_REG_SHIFT
        a.reg += (arng_type & loong64::EXT_TYPE_MASK) << loong64::EXT_TYPE_SHIFT
        a.reg += (simd_type & loong64::EXT_SIMDTYPE_MASK) << loong64::EXT_SIMDTYPE_SHIFT
    }
    return nil
}

function loong64_register_number(name: string, n: int16) -> (int16, boolean) {
    when name is {
        "F" => {
            if 0 <= n and n <= 31 {
                return (loong64::REG_F0 + n, true)
            }
        }
        "FCSR" => {
            if 0 <= n and n <= 31 {
                return (loong64::REG_FCSR0 + n, true)
            }
        }
        "FCC" => {
            if 0 <= n and n <= 31 {
                return (loong64::REG_FCC0 + n, true)
            }
        }
        "R" => {
            if 0 <= n and n <= 31 {
                return (loong64::REG_R0 + n, true)
            }
        }
        "V" => {
            if 0 <= n and n <= 31 {
                return (loong64::REG_V0 + n, true)
            }
        }
        "X" => {
            if 0 <= n and n <= 31 {
                return (loong64::REG_X0 + n, true)
            }
        }
    }
    return (0, false)
}
