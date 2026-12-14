// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/amd64.go
module asmgen

export let arch_amd64 = &Arch {
    name: "amd64",
    word_bits: 64,
    word_bytes: 8,
    regs: ["BX", "SI", "DI", "R8", "R9", "R10", "R11", "R12", "R13", "R14", "R15", "AX", "DX", "CX"],
    op3: x86_op3,
    hint: x86_hint,
    mem_ok: true,
    sub_carry_is_borrow: true,
    options: { OPTION_ALT_CARRY: amd64_jmp_adx },
    mov: "MOVQ",
    adds: "ADDQ",
    adcs: "ADCQ",
    subs: "SUBQ",
    sbcs: "SBBQ",
    lsh: "SHLQ",
    lshd: "SHLQ",
    rsh: "SHRQ",
    rshd: "SHRQ",
    and: "ANDQ",
    or: "ORQ",
    xor: "XORQ",
    neg: "NEGQ",
    lea: "LEAQ",
    add_f: amd64_add,
    mul_wide_f: x86_mul_wide,
    add_words: "LEAQ (%[2]s)(%[1]s*8), %[3]s",
    jmp_zero: "TESTQ %[1]s, %[1]s; JZ %[2]s",
    jmp_non_zero: "TESTQ %[1]s, %[1]s; JNZ %[2]s",
    loop_bottom: "SUBQ $1, %[1]s; JNZ %[2]s",
    loop_bottom_neg: "ADDQ $1, %[1]s; JNZ %[2]s",
}

function amd64_jmp_adx(mutable a: &Asm, label: string) {
    a.printf("\tCMPB ·hasADX(SB), $0; JNZ %s\n", label)
}

function amd64_add(mutable a: &Asm, src1: Reg, src2: Reg, dst: Reg, carry: Carry) -> boolean {
    if a.enabled(OPTION_ALT_CARRY) {
        if carry & USE_CARRY != 0 and carry & (SET_CARRY | SMASH_CARRY) != 0 {
            if carry & ALT_CARRY != 0 {
                a.op3("ADOXQ", src1, src2, dst)
            } else {
                a.op3("ADCXQ", src1, src2, dst)
            }
            return true
        }
        if carry & (SET_CARRY | USE_CARRY) == SET_CARRY and a.is_zero(src1) and src2 == dst {
            a.printf("\tTESTQ AX, AX\n")
            return true
        }
        if carry != KEEP_CARRY {
            a.fatalf("unsupported carry")
        }
    }
    return false
}

function x86_op3(name: string) -> boolean {
    return false
}

function x86_hint(mutable a: &Asm, h: Hint) -> string {
    when h is {
        HINT_SHIFT_COUNT => {
            return "CX"
        }
        HINT_MUL_SRC => {
            if a.enabled(OPTION_ALT_CARRY) {
                return "DX"
            }
            return "AX"
        }
        HINT_MUL_HI => {
            if a.enabled(OPTION_ALT_CARRY) {
                return ""
            }
            return "DX"
        }
    }
    return ""
}

function x86_suffix(a: &Asm) -> string {
    if a.arch.name == "386" {
        return "L"
    }
    return "Q"
}

function x86_mul_wide(mutable a: &Asm, src1: Reg, mutable src2: Reg, dstlo: Reg, dsthi: Reg) {
    if a.enabled(OPTION_ALT_CARRY) {
        if src1.name != "DX" {
            if src2.name != "DX" {
                a.fatalf("mul src1 or src2 must be DX")
            }
            src2 = src1
        }
        a.printf("\tMULXQ %s, %s, %s\n", src2, dstlo, dsthi)
        return
    }
    if src1.name != "AX" {
        if src2.name != "AX" {
            a.fatalf("mulwide src1 or src2 must be AX")
        }
        src2 = src1
    }
    if dstlo.name != "AX" {
        a.fatalf("mulwide dstlo must be AX")
    }
    if dsthi.name != "DX" {
        a.fatalf("mulwide dsthi must be DX")
    }
    a.printf("\tMUL%s %s\n", x86_suffix(a), src2)
}
