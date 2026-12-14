// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file encapsulates some of the odd characteristics of the
// s390x instruction set, to minimize its interaction
// with the core of the assembler.

// Translated from go1.27.5 src/cmd/asm/internal/arch/s390x.go
module arch

import cmd.internal.obj.s390x

function jump_s390x(word: string) -> boolean {
    when word is {
        "BRC" | "BC" | "BCL" | "BEQ" | "BGE" | "BGT" | "BL" | "BLE" | "BLEU" | "BLT" | "BLTU" | "BNE" | "BR" | "BVC" | "BVS" | "BRCT" | "BRCTG" | "CMPBEQ" | "CMPBGE" | "CMPBGT" | "CMPBLE" | "CMPBLT" | "CMPBNE" | "CMPUBEQ" | "CMPUBGE" | "CMPUBGT" | "CMPUBLE" | "CMPUBLT" | "CMPUBNE" | "CRJ" | "CGRJ" | "CLRJ" | "CLGRJ" | "CIJ" | "CGIJ" | "CLIJ" | "CLGIJ" | "CALL" | "JMP" => {
            return true
        }
    }
    return false
}

function s390x_register_number(name: string, n: int16) -> (int16, boolean) {
    when name is {
        "AR" => {
            if 0 <= n and n <= 15 {
                return (s390x::REG_AR0 + n, true)
            }
        }
        "F" => {
            if 0 <= n and n <= 15 {
                return (s390x::REG_F0 + n, true)
            }
        }
        "R" => {
            if 0 <= n and n <= 15 {
                return (s390x::REG_R0 + n, true)
            }
        }
        "V" => {
            if 0 <= n and n <= 31 {
                return (s390x::REG_V0 + n, true)
            }
        }
    }
    return (0, false)
}
