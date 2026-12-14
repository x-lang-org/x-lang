// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/arm64/arm64asm/gnu.go
module arm64asm

import strings

// gnu_syntax returns the GNU assembler syntax for the instruction, as defined by GNU binutils.
// This form typically matches the syntax defined in the ARM Reference Manual.
export function gnu_syntax(inst: Inst) -> string {
    when inst.op is {
        RET => {
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok and r == X30 {
                    return "ret"
                }
            }
        }
        B => {
            {
                let (_, ok) = try_as<Cond>(inst.args[0])
                if ok {
                    return strings::to_lower("b." + inst.args[0].string() + " " + inst.args[1].string())
                }
            }
        }
        SYSL => {
            let result = strings::to_lower(inst.string())
            return strings::replace(result, "c", "C", -1)
        }
        DCPS1 | DCPS2 | DCPS3 | CLREX => {
            return strings::to_lower(strings::trim_space(inst.string()))
        }
        ISB => {
            if strings::contains(inst.string(), "SY") {
                let result = strings::trim_suffix(inst.string(), " SY")
                return strings::to_lower(result)
            }
        }
    }
    return strings::to_lower(inst.string())
}
