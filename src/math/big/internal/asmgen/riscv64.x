// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/riscv64.go
module asmgen

export let arch_riscv64 = &Arch {
    name: "riscv64",
    word_bits: 64,
    word_bytes: 8,
    carry_safe_loop: true,
    regs: [
        "X5", "X6", "X7", "X8", "X9", "X10", "X11", "X12", "X13", "X14", "X15", "X16", "X17",
        "X18", "X19", "X20", "X21", "X22", "X23", "X24", "X25", "X26", "X30"
    ],
    reg0: "X0",
    reg_carry: "X28",
    reg_alt_carry: "X29",
    reg_tmp: "X31",
    mov: "MOV",
    add: "ADD",
    sub: "SUB",
    mul: "MUL",
    mulhi: "MULHU",
    lsh: "SLL",
    rsh: "SRL",
    and: "AND",
    or: "OR",
    xor: "XOR",
    sltu: "SLTU",
    jmp_zero: "BEQZ %s, %s",
    jmp_non_zero: "BNEZ %s, %s",
}
