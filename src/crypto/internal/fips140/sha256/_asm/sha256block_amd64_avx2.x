// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/sha256/_asm/sha256block_amd64_avx2.go
module main

import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

function block_avx2() {
    implement("blockAVX2")
    alloc_local(536)
    load(param("dig"), ctx)
    load(param("p").base(), inp)
    load(param("p").len(), num_bytes)
    leaq(Mem { base: inp, index: num_bytes, scale: 1, disp: -64 }, num_bytes)
    movq(num_bytes, Mem { base: sp }.offset(inp_end))
    cmpq(num_bytes, inp)
    je(label_ref("avx2_only_one_block"))
    comment("Load initial digest")
    let ctx_1 = Mem { base: ctx }
    movl(ctx_1.offset(0), a)
    movl(ctx_1.offset(4), b)
    movl(ctx_1.offset(8), c)
    movl(ctx_1.offset(12), d)
    movl(ctx_1.offset(16), e)
    movl(ctx_1.offset(20), f)
    movl(ctx_1.offset(24), g)
    movl(ctx_1.offset(28), h)
    avx2_loop0()
    avx2_last_block_enter()
    avx2_loop1()
    avx2_loop2()
    avx2_loop3()
    avx2_do_last_block()
    avx2_only_one_block()
    done_hash()
}

function avx2_loop0() {
    label("avx2_loop0")
    comment("at each iteration works with one block (512 bit)")
    vmovdqu(Mem { base: inp }.offset(0 * 32), xtmp0)
    vmovdqu(Mem { base: inp }.offset(1 * 32), xtmp1)
    vmovdqu(Mem { base: inp }.offset(2 * 32), xtmp2)
    vmovdqu(Mem { base: inp }.offset(3 * 32), xtmp3)
    let flip_mask = flip_mask_data()
    vmovdqu(flip_mask, byte_flip_mask)
    comment("Apply Byte Flip Mask: LE -> BE")
    vpshufb(byte_flip_mask, xtmp0, xtmp0)
    vpshufb(byte_flip_mask, xtmp1, xtmp1)
    vpshufb(byte_flip_mask, xtmp2, xtmp2)
    vpshufb(byte_flip_mask, xtmp3, xtmp3)
    comment("Transpose data into high/low parts")
    vperm2_i128(imm(0x20), xtmp2, xtmp0, xdword0)
    vperm2_i128(imm(0x31), xtmp2, xtmp0, xdword1)
    vperm2_i128(imm(0x20), xtmp3, xtmp1, xdword2)
    vperm2_i128(imm(0x31), xtmp3, xtmp1, xdword3)
    let k256 = k256_data()
    leaq(k256, tbl)
}

function avx2_last_block_enter() {
    label("avx2_last_block_enter")
    addq(imm(64), inp)
    movq(inp, Mem { base: sp }.offset(inp_inner))
    xorq(srnd, srnd)
}

// for w0 - w47
function avx2_loop1() {
    label("avx2_loop1")
    comment("Do 4 rounds and scheduling")
    vpaddd(Mem { base: tbl, scale: 1, index: srnd }.offset(0 * 32), xdword0, xfer)
    vmovdqu(xfer, Mem { base: sp, scale: 1, index: srnd }.offset(xfer_inner + 0 * 32))
    round_and_sched_n0(xfer_inner + 0 * 32, a, b, c, d, e, f, g, h, xdword0, xdword1, xdword2, xdword3)
    round_and_sched_n1(xfer_inner + 0 * 32, h, a, b, c, d, e, f, g, xdword0, xdword1, xdword2, xdword3)
    round_and_sched_n2(xfer_inner + 0 * 32, g, h, a, b, c, d, e, f, xdword0, xdword1, xdword2, xdword3)
    round_and_sched_n3(xfer_inner + 0 * 32, f, g, h, a, b, c, d, e, xdword0, xdword1, xdword2, xdword3)
    comment("Do 4 rounds and scheduling")
    vpaddd(Mem { base: tbl, scale: 1, index: srnd }.offset(1 * 32), xdword1, xfer)
    vmovdqu(xfer, Mem { base: sp, scale: 1, index: srnd }.offset(xfer_inner + 1 * 32))
    round_and_sched_n0(xfer_inner + 1 * 32, e, f, g, h, a, b, c, d, xdword1, xdword2, xdword3, xdword0)
    round_and_sched_n1(xfer_inner + 1 * 32, d, e, f, g, h, a, b, c, xdword1, xdword2, xdword3, xdword0)
    round_and_sched_n2(xfer_inner + 1 * 32, c, d, e, f, g, h, a, b, xdword1, xdword2, xdword3, xdword0)
    round_and_sched_n3(xfer_inner + 1 * 32, b, c, d, e, f, g, h, a, xdword1, xdword2, xdword3, xdword0)
    comment("Do 4 rounds and scheduling")
    vpaddd(Mem { base: tbl, scale: 1, index: srnd }.offset(2 * 32), xdword2, xfer)
    vmovdqu(xfer, Mem { base: sp, scale: 1, index: srnd }.offset(xfer_inner + 2 * 32))
    round_and_sched_n0(xfer_inner + 2 * 32, a, b, c, d, e, f, g, h, xdword2, xdword3, xdword0, xdword1)
    round_and_sched_n1(xfer_inner + 2 * 32, h, a, b, c, d, e, f, g, xdword2, xdword3, xdword0, xdword1)
    round_and_sched_n2(xfer_inner + 2 * 32, g, h, a, b, c, d, e, f, xdword2, xdword3, xdword0, xdword1)
    round_and_sched_n3(xfer_inner + 2 * 32, f, g, h, a, b, c, d, e, xdword2, xdword3, xdword0, xdword1)
    comment("Do 4 rounds and scheduling")
    vpaddd(Mem { base: tbl, scale: 1, index: srnd }.offset(3 * 32), xdword3, xfer)
    vmovdqu(xfer, Mem { base: sp, scale: 1, index: srnd }.offset(xfer_inner + 3 * 32))
    round_and_sched_n0(xfer_inner + 3 * 32, e, f, g, h, a, b, c, d, xdword3, xdword0, xdword1, xdword2)
    round_and_sched_n1(xfer_inner + 3 * 32, d, e, f, g, h, a, b, c, xdword3, xdword0, xdword1, xdword2)
    round_and_sched_n2(xfer_inner + 3 * 32, c, d, e, f, g, h, a, b, xdword3, xdword0, xdword1, xdword2)
    round_and_sched_n3(xfer_inner + 3 * 32, b, c, d, e, f, g, h, a, xdword3, xdword0, xdword1, xdword2)
    addq(imm(4 * 32), srnd)
    cmpq(srnd, u32(3 * 4 * 32))
    jb(label_ref("avx2_loop1"))
}

// w48 - w63 processed with no scheduling (last 16 rounds)
function avx2_loop2() {
    label("avx2_loop2")
    vpaddd(Mem { base: tbl, scale: 1, index: srnd }.offset(0 * 32), xdword0, xfer)
    vmovdqu(xfer, Mem { base: sp, scale: 1, index: srnd }.offset(xfer_inner + 0 * 32))
    do_round_n0(xfer_inner + 0 * 32, a, b, c, d, e, f, g, h, h)
    do_round_n1(xfer_inner + 0 * 32, h, a, b, c, d, e, f, g, h)
    do_round_n2(xfer_inner + 0 * 32, g, h, a, b, c, d, e, f, g)
    do_round_n3(xfer_inner + 0 * 32, f, g, h, a, b, c, d, e, f)
    vpaddd(Mem { base: tbl, scale: 1, index: srnd }.offset(1 * 32), xdword1, xfer)
    vmovdqu(xfer, Mem { base: sp, scale: 1, index: srnd }.offset(xfer_inner + 1 * 32))
    do_round_n0(xfer_inner + 1 * 32, e, f, g, h, a, b, c, d, e)
    do_round_n1(xfer_inner + 1 * 32, d, e, f, g, h, a, b, c, d)
    do_round_n2(xfer_inner + 1 * 32, c, d, e, f, g, h, a, b, c)
    do_round_n3(xfer_inner + 1 * 32, b, c, d, e, f, g, h, a, b)
    addq(imm(2 * 32), srnd)
    vmovdqu(xdword2, xdword0)
    vmovdqu(xdword3, xdword1)
    cmpq(srnd, u32(4 * 4 * 32))
    jb(label_ref("avx2_loop2"))
    load(param("dig"), ctx)
    movq(Mem { base: sp }.offset(inp_inner), inp)
    let registers: [GPPhysical] = [a, b, c, d, e, f, g, h]
    for (i, reg) in registers {
        addm(Mem { base: ctx }.offset(i * 4), reg)
    }
    cmpq(Mem { base: sp }.offset(inp_end), inp)
    jb(label_ref("done_hash"))
    xorq(srnd, srnd)
}

// Do second block using previously scheduled results
function avx2_loop3() {
    label("avx2_loop3")
    do_round_n0(xfer_inner + 0 * 32 + 16, a, b, c, d, e, f, g, h, a)
    do_round_n1(xfer_inner + 0 * 32 + 16, h, a, b, c, d, e, f, g, h)
    do_round_n2(xfer_inner + 0 * 32 + 16, g, h, a, b, c, d, e, f, g)
    do_round_n3(xfer_inner + 0 * 32 + 16, f, g, h, a, b, c, d, e, f)
    do_round_n0(xfer_inner + 1 * 32 + 16, e, f, g, h, a, b, c, d, e)
    do_round_n1(xfer_inner + 1 * 32 + 16, d, e, f, g, h, a, b, c, d)
    do_round_n2(xfer_inner + 1 * 32 + 16, c, d, e, f, g, h, a, b, c)
    do_round_n3(xfer_inner + 1 * 32 + 16, b, c, d, e, f, g, h, a, b)
    addq(imm(2 * 32), srnd)
    cmpq(srnd, u32(4 * 4 * 32))
    jb(label_ref("avx2_loop3"))
    load(param("dig"), ctx)
    movq(Mem { base: sp }.offset(inp_inner), inp)
    addq(imm(64), inp)
    let registers: [GPPhysical] = [a, b, c, d, e, f, g, h]
    for (i, reg) in registers {
        addm(Mem { base: ctx }.offset(i * 4), reg)
    }
    cmpq(Mem { base: sp }.offset(inp_end), inp)
    ja(label_ref("avx2_loop0"))
    jb(label_ref("done_hash"))
}

function avx2_do_last_block() {
    label("avx2_do_last_block")
    vmovdqu(Mem { base: inp }.offset(0), xword0)
    vmovdqu(Mem { base: inp }.offset(16), xword1)
    vmovdqu(Mem { base: inp }.offset(32), xword2)
    vmovdqu(Mem { base: inp }.offset(48), xword3)
    let flip_mask = flip_mask_data()
    vmovdqu(flip_mask, byte_flip_mask)
    vpshufb(x_byte_flip_mask, xword0, xword0)
    vpshufb(x_byte_flip_mask, xword1, xword1)
    vpshufb(x_byte_flip_mask, xword2, xword2)
    vpshufb(x_byte_flip_mask, xword3, xword3)
    let k256 = k256_data()
    leaq(k256, tbl)
    jmp(label_ref("avx2_last_block_enter"))
}

// Load initial digest
function avx2_only_one_block() {
    label("avx2_only_one_block")
    let registers: [GPPhysical] = [a, b, c, d, e, f, g, h]
    for (i, reg) in registers {
        movl(Mem { base: ctx }.offset(i * 4), reg)
    }
    jmp(label_ref("avx2_do_last_block"))
}

function done_hash() {
    label("done_hash")
    vzeroupper()
    ret()
}

// addm (mem), reg
// - Add reg to mem using reg-mem add and store
function addm(p1: Mem, p2: GPPhysical) {
    addl(p2, p1)
    movl(p1, p2)
}

export let xdword0: VecPhysical = y4

export let xdword1 = y5

export let xdword2 = y6

export let xdword3 = y7

export let xword0 = x4

export let xword1 = x5

export let xword2 = x6

export let xword3 = x7

export let xtmp0 = y0

export let xtmp1 = y1

export let xtmp2 = y2

export let xtmp3 = y3

export let xtmp4 = y8

export let xtmp5 = y11

export let xfer = y9

export let byte_flip_mask = y13

export let x_byte_flip_mask = x13

export let num_bytes: GPPhysical = rdx

export let inp = rdi

export let ctx = rsi

let a = eax

let b = ebx

let c = ecx

let d = r8_l

let e = edx

let f = r9_l

let g = r10_l

let h = r11_l

let old_h = r11_l

export let tbl = rbp

export let srnd = rsi

export let t1 = r12_l

let y0 = r13_l

let y1 = r14_l

let y2 = r15_l

let y3 = edi

// Offsets
export let xfer_size = 2 * 64 * 4

export let inp_end_size = 8

export let inp_size = 8

let xfer_inner = 0

let inp_end = xfer_inner + xfer_size

let inp_inner = inp_end + inp_end_size

export let stack_size = inp_inner + inp_size

function round_and_sched_n0(disp: integer, a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, e: GPPhysical, f: GPPhysical, g: GPPhysical, h: GPPhysical, xdword0: VecPhysical, xdword1: VecPhysical, xdword2: VecPhysical, xdword3: VecPhysical) {
    movl(a, y3)
    rorxl(imm(25), e, y0)
    rorxl(imm(11), e, y1)
    addl(Mem { base: sp, disp: disp + 0 * 4, scale: 1, index: srnd }, h)
    orl(c, y3)
    vpalignr(imm(4), xdword2, xdword3, xtmp0)
    movl(f, y2)
    rorxl(imm(13), a, t1)
    xorl(y1, y0)
    xorl(g, y2)
    vpaddd(xdword0, xtmp0, xtmp0)
    rorxl(imm(6), e, y1)
    andl(e, y2)
    xorl(y1, y0)
    rorxl(imm(22), a, y1)
    addl(h, d)
    andl(b, y3)
    vpalignr(imm(4), xdword0, xdword1, xtmp1)
    xorl(t1, y1)
    rorxl(imm(2), a, t1)
    xorl(g, y2)
    vpsrld(imm(7), xtmp1, xtmp2)
    xorl(t1, y1)
    movl(a, t1)
    andl(c, t1)
    addl(y0, y2)
    vpslld(imm(32 - 7), xtmp1, xtmp3)
    orl(t1, y3)
    addl(y1, h)
    addl(y2, d)
    vpor(xtmp2, xtmp3, xtmp3)
    vpsrld(imm(18), xtmp1, xtmp2)
    addl(y2, h)
    addl(y3, h)
}

function round_and_sched_n1(disp: integer, a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, e: GPPhysical, f: GPPhysical, g: GPPhysical, h: GPPhysical, xdword0: VecPhysical, xdword1: VecPhysical, xdword2: VecPhysical, xdword3: VecPhysical) {
    movl(a, y3)
    rorxl(imm(25), e, y0)
    rorxl(imm(11), e, y1)
    addl(Mem { base: sp, disp: disp + 1 * 4, scale: 1, index: srnd }, h)
    orl(c, y3)
    vpsrld(imm(3), xtmp1, xtmp4)
    movl(f, y2)
    rorxl(imm(13), a, t1)
    xorl(y1, y0)
    xorl(g, y2)
    rorxl(imm(6), e, y1)
    xorl(y1, y0)
    rorxl(imm(22), a, y1)
    andl(e, y2)
    addl(h, d)
    vpslld(imm(32 - 18), xtmp1, xtmp1)
    andl(b, y3)
    xorl(t1, y1)
    vpxor(xtmp1, xtmp3, xtmp3)
    rorxl(imm(2), a, t1)
    xorl(g, y2)
    vpxor(xtmp2, xtmp3, xtmp3)
    xorl(t1, y1)
    movl(a, t1)
    andl(c, t1)
    addl(y0, y2)
    vpxor(xtmp4, xtmp3, xtmp1)
    vpshufd(imm(0xFA), xdword3, xtmp2)
    orl(t1, y3)
    addl(y1, h)
    vpaddd(xtmp1, xtmp0, xtmp0)
    addl(y2, d)
    addl(y2, h)
    addl(y3, h)
    vpsrld(imm(10), xtmp2, xtmp4)
}

function round_and_sched_n2(disp: integer, a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, e: GPPhysical, f: GPPhysical, g: GPPhysical, h: GPPhysical, xdword0: VecPhysical, xdword1: VecPhysical, xdword2: VecPhysical, xdword3: VecPhysical) {
    let shuff_00_ba: Mem = shuff_00_ba_data()
    movl(a, y3)
    rorxl(imm(25), e, y0)
    addl(Mem { base: sp, disp: disp + 2 * 4, scale: 1, index: srnd }, h)
    vpsrlq(imm(19), xtmp2, xtmp3)
    rorxl(imm(11), e, y1)
    orl(c, y3)
    movl(f, y2)
    xorl(g, y2)
    rorxl(imm(13), a, t1)
    xorl(y1, y0)
    vpsrlq(imm(17), xtmp2, xtmp2)
    andl(e, y2)
    rorxl(imm(6), e, y1)
    vpxor(xtmp3, xtmp2, xtmp2)
    addl(h, d)
    andl(b, y3)
    xorl(y1, y0)
    rorxl(imm(22), a, y1)
    vpxor(xtmp2, xtmp4, xtmp4)
    xorl(g, y2)
    vpshufb(shuff_00_ba, xtmp4, xtmp4)
    xorl(t1, y1)
    rorxl(imm(2), a, t1)
    vpaddd(xtmp4, xtmp0, xtmp0)
    xorl(t1, y1)
    movl(a, t1)
    andl(c, t1)
    addl(y0, y2)
    vpshufd(imm(80), xtmp0, xtmp2)
    orl(t1, y3)
    addl(y1, h)
    addl(y2, d)
    addl(y2, h)
    addl(y3, h)
}

function round_and_sched_n3(disp: integer, a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, e: GPPhysical, f: GPPhysical, g: GPPhysical, h: GPPhysical, xdword0: VecPhysical, xdword1: VecPhysical, xdword2: VecPhysical, xdword3: VecPhysical) {
    let shuff_dc00: Mem = shuff_dc00_data()
    movl(a, y3)
    rorxl(imm(25), e, y0)
    rorxl(imm(11), e, y1)
    addl(Mem { base: sp, disp: disp + 3 * 4, scale: 1, index: srnd }, h)
    orl(c, y3)
    vpsrld(imm(10), xtmp2, xtmp5)
    movl(f, y2)
    rorxl(imm(13), a, t1)
    xorl(y1, y0)
    xorl(g, y2)
    vpsrlq(imm(19), xtmp2, xtmp3)
    rorxl(imm(6), e, y1)
    andl(e, y2)
    addl(h, d)
    andl(b, y3)
    vpsrlq(imm(17), xtmp2, xtmp2)
    xorl(y1, y0)
    xorl(g, y2)
    vpxor(xtmp3, xtmp2, xtmp2)
    rorxl(imm(22), a, y1)
    addl(y0, y2)
    vpxor(xtmp2, xtmp5, xtmp5)
    xorl(t1, y1)
    addl(y2, d)
    rorxl(imm(2), a, t1)
    vpshufb(shuff_dc00, xtmp5, xtmp5)
    vpaddd(xtmp0, xtmp5, xdword0)
    xorl(t1, y1)
    movl(a, t1)
    andl(c, t1)
    orl(t1, y3)
    addl(y1, h)
    addl(y2, h)
    addl(y3, h)
}

function do_round_n0(disp: integer, a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, e: GPPhysical, f: GPPhysical, g: GPPhysical, h: GPPhysical, old_h: GPPhysical) {
    movl(f, y2)
    rorxl(imm(25), e, y0)
    rorxl(imm(11), e, y1)
    xorl(g, y2)
    xorl(y1, y0)
    rorxl(imm(6), e, y1)
    andl(e, y2)
    xorl(y1, y0)
    rorxl(imm(13), a, t1)
    xorl(g, y2)
    rorxl(imm(22), a, y1)
    movl(a, y3)
    xorl(t1, y1)
    rorxl(imm(2), a, t1)
    addl(Mem { base: sp, disp: disp + 0 * 4, scale: 1, index: srnd }, h)
    orl(c, y3)
    xorl(t1, y1)
    movl(a, t1)
    andl(b, y3)
    andl(c, t1)
    addl(y0, y2)
    addl(h, d)
    orl(t1, y3)
    addl(y1, h)
    addl(y2, d)
}

function do_round_n1(disp: integer, a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, e: GPPhysical, f: GPPhysical, g: GPPhysical, h: GPPhysical, old_h: GPPhysical) {
    addl(y2, old_h)
    movl(f, y2)
    rorxl(imm(25), e, y0)
    rorxl(imm(11), e, y1)
    xorl(g, y2)
    xorl(y1, y0)
    rorxl(imm(6), e, y1)
    andl(e, y2)
    addl(y3, old_h)
    xorl(y1, y0)
    rorxl(imm(13), a, t1)
    xorl(g, y2)
    rorxl(imm(22), a, y1)
    movl(a, y3)
    xorl(t1, y1)
    rorxl(imm(2), a, t1)
    addl(Mem { base: sp, disp: disp + 1 * 4, scale: 1, index: srnd }, h)
    orl(c, y3)
    xorl(t1, y1)
    movl(a, t1)
    andl(b, y3)
    andl(c, t1)
    addl(y0, y2)
    addl(h, d)
    orl(t1, y3)
    addl(y1, h)
    addl(y2, d)
}

function do_round_n2(disp: integer, a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, e: GPPhysical, f: GPPhysical, g: GPPhysical, h: GPPhysical, old_h: GPPhysical) {
    addl(y2, old_h)
    movl(f, y2)
    rorxl(imm(25), e, y0)
    rorxl(imm(11), e, y1)
    xorl(g, y2)
    xorl(y1, y0)
    rorxl(imm(6), e, y1)
    andl(e, y2)
    addl(y3, old_h)
    xorl(y1, y0)
    rorxl(imm(13), a, t1)
    xorl(g, y2)
    rorxl(imm(22), a, y1)
    movl(a, y3)
    xorl(t1, y1)
    rorxl(imm(2), a, t1)
    addl(Mem { base: sp, disp: disp + 2 * 4, scale: 1, index: srnd }, h)
    orl(c, y3)
    xorl(t1, y1)
    movl(a, t1)
    andl(b, y3)
    andl(c, t1)
    addl(y0, y2)
    addl(h, d)
    orl(t1, y3)
    addl(y1, h)
    addl(y2, d)
}

function do_round_n3(disp: integer, a: GPPhysical, b: GPPhysical, c: GPPhysical, d: GPPhysical, e: GPPhysical, f: GPPhysical, g: GPPhysical, h: GPPhysical, old_h: GPPhysical) {
    addl(y2, old_h)
    movl(f, y2)
    rorxl(imm(25), e, y0)
    rorxl(imm(11), e, y1)
    xorl(g, y2)
    xorl(y1, y0)
    rorxl(imm(6), e, y1)
    andl(e, y2)
    addl(y3, old_h)
    xorl(y1, y0)
    rorxl(imm(13), a, t1)
    xorl(g, y2)
    rorxl(imm(22), a, y1)
    movl(a, y3)
    xorl(t1, y1)
    rorxl(imm(2), a, t1)
    addl(Mem { base: sp, disp: disp + 3 * 4, scale: 1, index: srnd }, h)
    orl(c, y3)
    xorl(t1, y1)
    movl(a, t1)
    andl(b, y3)
    andl(c, t1)
    addl(y0, y2)
    addl(h, d)
    orl(t1, y3)
    addl(y1, h)
    addl(y2, d)
    addl(y2, h)
    addl(y3, h)
}

// Pointers for memoizing Data section symbols
let mutable flip_mask_ptr: &Mem

let mutable shuff_00_ba_ptr: &Mem

let mutable shuff_dc00_ptr: &Mem

export let mutable k256_ptr: &Mem

// shuffle byte order from LE to BE
function flip_mask_data() -> Mem {
    if flip_mask_ptr != nil {
        return *flip_mask_ptr
    }
    let mutable flip_mask = globl("flip_mask", rodata)
    flip_mask_ptr = &flip_mask
    data(0x00, u64(0x0405060700010203))
    data(0x08, u64(0x0c0d0e0f08090a0b))
    data(0x10, u64(0x0405060700010203))
    data(0x18, u64(0x0c0d0e0f08090a0b))
    return flip_mask
}

// shuffle xBxA -> 00BA
function shuff_00_ba_data() -> Mem {
    if shuff_00_ba_ptr != nil {
        return *shuff_00_ba_ptr
    }
    let mutable shuff_00_ba = globl("shuff_00BA", rodata)
    shuff_00_ba_ptr = &shuff_00_ba
    data(0x00, u64(0x0b0a090803020100))
    data(0x08, u64(0xFFFFFFFFFFFFFFFF))
    data(0x10, u64(0x0b0a090803020100))
    data(0x18, u64(0xFFFFFFFFFFFFFFFF))
    return shuff_00_ba
}

// shuffle xDxC -> DC00
function shuff_dc00_data() -> Mem {
    if shuff_dc00_ptr != nil {
        return *shuff_dc00_ptr
    }
    let mutable shuff_dc00 = globl("shuff_DC00", rodata)
    shuff_dc00_ptr = &shuff_dc00
    data(0x00, u64(0xFFFFFFFFFFFFFFFF))
    data(0x08, u64(0x0b0a090803020100))
    data(0x10, u64(0xFFFFFFFFFFFFFFFF))
    data(0x18, u64(0x0b0a090803020100))
    return shuff_dc00
}

// Round specific constants
export function k256_data() -> Mem {
    if k256_ptr != nil {
        return *k256_ptr
    }
    let mutable k256 = globl("K256", noptr + rodata)
    k256_ptr = &k256
    let mutable offset_idx = 0
    {
        let mutable i = 0
        while i < k.length() {
            data((offset_idx + 0) * 4, u32(k[i + 0]))
            data((offset_idx + 1) * 4, u32(k[i + 1]))
            data((offset_idx + 2) * 4, u32(k[i + 2]))
            data((offset_idx + 3) * 4, u32(k[i + 3]))
            data((offset_idx + 4) * 4, u32(k[i + 0]))
            data((offset_idx + 5) * 4, u32(k[i + 1]))
            data((offset_idx + 6) * 4, u32(k[i + 2]))
            data((offset_idx + 7) * 4, u32(k[i + 3]))
            offset_idx += 8
            i += 4
        }
    }
    return k256
}
