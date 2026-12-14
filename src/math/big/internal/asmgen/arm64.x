// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/arm64.go
module asmgen

export let arch_arm64 = &Arch {
    name: "arm64",
    word_bits: 64,
    word_bytes: 8,
    carry_safe_loop: true,
    regs: [
        "R0", "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12", "R13",
        "R14", "R15", "R16", "R17", "R19", "R20", "R21", "R22", "R23", "R24", "R25", "R26"
    ],
    reg0: "ZR",
    mov: "MOVD",
    add: "ADD",
    adds: "ADDS",
    adc: "ADC",
    adcs: "ADCS",
    sub: "SUB",
    subs: "SUBS",
    sbc: "SBC",
    sbcs: "SBCS",
    mul: "MUL",
    mulhi: "UMULH",
    lsh: "LSL",
    rsh: "LSR",
    and: "AND",
    or: "ORR",
    xor: "EOR",
    add_words: "ADD %[1]s<<3, %[2]s, %[3]s",
    jmp_zero: "CBZ %s, %s",
    jmp_non_zero: "CBNZ %s, %s",
    load_inc_n: arm64_load_inc_n,
    load_dec_n: arm64_load_dec_n,
    store_inc_n: arm64_store_inc_n,
    store_dec_n: arm64_store_dec_n,
}

function arm64_load_inc_n(mutable a: &Asm, p: RegPtr, regs: [Reg]) {
    if regs.length() == 1 {
        a.printf("\tMOVD.P %d(%s), %s\n", a.arch.word_bytes, p, regs[0])
        return
    }
    a.printf("\tLDP.P %d(%s), (%s, %s)\n", regs.length() * a.arch.word_bytes, p, regs[0], regs[1])
    let mutable i: integer = 0
    {
        i = 2
        while i + 2 <= regs.length() {
            a.printf("\tLDP %d(%s), (%s, %s)\n", (i - regs.length()) * a.arch.word_bytes, p, regs[i], regs[i + 1])
            i += 2
        }
    }
    if i < regs.length() {
        a.printf("\tMOVD %d(%s), %s\n", -1 * a.arch.word_bytes, p, regs[i])
    }
}

function arm64_load_dec_n(mutable a: &Asm, p: RegPtr, regs: [Reg]) {
    if regs.length() == 1 {
        a.printf("\tMOVD.W -%d(%s), %s\n", a.arch.word_bytes, p, regs[0])
        return
    }
    a.printf("\tLDP.W %d(%s), (%s, %s)\n", -regs.length() * a.arch.word_bytes, p, regs[regs.length() - 1], regs[regs.length() - 2])
    let mutable i: integer = 0
    {
        i = 2
        while i + 2 <= regs.length() {
            a.printf("\tLDP %d(%s), (%s, %s)\n", i * a.arch.word_bytes, p, regs[regs.length() - 1 - i], regs[regs.length() - 2 - i])
            i += 2
        }
    }
    if i < regs.length() {
        a.printf("\tMOVD %d(%s), %s\n", i * a.arch.word_bytes, p, regs[0])
    }
}

function arm64_store_inc_n(mutable a: &Asm, p: RegPtr, regs: [Reg]) {
    if regs.length() == 1 {
        a.printf("\tMOVD.P %s, %d(%s)\n", regs[0], a.arch.word_bytes, p)
        return
    }
    a.printf("\tSTP.P (%s, %s), %d(%s)\n", regs[0], regs[1], regs.length() * a.arch.word_bytes, p)
    let mutable i: integer = 0
    {
        i = 2
        while i + 2 <= regs.length() {
            a.printf("\tSTP (%s, %s), %d(%s)\n", regs[i], regs[i + 1], (i - regs.length()) * a.arch.word_bytes, p)
            i += 2
        }
    }
    if i < regs.length() {
        a.printf("\tMOVD %s, %d(%s)\n", regs[i], -1 * a.arch.word_bytes, p)
    }
}

function arm64_store_dec_n(mutable a: &Asm, p: RegPtr, regs: [Reg]) {
    if regs.length() == 1 {
        a.printf("\tMOVD.W %s, -%d(%s)\n", regs[0], a.arch.word_bytes, p)
        return
    }
    a.printf("\tSTP.W (%s, %s), %d(%s)\n", regs[regs.length() - 1], regs[regs.length() - 2], -regs.length() * a.arch.word_bytes, p)
    let mutable i: integer = 0
    {
        i = 2
        while i + 2 <= regs.length() {
            a.printf("\tSTP (%s, %s), %d(%s)\n", regs[regs.length() - 1 - i], regs[regs.length() - 2 - i], i * a.arch.word_bytes, p)
            i += 2
        }
    }
    if i < regs.length() {
        a.printf("\tMOVD %s, %d(%s)\n", regs[0], i * a.arch.word_bytes, p)
    }
}
