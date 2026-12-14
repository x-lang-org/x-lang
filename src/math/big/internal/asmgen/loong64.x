// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/loong64.go
module asmgen

export let arch_loong64 = &Arch {
    name: "loong64",
    word_bits: 64,
    word_bytes: 8,
    carry_safe_loop: true,
    regs: [
        "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12", "R13", "R14", "R15", "R16", "R17",
        "R18", "R19", "R20", "R21", "R23", "R24", "R25", "R26", "R27", "R31"
    ],
    reg0: "R0",
    reg_carry: "R28",
    reg_alt_carry: "R29",
    reg_tmp: "R30",
    mov: "MOVV",
    add: "ADDVU",
    sub: "SUBVU",
    sltu: "SGTU",
    mul: "MULV",
    mulhi: "MULHVU",
    lsh: "SLLV",
    rsh: "SRLV",
    and: "AND",
    or: "OR",
    xor: "XOR",
    add_words: "ALSLV $3, %[1]s, %[2]s, %[3]s",
    jmp_zero: "BEQ %s, %s",
    jmp_non_zero: "BNE %s, %s",
}
