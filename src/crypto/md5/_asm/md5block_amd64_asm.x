// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Original source:
//	http://www.zorinaq.com/papers/md5-amd64.html
//	http://www.zorinaq.com/papers/md5-amd64.tar.bz2
//
// Translated from Perl generating GNU assembly into
// #defines generating 6a assembly by the Go Authors.

// Translated from go1.27.5 src/crypto/md5/_asm/md5block_amd64_asm.go
module main

import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

function main() {
    package("crypto/md5")
    constraint_expr("!purego")
    block()
    generate()
}

// MD5 optimized for AMD64.
// Author: Marc Bevand <bevand_m (at) epita.fr>
// Licence: I hereby disclaim the copyright on this code and place it
// in the public domain.
function block() {
    implement("block")
    attributes(nosplit)
    alloc_local(8)
    load(param("dig"), rbp)
    load(param("p").base(), rsi)
    load(param("p").len(), rdx)
    shrq(imm(6), rdx)
    shlq(imm(6), rdx)
    leaq(Mem { base: si, index: dx, scale: 1 }, rdi)
    movl(Mem { base: bp }.offset(0 * 4), eax)
    movl(Mem { base: bp }.offset(1 * 4), ebx)
    movl(Mem { base: bp }.offset(2 * 4), ecx)
    movl(Mem { base: bp }.offset(3 * 4), edx)
    movl(imm(0xffffffff), r11_l)
    cmpq(rsi, rdi)
    jeq(label_ref("end"))
    loop_count()
    end()
}

function loop_count() {
    label("loop")
    movl(eax, r12_l)
    movl(ebx, r13_l)
    movl(ecx, r14_l)
    movl(edx, r15_l)
    movl(Mem { base: si }.offset(0 * 4), r8_l)
    movl(edx, r9_l)
    round1(eax, ebx, ecx, edx, 1, 0xd76aa478, 7)
    round1(edx, eax, ebx, ecx, 2, 0xe8c7b756, 12)
    round1(ecx, edx, eax, ebx, 3, 0x242070db, 17)
    round1(ebx, ecx, edx, eax, 4, 0xc1bdceee, 22)
    round1(eax, ebx, ecx, edx, 5, 0xf57c0faf, 7)
    round1(edx, eax, ebx, ecx, 6, 0x4787c62a, 12)
    round1(ecx, edx, eax, ebx, 7, 0xa8304613, 17)
    round1(ebx, ecx, edx, eax, 8, 0xfd469501, 22)
    round1(eax, ebx, ecx, edx, 9, 0x698098d8, 7)
    round1(edx, eax, ebx, ecx, 10, 0x8b44f7af, 12)
    round1(ecx, edx, eax, ebx, 11, 0xffff5bb1, 17)
    round1(ebx, ecx, edx, eax, 12, 0x895cd7be, 22)
    round1(eax, ebx, ecx, edx, 13, 0x6b901122, 7)
    round1(edx, eax, ebx, ecx, 14, 0xfd987193, 12)
    round1(ecx, edx, eax, ebx, 15, 0xa679438e, 17)
    round1(ebx, ecx, edx, eax, 1, 0x49b40821, 22)
    movl(edx, r9_l)
    movl(edx, r10_l)
    round2(eax, ebx, ecx, edx, 6, 0xf61e2562, 5)
    round2(edx, eax, ebx, ecx, 11, 0xc040b340, 9)
    round2(ecx, edx, eax, ebx, 0, 0x265e5a51, 14)
    round2(ebx, ecx, edx, eax, 5, 0xe9b6c7aa, 20)
    round2(eax, ebx, ecx, edx, 10, 0xd62f105d, 5)
    round2(edx, eax, ebx, ecx, 15, 0x2441453, 9)
    round2(ecx, edx, eax, ebx, 4, 0xd8a1e681, 14)
    round2(ebx, ecx, edx, eax, 9, 0xe7d3fbc8, 20)
    round2(eax, ebx, ecx, edx, 14, 0x21e1cde6, 5)
    round2(edx, eax, ebx, ecx, 3, 0xc33707d6, 9)
    round2(ecx, edx, eax, ebx, 8, 0xf4d50d87, 14)
    round2(ebx, ecx, edx, eax, 13, 0x455a14ed, 20)
    round2(eax, ebx, ecx, edx, 2, 0xa9e3e905, 5)
    round2(edx, eax, ebx, ecx, 7, 0xfcefa3f8, 9)
    round2(ecx, edx, eax, ebx, 12, 0x676f02d9, 14)
    round2(ebx, ecx, edx, eax, 5, 0x8d2a4c8a, 20)
    movl(ecx, r9_l)
    round3_first(eax, ebx, ecx, edx, 8, 0xfffa3942, 4)
    round3(edx, eax, ebx, ecx, 11, 0x8771f681, 11)
    round3(ecx, edx, eax, ebx, 14, 0x6d9d6122, 16)
    round3(ebx, ecx, edx, eax, 1, 0xfde5380c, 23)
    round3(eax, ebx, ecx, edx, 4, 0xa4beea44, 4)
    round3(edx, eax, ebx, ecx, 7, 0x4bdecfa9, 11)
    round3(ecx, edx, eax, ebx, 10, 0xf6bb4b60, 16)
    round3(ebx, ecx, edx, eax, 13, 0xbebfbc70, 23)
    round3(eax, ebx, ecx, edx, 0, 0x289b7ec6, 4)
    round3(edx, eax, ebx, ecx, 3, 0xeaa127fa, 11)
    round3(ecx, edx, eax, ebx, 6, 0xd4ef3085, 16)
    round3(ebx, ecx, edx, eax, 9, 0x4881d05, 23)
    round3(eax, ebx, ecx, edx, 12, 0xd9d4d039, 4)
    round3(edx, eax, ebx, ecx, 15, 0xe6db99e5, 11)
    round3(ecx, edx, eax, ebx, 2, 0x1fa27cf8, 16)
    round3(ebx, ecx, edx, eax, 0, 0xc4ac5665, 23)
    movl(r11_l, r9_l)
    xorl(edx, r9_l)
    round4(eax, ebx, ecx, edx, 7, 0xf4292244, 6)
    round4(edx, eax, ebx, ecx, 14, 0x432aff97, 10)
    round4(ecx, edx, eax, ebx, 5, 0xab9423a7, 15)
    round4(ebx, ecx, edx, eax, 12, 0xfc93a039, 21)
    round4(eax, ebx, ecx, edx, 3, 0x655b59c3, 6)
    round4(edx, eax, ebx, ecx, 10, 0x8f0ccc92, 10)
    round4(ecx, edx, eax, ebx, 1, 0xffeff47d, 15)
    round4(ebx, ecx, edx, eax, 8, 0x85845dd1, 21)
    round4(eax, ebx, ecx, edx, 15, 0x6fa87e4f, 6)
    round4(edx, eax, ebx, ecx, 6, 0xfe2ce6e0, 10)
    round4(ecx, edx, eax, ebx, 13, 0xa3014314, 15)
    round4(ebx, ecx, edx, eax, 4, 0x4e0811a1, 21)
    round4(eax, ebx, ecx, edx, 11, 0xf7537e82, 6)
    round4(edx, eax, ebx, ecx, 2, 0xbd3af235, 10)
    round4(ecx, edx, eax, ebx, 9, 0x2ad7d2bb, 15)
    round4(ebx, ecx, edx, eax, 0, 0xeb86d391, 21)
    addl(r12_l, eax)
    addl(r13_l, ebx)
    addl(r14_l, ecx)
    addl(r15_l, edx)
    addq(imm(64), rsi)
    cmpq(rsi, rdi)
    jb(label_ref("loop"))
}

function end() {
    label("end")
    movl(eax, Mem { base: bp }.offset(0 * 4))
    movl(ebx, Mem { base: bp }.offset(1 * 4))
    movl(ecx, Mem { base: bp }.offset(2 * 4))
    movl(edx, Mem { base: bp }.offset(3 * 4))
    ret()
}

export function round1(a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, index: integer, konst: uint64, shift: uint64) {
    xorl(c, r9_l)
    addl(imm(konst), a)
    addl(r8_l, a)
    andl(b, r9_l)
    xorl(d, r9_l)
    movl(Mem { base: si }.offset(index * 4), r8_l)
    addl(r9_l, a)
    roll(imm(shift), a)
    movl(c, r9_l)
    addl(b, a)
}

// Uses https://github.com/animetosho/md5-optimisation#dependency-shortcut-in-g-function
export function round2(a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, index: integer, konst: uint64, shift: uint64) {
    xorl(r11_l, r9_l)
    addl(imm(konst), a)
    addl(r8_l, a)
    andl(b, r10_l)
    andl(c, r9_l)
    movl(Mem { base: si }.offset(index * 4), r8_l)
    addl(r9_l, a)
    addl(r10_l, a)
    movl(c, r9_l)
    movl(c, r10_l)
    roll(imm(shift), a)
    addl(b, a)
}

// Uses https://github.com/animetosho/md5-optimisation#h-function-re-use
export function round3_first(a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, index: integer, konst: uint64, shift: uint64) {
    movl(d, r9_l)
    xorl(c, r9_l)
    xorl(b, r9_l)
    addl(imm(konst), a)
    addl(r8_l, a)
    movl(Mem { base: si }.offset(index * 4), r8_l)
    addl(r9_l, a)
    roll(imm(shift), a)
    addl(b, a)
}

export function round3(a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, index: integer, konst: uint64, shift: uint64) {
    xorl(a, r9_l)
    xorl(b, r9_l)
    addl(imm(konst), a)
    addl(r8_l, a)
    movl(Mem { base: si }.offset(index * 4), r8_l)
    addl(r9_l, a)
    roll(imm(shift), a)
    addl(b, a)
}

export function round4(a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, index: integer, konst: uint64, shift: uint64) {
    addl(imm(konst), a)
    addl(r8_l, a)
    orl(b, r9_l)
    xorl(c, r9_l)
    addl(r9_l, a)
    movl(Mem { base: si }.offset(index * 4), r8_l)
    movl(imm(0xffffffff), r9_l)
    roll(imm(shift), a)
    xorl(c, r9_l)
    addl(b, a)
}
