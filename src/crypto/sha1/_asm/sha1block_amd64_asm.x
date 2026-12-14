// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/sha1/_asm/sha1block_amd64_asm.go
module main

import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

function main() {
    package("crypto/sha1")
    constraint_expr("!purego")
    block_avx2()
    block_shani()
    generate()
}

export function update_hash(a: GPPhysical, tb: GPPhysical, c: GPPhysical, d: GPPhysical, e: GPPhysical) {
    addl(Mem { base: r9 }, a)
    movl(a, Mem { base: r9 })
    addl(Mem { base: r9 }.offset(4), tb)
    movl(tb, Mem { base: r9 }.offset(4))
    addl(Mem { base: r9 }.offset(8), c)
    movl(c, Mem { base: r9 }.offset(8))
    addl(Mem { base: r9 }.offset(12), d)
    movl(d, Mem { base: r9 }.offset(12))
    addl(Mem { base: r9 }.offset(16), e)
    movl(e, Mem { base: r9 }.offset(16))
}

export function precalc_0(offset: integer) {
    vmovdqu(Mem { base: r10 }.offset(offset), x0)
}

export function precalc_1(offset: integer) {
    vinserti128(imm(1), Mem { base: r13 }.offset(offset), y0, y0)
}

export function precalc_2(yreg: VecPhysical) {
    vpshufb(y10, y0, yreg)
}

export function precalc_4(yreg: VecPhysical, k_offset: integer) {
    vpaddd(Mem { base: r8 }.offset(k_offset), yreg, y0)
}

export function precalc_7(offset: integer) {
    vmovdqu(y0, Mem { base: r14 }.offset(offset * 2))
}

// Message scheduling pre-compute for rounds 0-15
// - R13 is a pointer to even 64-byte block
// - R10 is a pointer to odd 64-byte block
// - R14 is a pointer to temp buffer
// - X0 is used as temp register
// - YREG is clobbered as part of computation
// - OFFSET chooses 16 byte chunk within a block
// - R8 is a pointer to constants block
// - K_OFFSET chooses K constants relevant to this round
// - X10 holds swap mask
export function precalc_00_15(offset: integer, yreg: VecPhysical) {
    precalc_0(offset)
    precalc_1(offset)
    precalc_2(yreg)
    precalc_4(yreg, 0x0)
    precalc_7(offset)
}

export function precalc_16(reg_sub_16: VecPhysical, reg_sub_12: VecPhysical, reg_sub_4: VecPhysical, reg: VecPhysical) {
    vpalignr(imm(8), reg_sub_16, reg_sub_12, reg)
    vpsrldq(imm(4), reg_sub_4, y0)
}

export function precalc_17(reg_sub_16: VecPhysical, reg_sub_8: VecPhysical, reg: VecPhysical) {
    vpxor(reg_sub_8, reg, reg)
    vpxor(reg_sub_16, y0, y0)
}

export function precalc_18(reg: VecPhysical) {
    vpxor(y0, reg, reg)
    vpslldq(imm(12), reg, y9)
}

export function precalc_19(reg: VecPhysical) {
    vpslld(imm(1), reg, y0)
    vpsrld(imm(31), reg, reg)
}

export function precalc_20(reg: VecPhysical) {
    vpor(reg, y0, y0)
    vpslld(imm(2), y9, reg)
}

export function precalc_21(reg: VecPhysical) {
    vpsrld(imm(30), y9, y9)
    vpxor(reg, y0, y0)
}

export function precalc_23(reg: VecPhysical, k_offset: integer, offset: integer) {
    vpxor(y9, y0, reg)
    vpaddd(Mem { base: r8 }.offset(k_offset), reg, y0)
    vmovdqu(y0, Mem { base: r14 }.offset(offset))
}

// Message scheduling pre-compute for rounds 16-31
// - calculating last 32 w[i] values in 8 XMM registers
// - pre-calculate K+w[i] values and store to mem
// - for later load by ALU add instruction.
// - "brute force" vectorization for rounds 16-31 only
// - due to w[i]->w[i-3] dependency.
// - clobbers 5 input ymm registers REG_SUB*
// - uses X0 and X9 as temp registers
// - As always, R8 is a pointer to constants block
// - and R14 is a pointer to temp buffer
export function precalc_16_31(reg: VecPhysical, reg_sub_4: VecPhysical, reg_sub_8: VecPhysical, reg_sub_12: VecPhysical, reg_sub_16: VecPhysical, k_offset: integer, offset: integer) {
    precalc_16(reg_sub_16, reg_sub_12, reg_sub_4, reg)
    precalc_17(reg_sub_16, reg_sub_8, reg)
    precalc_18(reg)
    precalc_19(reg)
    precalc_20(reg)
    precalc_21(reg)
    precalc_23(reg, k_offset, offset)
}

export function precalc_32(reg_sub_8: VecPhysical, reg_sub_4: VecPhysical) {
    vpalignr(imm(8), reg_sub_8, reg_sub_4, y0)
}

export function precalc_33(reg_sub_28: VecPhysical, reg: VecPhysical) {
    vpxor(reg_sub_28, reg, reg)
}

export function precalc_34(reg_sub_16: VecPhysical) {
    vpxor(reg_sub_16, y0, y0)
}

export function precalc_35(reg: VecPhysical) {
    vpxor(y0, reg, reg)
}

export function precalc_36(reg: VecPhysical) {
    vpslld(imm(2), reg, y0)
}

export function precalc_37(reg: VecPhysical) {
    vpsrld(imm(30), reg, reg)
    vpor(reg, y0, reg)
}

export function precalc_39(reg: VecPhysical, k_offset: integer, offset: integer) {
    vpaddd(Mem { base: r8 }.offset(k_offset), reg, y0)
    vmovdqu(y0, Mem { base: r14 }.offset(offset))
}

export function precalc_32_79(reg: VecPhysical, reg_sub_4: VecPhysical, reg_sub_8: VecPhysical, reg_sub_16: VecPhysical, reg_sub_28: VecPhysical, k_offset: integer, offset: integer) {
    precalc_32(reg_sub_8, reg_sub_4)
    precalc_33(reg_sub_28, reg)
    precalc_34(reg_sub_16)
    precalc_35(reg)
    precalc_36(reg)
    precalc_37(reg)
    precalc_39(reg, k_offset, offset)
}

export function precalc() {
    precalc_00_15(0, y15)
    precalc_00_15(0x10, y14)
    precalc_00_15(0x20, y13)
    precalc_00_15(0x30, y12)
    precalc_16_31(y8, y12, y13, y14, y15, 0, 0x80)
    precalc_16_31(y7, y8, y12, y13, y14, 0x20, 0xa0)
    precalc_16_31(y5, y7, y8, y12, y13, 0x20, 0xc0)
    precalc_16_31(y3, y5, y7, y8, y12, 0x20, 0xe0)
    precalc_32_79(y15, y3, y5, y8, y14, 0x20, 0x100)
    precalc_32_79(y14, y15, y3, y7, y13, 0x20, 0x120)
    precalc_32_79(y13, y14, y15, y5, y12, 0x40, 0x140)
    precalc_32_79(y12, y13, y14, y3, y8, 0x40, 0x160)
    precalc_32_79(y8, y12, y13, y15, y7, 0x40, 0x180)
    precalc_32_79(y7, y8, y12, y14, y5, 0x40, 0x1a0)
    precalc_32_79(y5, y7, y8, y13, y3, 0x40, 0x1c0)
    precalc_32_79(y3, y5, y7, y12, y15, 0x60, 0x1e0)
    precalc_32_79(y15, y3, y5, y8, y14, 0x60, 0x200)
    precalc_32_79(y14, y15, y3, y7, y13, 0x60, 0x220)
    precalc_32_79(y13, y14, y15, y5, y12, 0x60, 0x240)
    precalc_32_79(y12, y13, y14, y3, y8, 0x60, 0x260)
}

export function calc_f1_pre(offset: integer, reg_a: GPPhysical, reg_b: GPPhysical, reg_c: GPPhysical, reg_e: GPPhysical) {
    addl(Mem { base: r15 }.offset(offset), reg_e)
    andnl(reg_c, reg_a, ebp)
    leal(Mem { base: reg_e, index: reg_b, scale: 1 }, reg_e)
    rorxl(imm(0x1b), reg_a, r12_l)
    rorxl(imm(2), reg_a, reg_b)
}

export function calc_f1_post(reg_a: GPPhysical, reg_b: GPPhysical, reg_e: GPPhysical) {
    andl(reg_b, reg_a)
    xorl(ebp, reg_a)
    leal(Mem { base: reg_e, index: r12, scale: 1 }, reg_e)
}

export function calc_0() {
    movl(esi, ebx)
    rorxl(imm(2), esi, esi)
    andnl(eax, ebx, ebp)
    andl(edi, ebx)
    xorl(ebp, ebx)
    calc_f1_pre(0x0, ecx, ebx, edi, edx)
    precalc_0(0x80)
    calc_f1_post(ecx, esi, edx)
}

export function calc_1() {
    calc_f1_pre(0x4, edx, ecx, esi, eax)
    precalc_1(0x80)
    calc_f1_post(edx, ebx, eax)
}

export function calc_2() {
    calc_f1_pre(0x8, eax, edx, ebx, edi)
    precalc_2(y15)
    calc_f1_post(eax, ecx, edi)
}

export function calc_3() {
    calc_f1_pre(0xc, edi, eax, ecx, esi)
    calc_f1_post(edi, edx, esi)
}

export function calc_4() {
    calc_f1_pre(0x20, esi, edi, edx, ebx)
    precalc_4(y15, 0x0)
    calc_f1_post(esi, eax, ebx)
}

export function calc_5() {
    calc_f1_pre(0x24, ebx, esi, eax, ecx)
    calc_f1_post(ebx, edi, ecx)
}

export function calc_6() {
    calc_f1_pre(0x28, ecx, ebx, edi, edx)
    calc_f1_post(ecx, esi, edx)
}

export function calc_7() {
    calc_f1_pre(0x2c, edx, ecx, esi, eax)
    precalc_7(0x0)
    calc_f1_post(edx, ebx, eax)
}

export function calc_8() {
    calc_f1_pre(0x40, eax, edx, ebx, edi)
    precalc_0(0x90)
    calc_f1_post(eax, ecx, edi)
}

export function calc_9() {
    calc_f1_pre(0x44, edi, eax, ecx, esi)
    precalc_1(0x90)
    calc_f1_post(edi, edx, esi)
}

export function calc_10() {
    calc_f1_pre(0x48, esi, edi, edx, ebx)
    precalc_2(y14)
    calc_f1_post(esi, eax, ebx)
}

export function calc_11() {
    calc_f1_pre(0x4c, ebx, esi, eax, ecx)
    calc_f1_post(ebx, edi, ecx)
}

export function calc_12() {
    calc_f1_pre(0x60, ecx, ebx, edi, edx)
    precalc_4(y14, 0x0)
    calc_f1_post(ecx, esi, edx)
}

export function calc_13() {
    calc_f1_pre(0x64, edx, ecx, esi, eax)
    calc_f1_post(edx, ebx, eax)
}

export function calc_14() {
    calc_f1_pre(0x68, eax, edx, ebx, edi)
    calc_f1_post(eax, ecx, edi)
}

export function calc_15() {
    calc_f1_pre(0x6c, edi, eax, ecx, esi)
    precalc_7(0x10)
    calc_f1_post(edi, edx, esi)
}

export function calc_16() {
    calc_f1_pre(0x80, esi, edi, edx, ebx)
    precalc_0(0xa0)
    calc_f1_post(esi, eax, ebx)
}

export function calc_17() {
    calc_f1_pre(0x84, ebx, esi, eax, ecx)
    precalc_1(0xa0)
    calc_f1_post(ebx, edi, ecx)
}

export function calc_18() {
    calc_f1_pre(0x88, ecx, ebx, edi, edx)
    precalc_2(y13)
    calc_f1_post(ecx, esi, edx)
}

export function calc_f2_pre(offset: integer, reg_a: GPPhysical, reg_b: GPPhysical, reg_e: GPPhysical) {
    addl(Mem { base: r15 }.offset(offset), reg_e)
    leal(Mem { base: reg_e, index: reg_b, scale: 1 }, reg_e)
    rorxl(imm(0x1b), reg_a, r12_l)
    rorxl(imm(2), reg_a, reg_b)
}

export function calc_f2_post(reg_a: GPPhysical, reg_b: GPPhysical, reg_c: GPPhysical, reg_e: GPPhysical) {
    xorl(reg_b, reg_a)
    addl(r12_l, reg_e)
    xorl(reg_c, reg_a)
}

export function calc_19() {
    calc_f2_pre(0x8c, edx, ecx, eax)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_20() {
    calc_f2_pre(0xa0, eax, edx, edi)
    precalc_4(y13, 0x0)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_21() {
    calc_f2_pre(0xa4, edi, eax, esi)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_22() {
    calc_f2_pre(0xa8, esi, edi, ebx)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_23() {
    calc_f2_pre(0xac, ebx, esi, ecx)
    precalc_7(0x20)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_24() {
    calc_f2_pre(0xc0, ecx, ebx, edx)
    precalc_0(0xb0)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_25() {
    calc_f2_pre(0xc4, edx, ecx, eax)
    precalc_1(0xb0)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_26() {
    calc_f2_pre(0xc8, eax, edx, edi)
    precalc_2(y12)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_27() {
    calc_f2_pre(0xcc, edi, eax, esi)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_28() {
    calc_f2_pre(0xe0, esi, edi, ebx)
    precalc_4(y12, 0x0)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_29() {
    calc_f2_pre(0xe4, ebx, esi, ecx)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_30() {
    calc_f2_pre(0xe8, ecx, ebx, edx)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_31() {
    calc_f2_pre(0xec, edx, ecx, eax)
    precalc_7(0x30)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_32() {
    calc_f2_pre(0x100, eax, edx, edi)
    precalc_16(y15, y14, y12, y8)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_33() {
    calc_f2_pre(0x104, edi, eax, esi)
    precalc_17(y15, y13, y8)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_34() {
    calc_f2_pre(0x108, esi, edi, ebx)
    precalc_18(y8)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_35() {
    calc_f2_pre(0x10c, ebx, esi, ecx)
    precalc_19(y8)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_36() {
    calc_f2_pre(0x120, ecx, ebx, edx)
    precalc_20(y8)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_37() {
    calc_f2_pre(0x124, edx, ecx, eax)
    precalc_21(y8)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_38() {
    calc_f2_pre(0x128, eax, edx, edi)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_f3_pre(offset: integer, reg_e: GPPhysical) {
    addl(Mem { base: r15 }.offset(offset), reg_e)
}

export function calc_f3_post(reg_a: GPPhysical, reg_b: GPPhysical, reg_c: GPPhysical, reg_e: GPPhysical, reg_tb: GPPhysical) {
    leal(Mem { base: reg_e, index: reg_tb, scale: 1 }, reg_e)
    movl(reg_b, ebp)
    orl(reg_a, ebp)
    rorxl(imm(0x1b), reg_a, r12_l)
    rorxl(imm(2), reg_a, reg_tb)
    andl(reg_c, ebp)
    andl(reg_b, reg_a)
    orl(ebp, reg_a)
    addl(r12_l, reg_e)
}

export function calc_39() {
    calc_f3_pre(0x12c, esi)
    precalc_23(y8, 0x0, 0x80)
    calc_f3_post(edi, edx, ecx, esi, eax)
}

export function calc_40() {
    calc_f3_pre(0x140, ebx)
    precalc_16(y14, y13, y8, y7)
    calc_f3_post(esi, eax, edx, ebx, edi)
}

export function calc_41() {
    calc_f3_pre(0x144, ecx)
    precalc_17(y14, y12, y7)
    calc_f3_post(ebx, edi, eax, ecx, esi)
}

export function calc_42() {
    calc_f3_pre(0x148, edx)
    precalc_18(y7)
    calc_f3_post(ecx, esi, edi, edx, ebx)
}

export function calc_43() {
    calc_f3_pre(0x14c, eax)
    precalc_19(y7)
    calc_f3_post(edx, ebx, esi, eax, ecx)
}

export function calc_44() {
    calc_f3_pre(0x160, edi)
    precalc_20(y7)
    calc_f3_post(eax, ecx, ebx, edi, edx)
}

export function calc_45() {
    calc_f3_pre(0x164, esi)
    precalc_21(y7)
    calc_f3_post(edi, edx, ecx, esi, eax)
}

export function calc_46() {
    calc_f3_pre(0x168, ebx)
    calc_f3_post(esi, eax, edx, ebx, edi)
}

export function calc_47() {
    calc_f3_pre(0x16c, ecx)
    vpxor(y9, y0, y7)
    vpaddd(Mem { base: r8 }.offset(0x20), y7, y0)
    vmovdqu(y0, Mem { base: r14 }.offset(0xa0))
    calc_f3_post(ebx, edi, eax, ecx, esi)
}

export function calc_48() {
    calc_f3_pre(0x180, edx)
    precalc_16(y13, y12, y7, y5)
    calc_f3_post(ecx, esi, edi, edx, ebx)
}

export function calc_49() {
    calc_f3_pre(0x184, eax)
    precalc_17(y13, y8, y5)
    calc_f3_post(edx, ebx, esi, eax, ecx)
}

export function calc_50() {
    calc_f3_pre(0x188, edi)
    precalc_18(y5)
    calc_f3_post(eax, ecx, ebx, edi, edx)
}

export function calc_51() {
    calc_f3_pre(0x18c, esi)
    precalc_19(y5)
    calc_f3_post(edi, edx, ecx, esi, eax)
}

export function calc_52() {
    calc_f3_pre(0x1a0, ebx)
    precalc_20(y5)
    calc_f3_post(esi, eax, edx, ebx, edi)
}

export function calc_53() {
    calc_f3_pre(0x1a4, ecx)
    precalc_21(y5)
    calc_f3_post(ebx, edi, eax, ecx, esi)
}

export function calc_54() {
    calc_f3_pre(0x1a8, edx)
    calc_f3_post(ecx, esi, edi, edx, ebx)
}

export function calc_55() {
    calc_f3_pre(0x1ac, eax)
    precalc_23(y5, 0x20, 0xc0)
    calc_f3_post(edx, ebx, esi, eax, ecx)
}

export function calc_56() {
    calc_f3_pre(0x1c0, edi)
    precalc_16(y12, y8, y5, y3)
    calc_f3_post(eax, ecx, ebx, edi, edx)
}

export function calc_57() {
    calc_f3_pre(0x1c4, esi)
    precalc_17(y12, y7, y3)
    calc_f3_post(edi, edx, ecx, esi, eax)
}

export function calc_58() {
    calc_f3_pre(0x1c8, ebx)
    precalc_18(y3)
    calc_f3_post(esi, eax, edx, ebx, edi)
}

export function calc_59() {
    calc_f2_pre(0x1cc, ebx, esi, ecx)
    precalc_19(y3)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_60() {
    calc_f2_pre(0x1e0, ecx, ebx, edx)
    precalc_20(y3)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_61() {
    calc_f2_pre(0x1e4, edx, ecx, eax)
    precalc_21(y3)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_62() {
    calc_f2_pre(0x1e8, eax, edx, edi)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_63() {
    calc_f2_pre(0x1ec, edi, eax, esi)
    precalc_23(y3, 0x20, 0xe0)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_64() {
    calc_f2_pre(0x200, esi, edi, ebx)
    precalc_32(y5, y3)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_65() {
    calc_f2_pre(0x204, ebx, esi, ecx)
    precalc_33(y14, y15)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_66() {
    calc_f2_pre(0x208, ecx, ebx, edx)
    precalc_34(y8)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_67() {
    calc_f2_pre(0x20c, edx, ecx, eax)
    precalc_35(y15)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_68() {
    calc_f2_pre(0x220, eax, edx, edi)
    precalc_36(y15)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_69() {
    calc_f2_pre(0x224, edi, eax, esi)
    precalc_37(y15)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_70() {
    calc_f2_pre(0x228, esi, edi, ebx)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_71() {
    calc_f2_pre(0x22c, ebx, esi, ecx)
    precalc_39(y15, 0x20, 0x100)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_72() {
    calc_f2_pre(0x240, ecx, ebx, edx)
    precalc_32(y3, y15)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_73() {
    calc_f2_pre(0x244, edx, ecx, eax)
    precalc_33(y13, y14)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_74() {
    calc_f2_pre(0x248, eax, edx, edi)
    precalc_34(y7)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_75() {
    calc_f2_pre(0x24c, edi, eax, esi)
    precalc_35(y14)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_76() {
    calc_f2_pre(0x260, esi, edi, ebx)
    precalc_36(y14)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_77() {
    calc_f2_pre(0x264, ebx, esi, ecx)
    precalc_37(y14)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_78() {
    calc_f2_pre(0x268, ecx, ebx, edx)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_79() {
    addl(Mem { base: r15 }.offset(0x26c), eax)
    leal(Mem { base: ax, index: cx, scale: 1 }, eax)
    rorxl(imm(0x1b), edx, r12_l)
    precalc_39(y14, 0x20, 0x120)
    addl(r12_l, eax)
}

// Similar to CALC_0
export function calc_80() {
    movl(ecx, edx)
    rorxl(imm(2), ecx, ecx)
    andnl(esi, edx, ebp)
    andl(ebx, edx)
    xorl(ebp, edx)
    calc_f1_pre(0x10, eax, edx, ebx, edi)
    precalc_32(y15, y14)
    calc_f1_post(eax, ecx, edi)
}

export function calc_81() {
    calc_f1_pre(0x14, edi, eax, ecx, esi)
    precalc_33(y12, y13)
    calc_f1_post(edi, edx, esi)
}

export function calc_82() {
    calc_f1_pre(0x18, esi, edi, edx, ebx)
    precalc_34(y5)
    calc_f1_post(esi, eax, ebx)
}

export function calc_83() {
    calc_f1_pre(0x1c, ebx, esi, eax, ecx)
    precalc_35(y13)
    calc_f1_post(ebx, edi, ecx)
}

export function calc_84() {
    calc_f1_pre(0x30, ecx, ebx, edi, edx)
    precalc_36(y13)
    calc_f1_post(ecx, esi, edx)
}

export function calc_85() {
    calc_f1_pre(0x34, edx, ecx, esi, eax)
    precalc_37(y13)
    calc_f1_post(edx, ebx, eax)
}

export function calc_86() {
    calc_f1_pre(0x38, eax, edx, ebx, edi)
    calc_f1_post(eax, ecx, edi)
}

export function calc_87() {
    calc_f1_pre(0x3c, edi, eax, ecx, esi)
    precalc_39(y13, 0x40, 0x140)
    calc_f1_post(edi, edx, esi)
}

export function calc_88() {
    calc_f1_pre(0x50, esi, edi, edx, ebx)
    precalc_32(y14, y13)
    calc_f1_post(esi, eax, ebx)
}

export function calc_89() {
    calc_f1_pre(0x54, ebx, esi, eax, ecx)
    precalc_33(y8, y12)
    calc_f1_post(ebx, edi, ecx)
}

export function calc_90() {
    calc_f1_pre(0x58, ecx, ebx, edi, edx)
    precalc_34(y3)
    calc_f1_post(ecx, esi, edx)
}

export function calc_91() {
    calc_f1_pre(0x5c, edx, ecx, esi, eax)
    precalc_35(y12)
    calc_f1_post(edx, ebx, eax)
}

export function calc_92() {
    calc_f1_pre(0x70, eax, edx, ebx, edi)
    precalc_36(y12)
    calc_f1_post(eax, ecx, edi)
}

export function calc_93() {
    calc_f1_pre(0x74, edi, eax, ecx, esi)
    precalc_37(y12)
    calc_f1_post(edi, edx, esi)
}

export function calc_94() {
    calc_f1_pre(0x78, esi, edi, edx, ebx)
    calc_f1_post(esi, eax, ebx)
}

export function calc_95() {
    calc_f1_pre(0x7c, ebx, esi, eax, ecx)
    precalc_39(y12, 0x40, 0x160)
    calc_f1_post(ebx, edi, ecx)
}

export function calc_96() {
    calc_f1_pre(0x90, ecx, ebx, edi, edx)
    precalc_32(y13, y12)
    calc_f1_post(ecx, esi, edx)
}

export function calc_97() {
    calc_f1_pre(0x94, edx, ecx, esi, eax)
    precalc_33(y7, y8)
    calc_f1_post(edx, ebx, eax)
}

export function calc_98() {
    calc_f1_pre(0x98, eax, edx, ebx, edi)
    precalc_34(y15)
    calc_f1_post(eax, ecx, edi)
}

export function calc_99() {
    calc_f2_pre(0x9c, edi, eax, esi)
    precalc_35(y8)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_100() {
    calc_f2_pre(0xb0, esi, edi, ebx)
    precalc_36(y8)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_101() {
    calc_f2_pre(0xb4, ebx, esi, ecx)
    precalc_37(y8)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_102() {
    calc_f2_pre(0xb8, ecx, ebx, edx)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_103() {
    calc_f2_pre(0xbc, edx, ecx, eax)
    precalc_39(y8, 0x40, 0x180)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_104() {
    calc_f2_pre(0xd0, eax, edx, edi)
    precalc_32(y12, y8)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_105() {
    calc_f2_pre(0xd4, edi, eax, esi)
    precalc_33(y5, y7)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_106() {
    calc_f2_pre(0xd8, esi, edi, ebx)
    precalc_34(y14)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_107() {
    calc_f2_pre(0xdc, ebx, esi, ecx)
    precalc_35(y7)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_108() {
    calc_f2_pre(0xf0, ecx, ebx, edx)
    precalc_36(y7)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_109() {
    calc_f2_pre(0xf4, edx, ecx, eax)
    precalc_37(y7)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_110() {
    calc_f2_pre(0xf8, eax, edx, edi)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_111() {
    calc_f2_pre(0xfc, edi, eax, esi)
    precalc_39(y7, 0x40, 0x1a0)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_112() {
    calc_f2_pre(0x110, esi, edi, ebx)
    precalc_32(y8, y7)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_113() {
    calc_f2_pre(0x114, ebx, esi, ecx)
    precalc_33(y3, y5)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_114() {
    calc_f2_pre(0x118, ecx, ebx, edx)
    precalc_34(y13)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_115() {
    calc_f2_pre(0x11c, edx, ecx, eax)
    precalc_35(y5)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_116() {
    calc_f2_pre(0x130, eax, edx, edi)
    precalc_36(y5)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_117() {
    calc_f2_pre(0x134, edi, eax, esi)
    precalc_37(y5)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_118() {
    calc_f2_pre(0x138, esi, edi, ebx)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_119() {
    calc_f3_pre(0x13c, ecx)
    precalc_39(y5, 0x40, 0x1c0)
    calc_f3_post(ebx, edi, eax, ecx, esi)
}

export function calc_120() {
    calc_f3_pre(0x150, edx)
    precalc_32(y7, y5)
    calc_f3_post(ecx, esi, edi, edx, ebx)
}

export function calc_121() {
    calc_f3_pre(0x154, eax)
    precalc_33(y15, y3)
    calc_f3_post(edx, ebx, esi, eax, ecx)
}

export function calc_122() {
    calc_f3_pre(0x158, edi)
    precalc_34(y12)
    calc_f3_post(eax, ecx, ebx, edi, edx)
}

export function calc_123() {
    calc_f3_pre(0x15c, esi)
    precalc_35(y3)
    calc_f3_post(edi, edx, ecx, esi, eax)
}

export function calc_124() {
    calc_f3_pre(0x170, ebx)
    precalc_36(y3)
    calc_f3_post(esi, eax, edx, ebx, edi)
}

export function calc_125() {
    calc_f3_pre(0x174, ecx)
    precalc_37(y3)
    calc_f3_post(ebx, edi, eax, ecx, esi)
}

export function calc_126() {
    calc_f3_pre(0x178, edx)
    calc_f3_post(ecx, esi, edi, edx, ebx)
}

export function calc_127() {
    calc_f3_pre(0x17c, eax)
    precalc_39(y3, 0x60, 0x1e0)
    calc_f3_post(edx, ebx, esi, eax, ecx)
}

export function calc_128() {
    calc_f3_pre(0x190, edi)
    precalc_32(y5, y3)
    calc_f3_post(eax, ecx, ebx, edi, edx)
}

export function calc_129() {
    calc_f3_pre(0x194, esi)
    precalc_33(y14, y15)
    calc_f3_post(edi, edx, ecx, esi, eax)
}

export function calc_130() {
    calc_f3_pre(0x198, ebx)
    precalc_34(y8)
    calc_f3_post(esi, eax, edx, ebx, edi)
}

export function calc_131() {
    calc_f3_pre(0x19c, ecx)
    precalc_35(y15)
    calc_f3_post(ebx, edi, eax, ecx, esi)
}

export function calc_132() {
    calc_f3_pre(0x1b0, edx)
    precalc_36(y15)
    calc_f3_post(ecx, esi, edi, edx, ebx)
}

export function calc_133() {
    calc_f3_pre(0x1b4, eax)
    precalc_37(y15)
    calc_f3_post(edx, ebx, esi, eax, ecx)
}

export function calc_134() {
    calc_f3_pre(0x1b8, edi)
    calc_f3_post(eax, ecx, ebx, edi, edx)
}

export function calc_135() {
    calc_f3_pre(0x1bc, esi)
    precalc_39(y15, 0x60, 0x200)
    calc_f3_post(edi, edx, ecx, esi, eax)
}

export function calc_136() {
    calc_f3_pre(0x1d0, ebx)
    precalc_32(y3, y15)
    calc_f3_post(esi, eax, edx, ebx, edi)
}

export function calc_137() {
    calc_f3_pre(0x1d4, ecx)
    precalc_33(y13, y14)
    calc_f3_post(ebx, edi, eax, ecx, esi)
}

export function calc_138() {
    calc_f3_pre(0x1d8, edx)
    precalc_34(y7)
    calc_f3_post(ecx, esi, edi, edx, ebx)
}

export function calc_139() {
    calc_f2_pre(0x1dc, edx, ecx, eax)
    precalc_35(y14)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_140() {
    calc_f2_pre(0x1f0, eax, edx, edi)
    precalc_36(y14)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_141() {
    calc_f2_pre(0x1f4, edi, eax, esi)
    precalc_37(y14)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_142() {
    calc_f2_pre(0x1f8, esi, edi, ebx)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_143() {
    calc_f2_pre(0x1fc, ebx, esi, ecx)
    precalc_39(y14, 0x60, 0x220)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_144() {
    calc_f2_pre(0x210, ecx, ebx, edx)
    precalc_32(y15, y14)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_145() {
    calc_f2_pre(0x214, edx, ecx, eax)
    precalc_33(y12, y13)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_146() {
    calc_f2_pre(0x218, eax, edx, edi)
    precalc_34(y5)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_147() {
    calc_f2_pre(0x21c, edi, eax, esi)
    precalc_35(y13)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_148() {
    calc_f2_pre(0x230, esi, edi, ebx)
    precalc_36(y13)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_149() {
    calc_f2_pre(0x234, ebx, esi, ecx)
    precalc_37(y13)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_150() {
    calc_f2_pre(0x238, ecx, ebx, edx)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_151() {
    calc_f2_pre(0x23c, edx, ecx, eax)
    precalc_39(y13, 0x60, 0x240)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_152() {
    calc_f2_pre(0x250, eax, edx, edi)
    precalc_32(y14, y13)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_153() {
    calc_f2_pre(0x254, edi, eax, esi)
    precalc_33(y8, y12)
    calc_f2_post(edi, edx, ecx, esi)
}

export function calc_154() {
    calc_f2_pre(0x258, esi, edi, ebx)
    precalc_34(y3)
    calc_f2_post(esi, eax, edx, ebx)
}

export function calc_155() {
    calc_f2_pre(0x25c, ebx, esi, ecx)
    precalc_35(y12)
    calc_f2_post(ebx, edi, eax, ecx)
}

export function calc_156() {
    calc_f2_pre(0x270, ecx, ebx, edx)
    precalc_36(y12)
    calc_f2_post(ecx, esi, edi, edx)
}

export function calc_157() {
    calc_f2_pre(0x274, edx, ecx, eax)
    precalc_37(y12)
    calc_f2_post(edx, ebx, esi, eax)
}

export function calc_158() {
    calc_f2_pre(0x278, eax, edx, edi)
    calc_f2_post(eax, ecx, ebx, edi)
}

export function calc_159() {
    addl(Mem { base: r15 }.offset(0x27c), esi)
    leal(Mem { base: si, index: ax, scale: 1 }, esi)
    rorxl(imm(0x1b), edi, r12_l)
    precalc_39(y12, 0x60, 0x260)
    addl(r12_l, esi)
}

export function calc() {
    movl(Mem { base: r9 }, ecx)
    movl(Mem { base: r9 }.offset(4), esi)
    movl(Mem { base: r9 }.offset(8), edi)
    movl(Mem { base: r9 }.offset(12), eax)
    movl(Mem { base: r9 }.offset(16), edx)
    movq(rsp, r14)
    leaq(Mem { base: sp }.offset(2 * 4 * 80 + 32), r15)
    precalc()
    xchgq(r15, r14)
    loop_avx2()
    begin()
}

// this loops is unrolled
function loop_avx2() {
    label("loop")
    cmpq(r10, r8)
    jne(label_ref("begin"))
    vzeroupper()
    ret()
}

function begin() {
    label("begin")
    calc_0()
    calc_1()
    calc_2()
    calc_3()
    calc_4()
    calc_5()
    calc_6()
    calc_7()
    calc_8()
    calc_9()
    calc_10()
    calc_11()
    calc_12()
    calc_13()
    calc_14()
    calc_15()
    calc_16()
    calc_17()
    calc_18()
    calc_19()
    calc_20()
    calc_21()
    calc_22()
    calc_23()
    calc_24()
    calc_25()
    calc_26()
    calc_27()
    calc_28()
    calc_29()
    calc_30()
    calc_31()
    calc_32()
    calc_33()
    calc_34()
    calc_35()
    calc_36()
    calc_37()
    calc_38()
    calc_39()
    calc_40()
    calc_41()
    calc_42()
    calc_43()
    calc_44()
    calc_45()
    calc_46()
    calc_47()
    calc_48()
    calc_49()
    calc_50()
    calc_51()
    calc_52()
    calc_53()
    calc_54()
    calc_55()
    calc_56()
    calc_57()
    calc_58()
    calc_59()
    addq(imm(128), r10)
    cmpq(r10, r11)
    cmovqcc(r8, r10)
    calc_60()
    calc_61()
    calc_62()
    calc_63()
    calc_64()
    calc_65()
    calc_66()
    calc_67()
    calc_68()
    calc_69()
    calc_70()
    calc_71()
    calc_72()
    calc_73()
    calc_74()
    calc_75()
    calc_76()
    calc_77()
    calc_78()
    calc_79()
    update_hash(eax, edx, ebx, esi, edi)
    cmpq(r10, r8)
    je(label_ref("loop"))
    movl(edx, ecx)
    calc_80()
    calc_81()
    calc_82()
    calc_83()
    calc_84()
    calc_85()
    calc_86()
    calc_87()
    calc_88()
    calc_89()
    calc_90()
    calc_91()
    calc_92()
    calc_93()
    calc_94()
    calc_95()
    calc_96()
    calc_97()
    calc_98()
    calc_99()
    calc_100()
    calc_101()
    calc_102()
    calc_103()
    calc_104()
    calc_105()
    calc_106()
    calc_107()
    calc_108()
    calc_109()
    calc_110()
    calc_111()
    calc_112()
    calc_113()
    calc_114()
    calc_115()
    calc_116()
    calc_117()
    calc_118()
    calc_119()
    calc_120()
    calc_121()
    calc_122()
    calc_123()
    calc_124()
    calc_125()
    calc_126()
    calc_127()
    calc_128()
    calc_129()
    calc_130()
    calc_131()
    calc_132()
    calc_133()
    calc_134()
    calc_135()
    calc_136()
    calc_137()
    calc_138()
    calc_139()
    addq(imm(128), r13)
    cmpq(r13, r11)
    cmovqcc(r8, r10)
    calc_140()
    calc_141()
    calc_142()
    calc_143()
    calc_144()
    calc_145()
    calc_146()
    calc_147()
    calc_148()
    calc_149()
    calc_150()
    calc_151()
    calc_152()
    calc_153()
    calc_154()
    calc_155()
    calc_156()
    calc_157()
    calc_158()
    calc_159()
    update_hash(esi, edi, edx, ecx, ebx)
    movl(esi, r12_l)
    movl(edi, esi)
    movl(edx, edi)
    movl(ebx, edx)
    movl(ecx, eax)
    movl(r12_l, ecx)
    xchgq(r15, r14)
    jmp(label_ref("loop"))
}

function block_avx2() {
    implement("blockAVX2")
    alloc_local(1408)
    load(param("dig"), rdi)
    load(param("p").base(), rsi)
    load(param("p").len(), rdx)
    shrq(imm(6), rdx)
    shlq(imm(6), rdx)
    let k_xmm_ar = k_xmm_ar_data()
    leaq(k_xmm_ar, r8)
    movq(rdi, r9)
    movq(rsi, r10)
    leaq(Mem { base: si }.offset(64), r13)
    addq(rsi, rdx)
    addq(imm(64), rdx)
    movq(rdx, r11)
    cmpq(r13, r11)
    cmovqcc(r8, r13)
    let bswap_shufb_ctl = bswap_shufb_ctl_data()
    vmovdqu(bswap_shufb_ctl, y10)
    calc()
}

// Pointers for memoizing Data section symbols
export let mutable k_xmm_ar_ptr: &Mem

export let mutable bswap_shufb_ctl_ptr: &Mem

let k: [uint32] = [0x5A827999, 0x6ED9EBA1, 0x8F1BBCDC, 0xCA62C1D6]

export function k_xmm_ar_data() -> Mem {
    if k_xmm_ar_ptr != nil {
        return *k_xmm_ar_ptr
    }
    let mutable k_xmm_ar = globl("K_XMM_AR", rodata)
    k_xmm_ar_ptr = &k_xmm_ar
    let mutable offset_idx = 0
    for v in k {
        data((offset_idx + 0) * 4, u32(v))
        data((offset_idx + 1) * 4, u32(v))
        data((offset_idx + 2) * 4, u32(v))
        data((offset_idx + 3) * 4, u32(v))
        data((offset_idx + 4) * 4, u32(v))
        data((offset_idx + 5) * 4, u32(v))
        data((offset_idx + 6) * 4, u32(v))
        data((offset_idx + 7) * 4, u32(v))
        offset_idx += 8
    }
    return k_xmm_ar
}

export let bswap_shufb_ctl_constants = ([uint32; 8]) { 0x00010203, 0x04050607, 0x08090a0b, 0x0c0d0e0f, 0x00010203, 0x04050607, 0x08090a0b, 0x0c0d0e0f }

export function bswap_shufb_ctl_data() -> Mem {
    if bswap_shufb_ctl_ptr != nil {
        return *bswap_shufb_ctl_ptr
    }
    let mutable bswap_shufb_ctl = globl("BSWAP_SHUFB_CTL", rodata)
    bswap_shufb_ctl_ptr = &bswap_shufb_ctl
    for (i, v) in bswap_shufb_ctl_constants {
        data(i * 4, u32(v))
    }
    return bswap_shufb_ctl
}
