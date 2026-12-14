// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/mips.go
module asmgen

export let arch_mips = &Arch {
    name: "mipsx",
    build: "mips || mipsle",
    word_bits: 32,
    word_bytes: 4,
    carry_safe_loop: true,
    regs: [
        "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12", "R13", "R14",
        "R15", "R16", "R17", "R18", "R19", "R20", "R21", "R22", "R24", "R25"
    ],
    reg0: "R0",
    reg_tmp: "R23",
    reg_carry: "R24",
    reg_alt_carry: "R25",
    mov: "MOVW",
    add: "ADDU",
    sltu: "SGTU",
    sub: "SUBU",
    mul_wide_f: mips_mul_wide,
    lsh: "SLL",
    rsh: "SRL",
    and: "AND",
    or: "OR",
    xor: "XOR",
    jmp_zero: "BEQ %s, %s",
    jmp_non_zero: "BNE %s, %s",
}

function mips_mul_wide(mutable a: &Asm, src1: Reg, src2: Reg, dstlo: Reg, dsthi: Reg) {
    a.printf("\tMULU %s, %s\n\tMOVW LO, %s\n\tMOVW HI, %s\n", src1, src2, dstlo, dsthi)
}
