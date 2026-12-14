// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/loong64/list.go
module loong64

import cmd.internal.obj
import fmt

function init() {
    obj::register_register(obj::R_BASE_LOONG64, REG_LAST, reg_name)
    obj::register_opcode(obj::A_BASE_LOONG64, anames)
}

function arrange(valid: int16) -> string {
    let mutable reg_prefix: string = ""
    let mutable arng_name: string = ""
    let simd_type = (valid >> EXT_SIMDTYPE_SHIFT) & EXT_SIMDTYPE_MASK
    let simd_reg = (valid >> EXT_REG_SHIFT) & EXT_REG_MASK
    let arng_type = (valid >> EXT_TYPE_SHIFT) & EXT_TYPE_MASK
    when simd_type is {
        LSX => {
            reg_prefix = "V"
        }
        LASX => {
            reg_prefix = "X"
        }
        _ => {
            reg_prefix = "#"
        }
    }
    when arng_type is {
        ARNG_32_B => {
            arng_name = "B32"
        }
        ARNG_16_H => {
            arng_name = "H16"
        }
        ARNG_8_W => {
            arng_name = "W8"
        }
        ARNG_4_V => {
            arng_name = "V4"
        }
        ARNG_2_Q => {
            arng_name = "Q2"
        }
        ARNG_16_B => {
            arng_name = "B16"
        }
        ARNG_8_H => {
            arng_name = "H8"
        }
        ARNG_4_W => {
            arng_name = "W4"
        }
        ARNG_2_V => {
            arng_name = "V2"
        }
        ARNG_B => {
            arng_name = "B"
        }
        ARNG_H => {
            arng_name = "H"
        }
        ARNG_W => {
            arng_name = "W"
        }
        ARNG_V => {
            arng_name = "V"
        }
        ARNG_BU => {
            arng_name = "BU"
        }
        ARNG_HU => {
            arng_name = "HU"
        }
        ARNG_WU => {
            arng_name = "WU"
        }
        ARNG_VU => {
            arng_name = "VU"
        }
        _ => {
            arng_name = "ARNG_???"
        }
    }
    return fmt::sprintf("%s%d.%s", reg_prefix, simd_reg, arng_name)
}

export function reg_name(r: integer) -> string {
    when {
        r == 0 => {
            return "NONE"
        }
        r == REGG => {
            return "g"
        }
        REG_R0 <= r and r <= REG_R31 => {
            return fmt::sprintf("R%d", r - REG_R0)
        }
        REG_F0 <= r and r <= REG_F31 => {
            return fmt::sprintf("F%d", r - REG_F0)
        }
        REG_FCSR0 <= r and r <= REG_FCSR31 => {
            return fmt::sprintf("FCSR%d", r - REG_FCSR0)
        }
        REG_FCC0 <= r and r <= REG_FCC31 => {
            return fmt::sprintf("FCC%d", r - REG_FCC0)
        }
        REG_V0 <= r and r <= REG_V31 => {
            return fmt::sprintf("V%d", r - REG_V0)
        }
        REG_X0 <= r and r <= REG_X31 => {
            return fmt::sprintf("X%d", r - REG_X0)
        }
        REG_ARNG <= r and r < REG_ELEM => {
            return arrange((r - REG_ARNG) as int16)
        }
        REG_ELEM <= r and r < REG_ELEM_END => {
            return arrange((r - REG_ELEM) as int16)
        }
    }
    return fmt::sprintf("badreg(%d)", r - obj::R_BASE_LOONG64)
}

export function d_rconv(a: integer) -> string {
    let mutable s = "C_??"
    if a >= C_NONE and a <= C_NCLASS {
        s = cnames0[a]
    }
    return s
}
