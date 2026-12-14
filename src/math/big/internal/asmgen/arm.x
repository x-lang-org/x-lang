// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/arm.go
module asmgen

export let arch_arm = &Arch {
    name: "arm",
    word_bits: 32,
    word_bytes: 4,
    carry_safe_loop: true,
    regs: ["R0", "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "R11", "R12"],
    reg_shift: true,
    mov: "MOVW",
    add: "ADD",
    adds: "ADD.S",
    adc: "ADC",
    adcs: "ADC.S",
    sub: "SUB",
    subs: "SUB.S",
    sbc: "SBC",
    sbcs: "SBC.S",
    rsb: "RSB",
    and: "AND",
    or: "ORR",
    xor: "EOR",
    mul_wide_f: arm_mul_wide,
    add_words: "ADD %s<<2, %s, %s",
    jmp_zero: "TEQ $0, %s; BEQ %s",
    jmp_non_zero: "TEQ $0, %s; BNE %s",
    load_inc_n: arm_load_inc_n,
    load_dec_n: arm_load_dec_n,
    store_inc_n: arm_store_inc_n,
    store_dec_n: arm_store_dec_n,
}

function arm_mul_wide(mutable a: &Asm, src1: Reg, src2: Reg, dstlo: Reg, dsthi: Reg) {
    a.printf("\tMULLU %s, %s, (%s, %s)\n", src1, src2, dsthi, dstlo)
}

function arm_load_inc_n(mutable a: &Asm, p: RegPtr, regs: [Reg]) {
    for r in regs {
        a.printf("\tMOVW.P %d(%s), %s\n", a.arch.word_bytes, p, r)
    }
}

function arm_load_dec_n(mutable a: &Asm, p: RegPtr, regs: [Reg]) {
    for r in regs {
        a.printf("\tMOVW.W %d(%s), %s\n", -a.arch.word_bytes, p, r)
    }
}

function arm_store_inc_n(mutable a: &Asm, p: RegPtr, regs: [Reg]) {
    for r in regs {
        a.printf("\tMOVW.P %s, %d(%s)\n", r, a.arch.word_bytes, p)
    }
}

function arm_store_dec_n(mutable a: &Asm, p: RegPtr, regs: [Reg]) {
    for r in regs {
        a.printf("\tMOVW.W %s, %d(%s)\n", r, -a.arch.word_bytes, p)
    }
}
