// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/riscv/list.go
module riscv

import fmt
import cmd.internal.obj

function init() {
    obj::register_register(obj::R_BASE_RISCV, REG_END, reg_name)
    obj::register_opcode(obj::A_BASE_RISCV, anames)
    obj::register_op_suffix("riscv64", op_suffix_string)
    obj::register_special_operands(SPOP_BEGIN as int64, SPOP_END as int64, special_operand_conv)
}

export function reg_name(r: integer) -> string {
    when {
        r == 0 => {
            return "NONE"
        }
        r == REG_G => {
            return "g"
        }
        r == REG_SP => {
            return "SP"
        }
        REG_X0 <= r and r <= REG_X31 => {
            return fmt::sprintf("X%d", r - REG_X0)
        }
        REG_F0 <= r and r <= REG_F31 => {
            return fmt::sprintf("F%d", r - REG_F0)
        }
        REG_V0 <= r and r <= REG_V31 => {
            return fmt::sprintf("V%d", r - REG_V0)
        }
        _ => {
            return fmt::sprintf("Rgok(%d)", r - obj::R_BASE_RISCV)
        }
    }
}

function op_suffix_string(s: uint8) -> string {
    if s == FENCE_TSO_SUFFIX_BIT {
        return ".TSO"
    }
    if s & RM_SUFFIX_BIT == 0 {
        return ""
    }
    let (mutable ss, err) = rm_suffix_string(s)
    if err != nil {
        ss = fmt::sprintf("<invalid 0x%x>", s)
    }
    if ss == "" {
        return ss
    }
    return fmt::sprintf(".%s", ss)
}

function special_operand_conv(a: int64) -> string {
    let mutable s: string = ""
    let spc = a as SpecialOperand
    if spc >= SPOP_BEGIN and spc < SPOP_END {
        s = spc.string()
    }
    if s == "" {
        return "SPC_??"
    }
    return s
}
