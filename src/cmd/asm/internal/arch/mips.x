// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file encapsulates some of the odd characteristics of the
// MIPS (MIPS64) instruction set, to minimize its interaction
// with the core of the assembler.

// Translated from go1.27.5 src/cmd/asm/internal/arch/mips.go
module arch

import cmd.internal.obj
import cmd.internal.obj.mips

function jump_mips(word: string) -> boolean {
    when word is {
        "BEQ" | "BFPF" | "BFPT" | "BGEZ" | "BGEZAL" | "BGTZ" | "BLEZ" | "BLTZ" | "BLTZAL" | "BNE" | "JMP" | "JAL" | "CALL" => {
            return true
        }
    }
    return false
}

// is_mipscmp reports whether the op (as defined by an mips.A* constant) is
// one of the CMP instructions that require special handling.
export function is_mipscmp(op: obj::As) -> boolean {
    when op is {
        mips::ACMPEQF | mips::ACMPEQD | mips::ACMPGEF | mips::ACMPGED | mips::ACMPGTF | mips::ACMPGTD => {
            return true
        }
    }
    return false
}

// is_mipsmul reports whether the op (as defined by an mips.A* constant) is
// one of the MUL/DIV/REM/MADD/MSUB instructions that require special handling.
export function is_mipsmul(op: obj::As) -> boolean {
    when op is {
        mips::AMUL | mips::AMULU | mips::AMULV | mips::AMULVU | mips::ADIV | mips::ADIVU | mips::ADIVV | mips::ADIVVU | mips::AREM | mips::AREMU | mips::AREMV | mips::AREMVU | mips::AMADD | mips::AMSUB => {
            return true
        }
    }
    return false
}

function mips_register_number(name: string, n: int16) -> (int16, boolean) {
    when name is {
        "F" => {
            if 0 <= n and n <= 31 {
                return (mips::REG_F0 + n, true)
            }
        }
        "FCR" => {
            if 0 <= n and n <= 31 {
                return (mips::REG_FCR0 + n, true)
            }
        }
        "M" => {
            if 0 <= n and n <= 31 {
                return (mips::REG_M0 + n, true)
            }
        }
        "R" => {
            if 0 <= n and n <= 31 {
                return (mips::REG_R0 + n, true)
            }
        }
        "W" => {
            if 0 <= n and n <= 31 {
                return (mips::REG_W0 + n, true)
            }
        }
    }
    return (0, false)
}
