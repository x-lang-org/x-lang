// cmd/7l/list.c and cmd/7l/sub.c from Vita Nuova.
// https://bitbucket.org/plan9-from-bell-labs/9-cc/src/master/
//
// 	Copyright © 1994-1999 Lucent Technologies Inc. All rights reserved.
// 	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
// 	Portions Copyright © 1997-1999 Vita Nuova Limited
// 	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
// 	Portions Copyright © 2004,2006 Bruce Ellis
// 	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
// 	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
// 	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/internal/obj/arm64/list7.go
module arm64

import cmd.internal.obj
import fmt
import unsafe as _

let strcond = ([string; 16]) { "EQ", "NE", "HS", "LO", "MI", "PL", "VS", "VC", "HI", "LS", "GE", "LT", "GT", "LE", "AL", "NV" }

function init() {
    obj::register_register(obj::R_BASE_ARM64, REG_SPECIAL + 1024, rconv)
    obj::register_opcode(obj::A_BASE_ARM64, anames)
    obj::register_register_list(obj::REG_LIST_ARM64_LO, obj::REG_LIST_ARM64_HI, rlconv)
    obj::register_op_suffix("arm64", obj::c_conv_arm)
    obj::register_special_operands(SPOP_BEGIN as int64, SPOP_END as int64, sp_cconv)
}

function arrange(a: integer) -> string {
    when a is {
        ARNG_8_B => {
            return "B8"
        }
        ARNG_16_B => {
            return "B16"
        }
        ARNG_4_H => {
            return "H4"
        }
        ARNG_8_H => {
            return "H8"
        }
        ARNG_2_S => {
            return "S2"
        }
        ARNG_4_S => {
            return "S4"
        }
        ARNG_1_D => {
            return "D1"
        }
        ARNG_2_D => {
            return "D2"
        }
        ARNG_B => {
            return "B"
        }
        ARNG_H => {
            return "H"
        }
        ARNG_S => {
            return "S"
        }
        ARNG_D => {
            return "D"
        }
        ARNG_1_Q => {
            return "Q1"
        }
        ARNG_Q => {
            return "Q"
        }
        PRED_M => {
            return "M"
        }
        PRED_Z => {
            return "Z"
        }
        _ => {
            return ""
        }
    }
}

function rconv(r: integer) -> string {
    let ext = (r >> 5) & 7
    if r == REGG {
        return "g"
    }
    when {
        REG_R0 <= r and r <= REG_R30 => {
            return fmt::sprintf("R%d", r - REG_R0)
        }
        r == REG_R31 => {
            return "ZR"
        }
        REG_F0 <= r and r <= REG_F31 => {
            return fmt::sprintf("F%d", r - REG_F0)
        }
        REG_V0 <= r and r <= REG_V31 => {
            return fmt::sprintf("V%d", r - REG_V0)
        }
        REG_Z0 <= r and r <= REG_Z31 => {
            return fmt::sprintf("Z%d", r - REG_Z0)
        }
        REG_P0 <= r and r <= REG_P15 => {
            return fmt::sprintf("P%d", r - REG_P0)
        }
        REG_PN0 <= r and r <= REG_PN15 => {
            return fmt::sprintf("PN%d", r - REG_PN0)
        }
        r == REGSP => {
            return "RSP"
        }
        REG_UXTB <= r and r < REG_UXTH => {
            if ext != 0 {
                return fmt::sprintf("%s.UXTB<<%d", regname(r), ext)
            } else {
                return fmt::sprintf("%s.UXTB", regname(r))
            }
        }
        REG_UXTH <= r and r < REG_UXTW => {
            if ext != 0 {
                return fmt::sprintf("%s.UXTH<<%d", regname(r), ext)
            } else {
                return fmt::sprintf("%s.UXTH", regname(r))
            }
        }
        REG_UXTW <= r and r < REG_UXTX => {
            if ext != 0 {
                return fmt::sprintf("%s.UXTW<<%d", regname(r), ext)
            } else {
                return fmt::sprintf("%s.UXTW", regname(r))
            }
        }
        REG_UXTX <= r and r < REG_SXTB => {
            if ext != 0 {
                return fmt::sprintf("%s.UXTX<<%d", regname(r), ext)
            } else {
                return fmt::sprintf("%s.UXTX", regname(r))
            }
        }
        REG_SXTB <= r and r < REG_SXTH => {
            if ext != 0 {
                return fmt::sprintf("%s.SXTB<<%d", regname(r), ext)
            } else {
                return fmt::sprintf("%s.SXTB", regname(r))
            }
        }
        REG_SXTH <= r and r < REG_SXTW => {
            if ext != 0 {
                return fmt::sprintf("%s.SXTH<<%d", regname(r), ext)
            } else {
                return fmt::sprintf("%s.SXTH", regname(r))
            }
        }
        REG_SXTW <= r and r < REG_SXTX => {
            if ext != 0 {
                return fmt::sprintf("%s.SXTW<<%d", regname(r), ext)
            } else {
                return fmt::sprintf("%s.SXTW", regname(r))
            }
        }
        REG_SXTX <= r and r < REG_SPECIAL => {
            if ext != 0 {
                return fmt::sprintf("%s.SXTX<<%d", regname(r), ext)
            } else {
                return fmt::sprintf("%s.SXTX", regname(r))
            }
        }
        REG_LSL <= r and r < REG_LSL + (1 << 8) => {
            return fmt::sprintf("R%d<<%d", r & 31, (r >> 5) & 7)
        }
        REG_ARNG <= r and r < REG_ELEM => {
            return fmt::sprintf("V%d.%s", r & 31, arrange((r >> 5) & 15))
        }
        REG_ELEM <= r and r < REG_ZARNG => {
            return fmt::sprintf("V%d.%s", r & 31, arrange((r >> 5) & 15))
        }
        REG_ZARNG <= r and r < REG_PZELEM => {
            return fmt::sprintf("Z%d.%s", r & 31, arrange((r >> 5) & 15))
        }
        REG_PZELEM <= r and r < REG_PARNGZM => {
            let mutable reg_prefix = "Z"
            let mutable reg = r & 31
            if r & (1 << 5) != 0 {
                reg_prefix = "P"
                if reg >= 16 {
                    reg_prefix = "PN"
                    reg -= 16
                }
            }
            return fmt::sprintf("%s%d", reg_prefix, reg)
        }
        REG_PARNGZM <= r and r < REG_PARNGZM_END => {
            let arng = (r >> 5) & 15
            let suffix = arrange(arng)
            let reg = r & 31
            if reg >= 16 {
                return fmt::sprintf("PN%d.%s", reg - 16, suffix)
            }
            return fmt::sprintf("P%d.%s", reg, suffix)
        }
    }
    let (name, _, _) = sys_reg_enc(r as int16)
    if name != "" {
        return name
    }
    return fmt::sprintf("badreg(%d)", r)
}

//go:linkname d_rconv cmd/internal/obj/arm64.DRconv
export function d_rconv(a: integer) -> string {
    if a >= C_NONE and a <= C_NCLASS {
        return cnames7[a]
    }
    return "C_??"
}

//go:linkname sp_cconv cmd/internal/obj/arm64.SPCconv
export function sp_cconv(a: int64) -> string {
    let spc = a as SpecialOperand
    if spc >= SPOP_BEGIN and spc < SPOP_END {
        return fmt::sprintf("%s", spc)
    }
    return "SPC_??"
}

function rlconv(list: int64) -> string {
    let mutable str = ""
    let first_reg = (list & 31) as integer
    let opcode = (list >> 12) & 15
    let mutable reg_cnt: integer = 0
    let mutable t: string = ""
    when opcode is {
        0x7 => {
            reg_cnt = 1
        }
        0xa => {
            reg_cnt = 2
        }
        0x6 => {
            reg_cnt = 3
        }
        0x2 => {
            reg_cnt = 4
        }
        0x1 => {
            reg_cnt = 5
        }
        0x3 => {
            reg_cnt = 6
        }
        _ => {
            reg_cnt = -1
        }
    }
    let mutable reg_prefix: string = ""
    let reg_type = (list >> 32) & 3
    when reg_type is {
        0 => {
            reg_prefix = "V"
        }
        1 => {
            reg_prefix = "Z"
        }
        2 => {
            reg_prefix = "P"
        }
    }
    let arng = (((list >> 30) & 3) << 2) | ((list >> 10) & 3)
    when arng is {
        0 => {
            t = "B8"
        }
        4 => {
            t = "B16"
        }
        1 => {
            t = "H4"
        }
        5 => {
            t = "H8"
        }
        2 => {
            t = "S2"
        }
        6 => {
            t = "S4"
        }
        3 => {
            t = "D1"
        }
        7 => {
            t = "D2"
        }
        9 => {
            t = "B"
        }
        10 => {
            t = "H"
        }
        11 => {
            t = "S"
        }
        13 => {
            t = "D"
        }
        14 => {
            t = "Q"
        }
    }
    if reg_cnt > 4 {
        let range_size = 2 << (reg_cnt - 5)
        str = fmt::sprintf("[%s%d.%s-%s%d.%s]", reg_prefix, first_reg, t, reg_prefix, (first_reg + range_size - 1) & 31, t)
    } else {
        {
            let mutable i = 0
            while i < reg_cnt {
                if str == "" {
                    str += "["
                } else {
                    str += ","
                }
                str += fmt::sprintf("%s%d.", reg_prefix, (first_reg + i) & 31)
                str += t
                i += 1
            }
        }
        str += "]"
    }
    return str
}

function regname(r: integer) -> string {
    if r & 31 == 31 {
        return "ZR"
    }
    return fmt::sprintf("R%d", r & 31)
}
