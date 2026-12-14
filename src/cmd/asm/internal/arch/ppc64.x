// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file encapsulates some of the odd characteristics of the
// 64-bit PowerPC (PPC64) instruction set, to minimize its interaction
// with the core of the assembler.

// Translated from go1.27.5 src/cmd/asm/internal/arch/ppc64.go
module arch

import cmd.internal.obj
import cmd.internal.obj.ppc64

function jump_ppc64(word: string) -> boolean {
    when word is {
        "BC" | "BCL" | "BEQ" | "BGE" | "BGT" | "BL" | "BLE" | "BLT" | "BNE" | "BR" | "BVC" | "BVS" | "BDNZ" | "BDZ" | "CALL" | "JMP" => {
            return true
        }
    }
    return false
}

// is_ppc64_cmp reports whether the op (as defined by an ppc64.A* constant) is
// one of the CMP instructions that require special handling.
export function is_ppc64_cmp(op: obj::As) -> boolean {
    when op is {
        ppc64::ACMP | ppc64::ACMPU | ppc64::ACMPW | ppc64::ACMPWU | ppc64::AFCMPO | ppc64::AFCMPU | ppc64::ADCMPO | ppc64::ADCMPU | ppc64::ADCMPOQ | ppc64::ADCMPUQ => {
            return true
        }
    }
    return false
}

// is_ppc64_neg reports whether the op (as defined by an ppc64.A* constant) is
// one of the NEG-like instructions that require special handling.
export function is_ppc64_neg(op: obj::As) -> boolean {
    when op is {
        ppc64::AADDMECC | ppc64::AADDMEVCC | ppc64::AADDMEV | ppc64::AADDME | ppc64::AADDZECC | ppc64::AADDZEVCC | ppc64::AADDZEV | ppc64::AADDZE | ppc64::ACNTLZDCC | ppc64::ACNTLZD | ppc64::ACNTLZWCC | ppc64::ACNTLZW | ppc64::AEXTSBCC | ppc64::AEXTSB | ppc64::AEXTSHCC | ppc64::AEXTSH | ppc64::AEXTSWCC | ppc64::AEXTSW | ppc64::ANEGCC | ppc64::ANEGVCC | ppc64::ANEGV | ppc64::ANEG | ppc64::ASLBMFEE | ppc64::ASLBMFEV | ppc64::ASLBMTE | ppc64::ASUBMECC | ppc64::ASUBMEVCC | ppc64::ASUBMEV | ppc64::ASUBME | ppc64::ASUBZECC | ppc64::ASUBZEVCC | ppc64::ASUBZEV | ppc64::ASUBZE => {
            return true
        }
    }
    return false
}

function ppc64_register_number(name: string, n: int16) -> (int16, boolean) {
    when name is {
        "CR" => {
            if 0 <= n and n <= 7 {
                return (ppc64::REG_CR0 + n, true)
            }
        }
        "A" => {
            if 0 <= n and n <= 8 {
                return (ppc64::REG_A0 + n, true)
            }
        }
        "VS" => {
            if 0 <= n and n <= 63 {
                return (ppc64::REG_VS0 + n, true)
            }
        }
        "V" => {
            if 0 <= n and n <= 31 {
                return (ppc64::REG_V0 + n, true)
            }
        }
        "F" => {
            if 0 <= n and n <= 31 {
                return (ppc64::REG_F0 + n, true)
            }
        }
        "R" => {
            if 0 <= n and n <= 31 {
                return (ppc64::REG_R0 + n, true)
            }
        }
        "SPR" => {
            if 0 <= n and n <= 1024 {
                return (ppc64::REG_SPR0 + n, true)
            }
        }
    }
    return (0, false)
}
