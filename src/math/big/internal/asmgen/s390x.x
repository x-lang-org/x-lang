// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/s390x.go
module asmgen

export let arch_s390_x = &Arch {
    name: "s390x",
    word_bits: 64,
    word_bytes: 8,
    carry_safe_loop: true,
    regs: ["R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12"],
    reg0: "R0",
    reg_tmp: "R10",
    setup: s390x_setup,
    max_columns: 2,
    op3: s390x_op3,
    hint: s390x_hint,
    mov: "MOVD",
    adds: "ADDC",
    adcs: "ADDE",
    subs: "SUBC",
    sbcs: "SUBE",
    mul_wide_f: s390_mul_wide,
    lsh: "SLD",
    rsh: "SRD",
    and: "AND",
    or: "OR",
    xor: "XOR",
    neg: "NEG",
    lea: "LAY",
    jmp_zero: "CMPBEQ %s, $0, %s",
    jmp_non_zero: "CMPBNE %s, $0, %s",
}

function s390x_setup(f: &Func) {
    let mutable a = f.asm
    if f.name == "addVV" or f.name == "subVV" {
        a.printf("\tMOVB ·hasVX(SB), R1\n")
        a.printf("\tCMPBEQ R1, $0, novec\n")
        a.printf("\tJMP ·%svec(SB)\n", f.name)
        a.printf("novec:\n")
    }
    a.printf("\tMOVD $0, R0\n")
}

function s390x_op3(name: string) -> boolean {
    if name == "AND" {
        return false
    }
    return true
}

function s390x_hint(_: &Asm, h: Hint) -> string {
    when h is {
        HINT_MUL_SRC => {
            return "R11"
        }
        HINT_MUL_HI => {
            return "R10"
        }
    }
    return ""
}

function s390_mul_wide(mutable a: &Asm, src1: Reg, src2: Reg, dstlo: Reg, dsthi: Reg) {
    if src1.name != "R11" and src2.name != "R11" {
        a.fatalf("mulWide src1 or src2 must be R11")
    }
    if dstlo.name != "R11" {
        a.fatalf("mulWide dstlo must be R11")
    }
    if dsthi.name != "R10" {
        a.fatalf("mulWide dsthi must be R10")
    }
    let mutable src = src1
    if src.name == "R11" {
        src = src2
    }
    a.printf("\tMLGR %s, R10\n", src)
}
