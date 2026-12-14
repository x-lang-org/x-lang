// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/386.go
module asmgen

import fmt

export let arch386 = &Arch {
    name: "386",
    word_bits: 32,
    word_bytes: 4,
    regs: ["BX", "SI", "DI", "BP", "CX", "DX", "AX"],
    op3: x86_op3,
    hint: x86_hint,
    mem_ok: true,
    sub_carry_is_borrow: true,
    max_columns: 1,
    mem_index: _386_mem_index,
    mov: "MOVL",
    adds: "ADDL",
    adcs: "ADCL",
    subs: "SUBL",
    sbcs: "SBBL",
    lsh: "SHLL",
    lshd: "SHLL",
    rsh: "SHRL",
    rshd: "SHRL",
    and: "ANDL",
    or: "ORL",
    xor: "XORL",
    neg: "NEGL",
    lea: "LEAL",
    mul_wide_f: x86_mul_wide,
    add_words: "LEAL (%[2]s)(%[1]s*4), %[3]s",
    jmp_zero: "TESTL %[1]s, %[1]s; JZ %[2]s",
    jmp_non_zero: "TESTL %[1]s, %[1]s; JNZ %[2]s",
    loop_bottom: "SUBL $1, %[1]s; JNZ %[2]s",
    loop_bottom_neg: "ADDL $1, %[1]s; JNZ %[2]s",
}

function _386_mem_index(a: &Asm, off: integer, ix: Reg, p: RegPtr) -> Reg {
    return Reg { name: fmt::sprintf("%d(%s)(%s*%d)", off, p, ix, a.arch.word_bytes) }
}
