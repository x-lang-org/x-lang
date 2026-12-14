// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This is an optimized implementation of AES-GCM using AES-NI and CLMUL-NI
// The implementation uses some optimization as described in:
// [1] Gueron, S., Kounavis, M.E.: Intel® Carry-Less Multiplication
//     Instruction and its Usage for Computing the GCM Mode rev. 2.02
// [2] Gueron, S., Krasnov, V.: Speeding up Counter Mode in Software and
//     Hardware

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/_asm/gcm/gcm_amd64_asm.go
module main

import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/ir"
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

export let b0: VecPhysical = x0

export let b1 = x1

export let b2 = x2

export let b3 = x3

export let b4 = x4

export let b5 = x5

export let b6 = x6

export let b7 = x7

export let acc0: VecPhysical = x8

export let acc1 = x9

export let accm = x10

export let t0: VecPhysical = x11

export let t1 = x12

export let t2 = x13

export let poly = x14

export let bswap = x15

function main() {
    package("crypto/internal/fips140/aes/gcm")
    constraint_expr("!purego")
    gcm_aes_finish()
    gcm_aes_init()
    gcm_aes_data()
    gcm_aes_enc()
    gcm_aes_dec()
    generate()
}

function gcm_aes_finish() {
    implement("gcmAesFinish")
    attributes(nosplit)
    alloc_local(0)
    let p_tbl: GPPhysical = rdi
    let t_msk = rsi
    let t_ptr = rdx
    let plen = rax
    let dlen = rcx
    load(param("productTable"), p_tbl)
    load(param("tagMask"), t_msk)
    load(param("T"), t_ptr)
    load(param("pLen"), plen)
    load(param("dLen"), dlen)
    movou(Mem { t_ptr }, acc0)
    movou(Mem { t_msk }, t2)
    let bswap_mask = bswap_mask_data()
    let gcm_poly = gcm_poly_data()
    movou(bswap_mask, bswap)
    movou(gcm_poly, poly)
    shlq(imm(3), plen)
    shlq(imm(3), dlen)
    movq(plen, b0)
    pinsrq(imm(1), dlen, b0)
    pxor(acc0, b0)
    movou(Mem { p_tbl }.offset(16 * 14), acc0)
    movou(Mem { p_tbl }.offset(16 * 15), accm)
    movou(acc0, acc1)
    pclmulqdq(imm(0x00), b0, acc0)
    pclmulqdq(imm(0x11), b0, acc1)
    pshufd(imm(78), b0, t0)
    pxor(b0, t0)
    pclmulqdq(imm(0x00), t0, accm)
    pxor(acc0, accm)
    pxor(acc1, accm)
    movou(accm, t0)
    psrldq(imm(8), accm)
    pslldq(imm(8), t0)
    pxor(accm, acc1)
    pxor(t0, acc0)
    movou(poly, t0)
    pclmulqdq(imm(0x01), acc0, t0)
    pshufd(imm(78), acc0, acc0)
    pxor(t0, acc0)
    movou(poly, t0)
    pclmulqdq(imm(0x01), acc0, t0)
    pshufd(imm(78), acc0, acc0)
    pxor(t0, acc0)
    pxor(acc1, acc0)
    pshufb(bswap, acc0)
    pxor(t2, acc0)
    movou(acc0, Mem { t_ptr })
    ret()
}

function gcm_aes_init() {
    implement("gcmAesInit")
    attributes(nosplit)
    alloc_local(0)
    let dst: GPPhysical = rdi
    let ks = rsi
    let nr = rdx
    load(param("productTable"), dst)
    load(param("ks").base(), ks)
    load(param("ks").len(), nr)
    shrq(imm(2), nr)
    decq(nr)
    let bswap_mask = bswap_mask_data()
    let gcm_poly = gcm_poly_data()
    movou(bswap_mask, bswap)
    movou(gcm_poly, poly)
    comment("Encrypt block 0, with the AES key to generate the hash key H")
    movou(Mem { ks }.offset(16 * 0), b0)
    movou(Mem { ks }.offset(16 * 1), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 2), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 3), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 4), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 5), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 6), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 7), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 8), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 9), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 10), t0)
    cmpq(nr, imm(12))
    jb(label_ref("initEncLast"))
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 11), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 12), t0)
    je(label_ref("initEncLast"))
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 13), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 14), t0)
    init_enc_last(dst)
    init_loop(dst)
    ret()
}

function init_enc_last(dst: GPPhysical) {
    label("initEncLast")
    aesenclast(t0, b0)
    pshufb(bswap, b0)
    comment("H * 2")
    pshufd(imm(0xff), b0, t0)
    movou(b0, t1)
    psral(imm(31), t0)
    pand(poly, t0)
    psrll(imm(31), t1)
    pslldq(imm(4), t1)
    pslll(imm(1), b0)
    pxor(t0, b0)
    pxor(t1, b0)
    comment("Karatsuba pre-computations")
    movou(b0, Mem { dst }.offset(16 * 14))
    pshufd(imm(78), b0, b1)
    pxor(b0, b1)
    movou(b1, Mem { dst }.offset(16 * 15))
    movou(b0, b2)
    movou(b1, b3)
    comment("Now prepare powers of H and pre-computations for them")
    movq(u32(7), rax)
}

function init_loop(dst: GPPhysical) {
    label("initLoop")
    movou(b2, t0)
    movou(b2, t1)
    movou(b3, t2)
    pclmulqdq(imm(0x00), b0, t0)
    pclmulqdq(imm(0x11), b0, t1)
    pclmulqdq(imm(0x00), b1, t2)
    pxor(t0, t2)
    pxor(t1, t2)
    movou(t2, b4)
    pslldq(imm(8), b4)
    psrldq(imm(8), t2)
    pxor(b4, t0)
    pxor(t2, t1)
    movou(poly, b2)
    pclmulqdq(imm(0x01), t0, b2)
    pshufd(imm(78), t0, t0)
    pxor(b2, t0)
    movou(poly, b2)
    pclmulqdq(imm(0x01), t0, b2)
    pshufd(imm(78), t0, t0)
    pxor(t0, b2)
    pxor(t1, b2)
    movou(b2, Mem { dst }.offset(16 * 12))
    pshufd(imm(78), b2, b3)
    pxor(b2, b3)
    movou(b3, Mem { dst }.offset(16 * 13))
    decq(rax)
    leaq(Mem { dst }.offset(-16 * 2), dst)
    jne(label_ref("initLoop"))
}

function gcm_aes_data() {
    implement("gcmAesData")
    attributes(nosplit)
    alloc_local(0)
    let p_tbl: GPPhysical = rdi
    let aut = rsi
    let t_ptr = rcx
    let aut_len = rdx
    load(param("productTable"), p_tbl)
    load(param("data").base(), aut)
    load(param("data").len(), aut_len)
    load(param("T"), t_ptr)
    let bswap_mask = bswap_mask_data()
    let gcm_poly = gcm_poly_data()
    pxor(acc0, acc0)
    movou(bswap_mask, bswap)
    movou(gcm_poly, poly)
    testq(aut_len, aut_len)
    jeq(label_ref("dataBail"))
    cmpq(aut_len, imm(13))
    je(label_ref("dataTLS"))
    cmpq(aut_len, imm(128))
    jb(label_ref("startSinglesLoop"))
    jmp(label_ref("dataOctaLoop"))
    data_tls(p_tbl, aut, aut_len)
    data_octa_loop(p_tbl, aut, aut_len)
    start_singles_loop(p_tbl)
    data_singles_loop(aut, aut_len)
    data_mul(aut)
    data_end(aut, aut_len)
    data_load_loop(aut, aut_len)
    data_bail(t_ptr)
}

function reduce_round(a: VecPhysical) {
    movou(poly, t0)
    pclmulqdq(imm(0x01), a, t0)
    pshufd(imm(78), a, a)
    pxor(t0, a)
}

function mul_round_aad(x: VecPhysical, i: integer, p_tbl: GPPhysical) {
    movou(Mem { p_tbl }.offset(16 * i * 2), t1)
    movou(t1, t2)
    pclmulqdq(imm(0x00), x, t1)
    pxor(t1, acc0)
    pclmulqdq(imm(0x11), x, t2)
    pxor(t2, acc1)
    pshufd(imm(78), x, t1)
    pxor(t1, x)
    movou(Mem { p_tbl }.offset(16 * (i * 2 + 1)), t1)
    pclmulqdq(imm(0x00), x, t1)
    pxor(t1, accm)
}

function data_tls(p_tbl: GPPhysical, aut: GPPhysical, aut_len: GPPhysical) {
    label("dataTLS")
    movou(Mem { p_tbl }.offset(16 * 14), t1)
    movou(Mem { p_tbl }.offset(16 * 15), t2)
    pxor(b0, b0)
    movq(Mem { aut }, b0)
    pinsrd(imm(2), Mem { aut }.offset(8), b0)
    pinsrb(imm(12), Mem { aut }.offset(12), b0)
    xorq(aut_len, aut_len)
    jmp(label_ref("dataMul"))
}

function data_octa_loop(p_tbl: GPPhysical, aut: GPPhysical, aut_len: GPPhysical) {
    label("dataOctaLoop")
    cmpq(aut_len, imm(128))
    jb(label_ref("startSinglesLoop"))
    subq(imm(128), aut_len)
    movou(Mem { aut }.offset(16 * 0), x0)
    movou(Mem { aut }.offset(16 * 1), x1)
    movou(Mem { aut }.offset(16 * 2), x2)
    movou(Mem { aut }.offset(16 * 3), x3)
    movou(Mem { aut }.offset(16 * 4), x4)
    movou(Mem { aut }.offset(16 * 5), x5)
    movou(Mem { aut }.offset(16 * 6), x6)
    movou(Mem { aut }.offset(16 * 7), x7)
    leaq(Mem { aut }.offset(16 * 8), aut)
    pshufb(bswap, x0)
    pshufb(bswap, x1)
    pshufb(bswap, x2)
    pshufb(bswap, x3)
    pshufb(bswap, x4)
    pshufb(bswap, x5)
    pshufb(bswap, x6)
    pshufb(bswap, x7)
    pxor(acc0, x0)
    movou(Mem { p_tbl }.offset(16 * 0), acc0)
    movou(Mem { p_tbl }.offset(16 * 1), accm)
    movou(acc0, acc1)
    pshufd(imm(78), x0, t1)
    pxor(x0, t1)
    pclmulqdq(imm(0x00), x0, acc0)
    pclmulqdq(imm(0x11), x0, acc1)
    pclmulqdq(imm(0x00), t1, accm)
    mul_round_aad(x1, 1, p_tbl)
    mul_round_aad(x2, 2, p_tbl)
    mul_round_aad(x3, 3, p_tbl)
    mul_round_aad(x4, 4, p_tbl)
    mul_round_aad(x5, 5, p_tbl)
    mul_round_aad(x6, 6, p_tbl)
    mul_round_aad(x7, 7, p_tbl)
    pxor(acc0, accm)
    pxor(acc1, accm)
    movou(accm, t0)
    psrldq(imm(8), accm)
    pslldq(imm(8), t0)
    pxor(accm, acc1)
    pxor(t0, acc0)
    reduce_round(acc0)
    reduce_round(acc0)
    pxor(acc1, acc0)
    jmp(label_ref("dataOctaLoop"))
}

function start_singles_loop(p_tbl: GPPhysical) {
    label("startSinglesLoop")
    movou(Mem { p_tbl }.offset(16 * 14), t1)
    movou(Mem { p_tbl }.offset(16 * 15), t2)
}

function data_singles_loop(aut: GPPhysical, aut_len: GPPhysical) {
    label("dataSinglesLoop")
    cmpq(aut_len, imm(16))
    jb(label_ref("dataEnd"))
    subq(imm(16), aut_len)
    movou(Mem { aut }, b0)
}

function data_mul(aut: GPPhysical) {
    label("dataMul")
    pshufb(bswap, b0)
    pxor(acc0, b0)
    movou(t1, acc0)
    movou(t2, accm)
    movou(t1, acc1)
    pshufd(imm(78), b0, t0)
    pxor(b0, t0)
    pclmulqdq(imm(0x00), b0, acc0)
    pclmulqdq(imm(0x11), b0, acc1)
    pclmulqdq(imm(0x00), t0, accm)
    pxor(acc0, accm)
    pxor(acc1, accm)
    movou(accm, t0)
    psrldq(imm(8), accm)
    pslldq(imm(8), t0)
    pxor(accm, acc1)
    pxor(t0, acc0)
    movou(poly, t0)
    pclmulqdq(imm(0x01), acc0, t0)
    pshufd(imm(78), acc0, acc0)
    pxor(t0, acc0)
    movou(poly, t0)
    pclmulqdq(imm(0x01), acc0, t0)
    pshufd(imm(78), acc0, acc0)
    pxor(t0, acc0)
    pxor(acc1, acc0)
    leaq(Mem { aut }.offset(16), aut)
    jmp(label_ref("dataSinglesLoop"))
}

function data_end(aut: GPPhysical, aut_len: GPPhysical) {
    label("dataEnd")
    testq(aut_len, aut_len)
    jeq(label_ref("dataBail"))
    pxor(b0, b0)
    leaq(Mem { aut, aut_len, 1 }.offset(-1), aut)
}

function data_load_loop(aut: GPPhysical, aut_len: GPPhysical) {
    label("dataLoadLoop")
    pslldq(imm(1), b0)
    pinsrb(imm(0), Mem { aut }, b0)
    leaq(Mem { aut }.offset(-1), aut)
    decq(aut_len)
    jne(label_ref("dataLoadLoop"))
    jmp(label_ref("dataMul"))
}

function data_bail(t_ptr: GPPhysical) {
    label("dataBail")
    movou(acc0, Mem { t_ptr })
    ret()
}

function gcm_aes_enc() {
    implement("gcmAesEnc")
    attributes(0)
    alloc_local(256)
    let p_tbl: GPPhysical = rdi
    let ctx = rdx
    let ctr_ptr = rcx
    let ptx = rsi
    let ks = rax
    let t_ptr = r8
    let ptx_len = r9
    let alu_ctr = r10_l
    let alu_tmp = r11_l
    let alu_k = r12_l
    let nr = r13
    load(param("productTable"), p_tbl)
    load(param("dst").base(), ctx)
    load(param("src").base(), ptx)
    load(param("src").len(), ptx_len)
    load(param("ctr"), ctr_ptr)
    load(param("T"), t_ptr)
    load(param("ks").base(), ks)
    load(param("ks").len(), nr)
    shrq(imm(2), nr)
    decq(nr)
    let bswap_mask = bswap_mask_data()
    let gcm_poly = gcm_poly_data()
    movou(bswap_mask, bswap)
    movou(gcm_poly, poly)
    movou(Mem { t_ptr }, acc0)
    pxor(acc1, acc1)
    pxor(accm, accm)
    movou(Mem { ctr_ptr }, b0)
    movl(Mem { ctr_ptr }.offset(3 * 4), alu_ctr)
    movou(Mem { ks }, t0)
    movl(Mem { ks }.offset(3 * 4), alu_k)
    bswapl(alu_ctr)
    bswapl(alu_k)
    pxor(b0, t0)
    movou(t0, Mem { sp }.offset(8 * 16 + 0 * 16))
    increment_enc(0, alu_ctr, alu_tmp, alu_k)
    cmpq(ptx_len, imm(128))
    jb(label_ref("gcmAesEncSingles"))
    subq(imm(128), ptx_len)
    comment("We have at least 8 blocks to encrypt, prepare the rest of the counters")
    movou(t0, Mem { sp }.offset(8 * 16 + 1 * 16))
    increment_enc(1, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(8 * 16 + 2 * 16))
    increment_enc(2, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(8 * 16 + 3 * 16))
    increment_enc(3, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(8 * 16 + 4 * 16))
    increment_enc(4, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(8 * 16 + 5 * 16))
    increment_enc(5, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(8 * 16 + 6 * 16))
    increment_enc(6, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(8 * 16 + 7 * 16))
    increment_enc(7, alu_ctr, alu_tmp, alu_k)
    movou(Mem { sp }.offset(8 * 16 + 0 * 16), b0)
    movou(Mem { sp }.offset(8 * 16 + 1 * 16), b1)
    movou(Mem { sp }.offset(8 * 16 + 2 * 16), b2)
    movou(Mem { sp }.offset(8 * 16 + 3 * 16), b3)
    movou(Mem { sp }.offset(8 * 16 + 4 * 16), b4)
    movou(Mem { sp }.offset(8 * 16 + 5 * 16), b5)
    movou(Mem { sp }.offset(8 * 16 + 6 * 16), b6)
    movou(Mem { sp }.offset(8 * 16 + 7 * 16), b7)
    aes_round(1, ks)
    increment_enc(0, alu_ctr, alu_tmp, alu_k)
    aes_round(2, ks)
    increment_enc(1, alu_ctr, alu_tmp, alu_k)
    aes_round(3, ks)
    increment_enc(2, alu_ctr, alu_tmp, alu_k)
    aes_round(4, ks)
    increment_enc(3, alu_ctr, alu_tmp, alu_k)
    aes_round(5, ks)
    increment_enc(4, alu_ctr, alu_tmp, alu_k)
    aes_round(6, ks)
    increment_enc(5, alu_ctr, alu_tmp, alu_k)
    aes_round(7, ks)
    increment_enc(6, alu_ctr, alu_tmp, alu_k)
    aes_round(8, ks)
    increment_enc(7, alu_ctr, alu_tmp, alu_k)
    aes_round(9, ks)
    movou(Mem { ks }.offset(16 * 10), t0)
    cmpq(nr, imm(12))
    jb(label_ref("encLast1"))
    aes_rnd(t0)
    aes_round(11, ks)
    movou(Mem { ks }.offset(16 * 12), t0)
    je(label_ref("encLast1"))
    aes_rnd(t0)
    aes_round(13, ks)
    movou(Mem { ks }.offset(16 * 14), t0)
    enc_last1(ctx, ptx)
    gcm_aes_enc_octets_loop(p_tbl, ks, ptx_len, alu_ctr, alu_tmp, alu_k, nr)
    enc_last2(ctx, ptx)
    gcm_aes_enc_octets_end(p_tbl, ptx_len, alu_ctr)
    gcm_aes_enc_singles(p_tbl, ks)
    gcm_aes_enc_singles_loop(ks, ptx_len, alu_ctr, alu_tmp, alu_k, nr)
    enc_last3(p_tbl, ctx, ptx)
    gcm_aes_enc_tail(ks, ptx_len, nr)
    enc_last4(ptx, ptx_len, alu_ctr, alu_tmp)
    ptx_load_loop(p_tbl, ctx, ptx, ptx_len)
    gcm_aes_enc_done(t_ptr)
}

function increment_enc(i: integer, alu_ctr: GPPhysical, alu_tmp: GPPhysical, alu_k: GPPhysical) {
    addl(imm(1), alu_ctr)
    movl(alu_ctr, alu_tmp)
    xorl(alu_k, alu_tmp)
    bswapl(alu_tmp)
    movl(alu_tmp, Mem { sp }.offset(3 * 4 + 8 * 16 + i * 16))
}

function aes_rnd(k: VecPhysical) {
    aesenc(k, b0)
    aesenc(k, b1)
    aesenc(k, b2)
    aesenc(k, b3)
    aesenc(k, b4)
    aesenc(k, b5)
    aesenc(k, b6)
    aesenc(k, b7)
}

function aes_round(i: integer, ks: GPPhysical) {
    movou(Mem { ks }.offset(16 * i), t0)
    aesenc(t0, b0)
    aesenc(t0, b1)
    aesenc(t0, b2)
    aesenc(t0, b3)
    aesenc(t0, b4)
    aesenc(t0, b5)
    aesenc(t0, b6)
    aesenc(t0, b7)
}

function aes_rnd_last(k: VecPhysical) {
    aesenclast(k, b0)
    aesenclast(k, b1)
    aesenclast(k, b2)
    aesenclast(k, b3)
    aesenclast(k, b4)
    aesenclast(k, b5)
    aesenclast(k, b6)
    aesenclast(k, b7)
}

function combined_round(i: integer, p_tbl: GPPhysical, ks: GPPhysical) {
    movou(Mem { ks }.offset(16 * i), t0)
    aesenc(t0, b0)
    aesenc(t0, b1)
    aesenc(t0, b2)
    aesenc(t0, b3)
    movou(Mem { p_tbl }.offset(16 * i * 2), t1)
    movou(t1, t2)
    aesenc(t0, b4)
    aesenc(t0, b5)
    aesenc(t0, b6)
    aesenc(t0, b7)
    movou(Mem { sp }.offset(16 * i), t0)
    pclmulqdq(imm(0x00), t0, t1)
    pxor(t1, acc0)
    pshufd(imm(78), t0, t1)
    pclmulqdq(imm(0x11), t0, t2)
    pxor(t1, t0)
    pxor(t2, acc1)
    movou(Mem { p_tbl }.offset(16 * (i * 2 + 1)), t2)
    pclmulqdq(imm(0x00), t2, t0)
    pxor(t0, accm)
}

function mul_round(i: integer, p_tbl: GPPhysical) {
    movou(Mem { sp }.offset(16 * i), t0)
    movou(Mem { p_tbl }.offset(16 * i * 2), t1)
    movou(t1, t2)
    pclmulqdq(imm(0x00), t0, t1)
    pxor(t1, acc0)
    pclmulqdq(imm(0x11), t0, t2)
    pxor(t2, acc1)
    pshufd(imm(78), t0, t1)
    pxor(t1, t0)
    movou(Mem { p_tbl }.offset(16 * (i * 2 + 1)), t1)
    pclmulqdq(imm(0x00), t0, t1)
    pxor(t1, accm)
}

function enc_last1(ctx: GPPhysical, ptx: GPPhysical) {
    label("encLast1")
    aes_rnd_last(t0)
    movou(Mem { ptx }.offset(16 * 0), t0)
    pxor(t0, b0)
    movou(Mem { ptx }.offset(16 * 1), t0)
    pxor(t0, b1)
    movou(Mem { ptx }.offset(16 * 2), t0)
    pxor(t0, b2)
    movou(Mem { ptx }.offset(16 * 3), t0)
    pxor(t0, b3)
    movou(Mem { ptx }.offset(16 * 4), t0)
    pxor(t0, b4)
    movou(Mem { ptx }.offset(16 * 5), t0)
    pxor(t0, b5)
    movou(Mem { ptx }.offset(16 * 6), t0)
    pxor(t0, b6)
    movou(Mem { ptx }.offset(16 * 7), t0)
    pxor(t0, b7)
    movou(b0, Mem { ctx }.offset(16 * 0))
    pshufb(bswap, b0)
    pxor(acc0, b0)
    movou(b1, Mem { ctx }.offset(16 * 1))
    pshufb(bswap, b1)
    movou(b2, Mem { ctx }.offset(16 * 2))
    pshufb(bswap, b2)
    movou(b3, Mem { ctx }.offset(16 * 3))
    pshufb(bswap, b3)
    movou(b4, Mem { ctx }.offset(16 * 4))
    pshufb(bswap, b4)
    movou(b5, Mem { ctx }.offset(16 * 5))
    pshufb(bswap, b5)
    movou(b6, Mem { ctx }.offset(16 * 6))
    pshufb(bswap, b6)
    movou(b7, Mem { ctx }.offset(16 * 7))
    pshufb(bswap, b7)
    movou(b0, Mem { sp }.offset(16 * 0))
    movou(b1, Mem { sp }.offset(16 * 1))
    movou(b2, Mem { sp }.offset(16 * 2))
    movou(b3, Mem { sp }.offset(16 * 3))
    movou(b4, Mem { sp }.offset(16 * 4))
    movou(b5, Mem { sp }.offset(16 * 5))
    movou(b6, Mem { sp }.offset(16 * 6))
    movou(b7, Mem { sp }.offset(16 * 7))
    leaq(Mem { ptx }.offset(128), ptx)
    leaq(Mem { ctx }.offset(128), ctx)
}

function gcm_aes_enc_octets_loop(p_tbl: GPPhysical, ks: GPPhysical, ptx_len: GPPhysical, alu_ctr: GPPhysical, alu_tmp: GPPhysical, alu_k: GPPhysical, nr: GPPhysical) {
    label("gcmAesEncOctetsLoop")
    cmpq(ptx_len, imm(128))
    jb(label_ref("gcmAesEncOctetsEnd"))
    subq(imm(128), ptx_len)
    movou(Mem { sp }.offset(8 * 16 + 0 * 16), b0)
    movou(Mem { sp }.offset(8 * 16 + 1 * 16), b1)
    movou(Mem { sp }.offset(8 * 16 + 2 * 16), b2)
    movou(Mem { sp }.offset(8 * 16 + 3 * 16), b3)
    movou(Mem { sp }.offset(8 * 16 + 4 * 16), b4)
    movou(Mem { sp }.offset(8 * 16 + 5 * 16), b5)
    movou(Mem { sp }.offset(8 * 16 + 6 * 16), b6)
    movou(Mem { sp }.offset(8 * 16 + 7 * 16), b7)
    movou(Mem { sp }.offset(16 * 0), t0)
    pshufd(imm(78), t0, t1)
    pxor(t0, t1)
    movou(Mem { p_tbl }.offset(16 * 0), acc0)
    movou(Mem { p_tbl }.offset(16 * 1), accm)
    movou(acc0, acc1)
    pclmulqdq(imm(0x00), t1, accm)
    pclmulqdq(imm(0x00), t0, acc0)
    pclmulqdq(imm(0x11), t0, acc1)
    combined_round(1, p_tbl, ks)
    increment_enc(0, alu_ctr, alu_tmp, alu_k)
    combined_round(2, p_tbl, ks)
    increment_enc(1, alu_ctr, alu_tmp, alu_k)
    combined_round(3, p_tbl, ks)
    increment_enc(2, alu_ctr, alu_tmp, alu_k)
    combined_round(4, p_tbl, ks)
    increment_enc(3, alu_ctr, alu_tmp, alu_k)
    combined_round(5, p_tbl, ks)
    increment_enc(4, alu_ctr, alu_tmp, alu_k)
    combined_round(6, p_tbl, ks)
    increment_enc(5, alu_ctr, alu_tmp, alu_k)
    combined_round(7, p_tbl, ks)
    increment_enc(6, alu_ctr, alu_tmp, alu_k)
    aes_round(8, ks)
    increment_enc(7, alu_ctr, alu_tmp, alu_k)
    pxor(acc0, accm)
    pxor(acc1, accm)
    movou(accm, t0)
    psrldq(imm(8), accm)
    pslldq(imm(8), t0)
    pxor(accm, acc1)
    pxor(t0, acc0)
    reduce_round(acc0)
    aes_round(9, ks)
    reduce_round(acc0)
    pxor(acc1, acc0)
    movou(Mem { ks }.offset(16 * 10), t0)
    cmpq(nr, imm(12))
    jb(label_ref("encLast2"))
    aes_rnd(t0)
    aes_round(11, ks)
    movou(Mem { ks }.offset(16 * 12), t0)
    je(label_ref("encLast2"))
    aes_rnd(t0)
    aes_round(13, ks)
    movou(Mem { ks }.offset(16 * 14), t0)
}

function enc_last2(ctx: GPPhysical, ptx: GPPhysical) {
    label("encLast2")
    aes_rnd_last(t0)
    movou(Mem { ptx }.offset(16 * 0), t0)
    pxor(t0, b0)
    movou(Mem { ptx }.offset(16 * 1), t0)
    pxor(t0, b1)
    movou(Mem { ptx }.offset(16 * 2), t0)
    pxor(t0, b2)
    movou(Mem { ptx }.offset(16 * 3), t0)
    pxor(t0, b3)
    movou(Mem { ptx }.offset(16 * 4), t0)
    pxor(t0, b4)
    movou(Mem { ptx }.offset(16 * 5), t0)
    pxor(t0, b5)
    movou(Mem { ptx }.offset(16 * 6), t0)
    pxor(t0, b6)
    movou(Mem { ptx }.offset(16 * 7), t0)
    pxor(t0, b7)
    movou(b0, Mem { ctx }.offset(16 * 0))
    pshufb(bswap, b0)
    pxor(acc0, b0)
    movou(b1, Mem { ctx }.offset(16 * 1))
    pshufb(bswap, b1)
    movou(b2, Mem { ctx }.offset(16 * 2))
    pshufb(bswap, b2)
    movou(b3, Mem { ctx }.offset(16 * 3))
    pshufb(bswap, b3)
    movou(b4, Mem { ctx }.offset(16 * 4))
    pshufb(bswap, b4)
    movou(b5, Mem { ctx }.offset(16 * 5))
    pshufb(bswap, b5)
    movou(b6, Mem { ctx }.offset(16 * 6))
    pshufb(bswap, b6)
    movou(b7, Mem { ctx }.offset(16 * 7))
    pshufb(bswap, b7)
    movou(b0, Mem { sp }.offset(16 * 0))
    movou(b1, Mem { sp }.offset(16 * 1))
    movou(b2, Mem { sp }.offset(16 * 2))
    movou(b3, Mem { sp }.offset(16 * 3))
    movou(b4, Mem { sp }.offset(16 * 4))
    movou(b5, Mem { sp }.offset(16 * 5))
    movou(b6, Mem { sp }.offset(16 * 6))
    movou(b7, Mem { sp }.offset(16 * 7))
    leaq(Mem { ptx }.offset(128), ptx)
    leaq(Mem { ctx }.offset(128), ctx)
    jmp(label_ref("gcmAesEncOctetsLoop"))
}

function gcm_aes_enc_octets_end(p_tbl: GPPhysical, ptx_len: GPPhysical, alu_ctr: GPPhysical) {
    label("gcmAesEncOctetsEnd")
    movou(Mem { sp }.offset(16 * 0), t0)
    movou(Mem { p_tbl }.offset(16 * 0), acc0)
    movou(Mem { p_tbl }.offset(16 * 1), accm)
    movou(acc0, acc1)
    pshufd(imm(78), t0, t1)
    pxor(t0, t1)
    pclmulqdq(imm(0x00), t0, acc0)
    pclmulqdq(imm(0x11), t0, acc1)
    pclmulqdq(imm(0x00), t1, accm)
    mul_round(1, p_tbl)
    mul_round(2, p_tbl)
    mul_round(3, p_tbl)
    mul_round(4, p_tbl)
    mul_round(5, p_tbl)
    mul_round(6, p_tbl)
    mul_round(7, p_tbl)
    pxor(acc0, accm)
    pxor(acc1, accm)
    movou(accm, t0)
    psrldq(imm(8), accm)
    pslldq(imm(8), t0)
    pxor(accm, acc1)
    pxor(t0, acc0)
    reduce_round(acc0)
    reduce_round(acc0)
    pxor(acc1, acc0)
    testq(ptx_len, ptx_len)
    je(label_ref("gcmAesEncDone"))
    instruction(&ir::Instruction { "SUBQ", [imm(7), alu_ctr] })
}

function gcm_aes_enc_singles(p_tbl: GPPhysical, ks: GPPhysical) {
    label("gcmAesEncSingles")
    movou(Mem { ks }.offset(16 * 1), b1)
    movou(Mem { ks }.offset(16 * 2), b2)
    movou(Mem { ks }.offset(16 * 3), b3)
    movou(Mem { ks }.offset(16 * 4), b4)
    movou(Mem { ks }.offset(16 * 5), b5)
    movou(Mem { ks }.offset(16 * 6), b6)
    movou(Mem { ks }.offset(16 * 7), b7)
    movou(Mem { p_tbl }.offset(16 * 14), t2)
}

function gcm_aes_enc_singles_loop(ks: GPPhysical, ptx_len: GPPhysical, alu_ctr: GPPhysical, alu_tmp: GPPhysical, alu_k: GPPhysical, nr: GPPhysical) {
    label("gcmAesEncSinglesLoop")
    cmpq(ptx_len, imm(16))
    jb(label_ref("gcmAesEncTail"))
    subq(imm(16), ptx_len)
    movou(Mem { sp }.offset(8 * 16 + 0 * 16), b0)
    increment_enc(0, alu_ctr, alu_tmp, alu_k)
    aesenc(b1, b0)
    aesenc(b2, b0)
    aesenc(b3, b0)
    aesenc(b4, b0)
    aesenc(b5, b0)
    aesenc(b6, b0)
    aesenc(b7, b0)
    movou(Mem { ks }.offset(16 * 8), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 9), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 10), t0)
    cmpq(nr, imm(12))
    jb(label_ref("encLast3"))
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 11), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 12), t0)
    je(label_ref("encLast3"))
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 13), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 14), t0)
}

function enc_last3(p_tbl: GPPhysical, ctx: GPPhysical, ptx: GPPhysical) {
    label("encLast3")
    aesenclast(t0, b0)
    movou(Mem { ptx }, t0)
    pxor(t0, b0)
    movou(b0, Mem { ctx })
    pshufb(bswap, b0)
    pxor(acc0, b0)
    movou(t2, acc0)
    movou(t2, acc1)
    movou(Mem { p_tbl }.offset(16 * 15), accm)
    pshufd(imm(78), b0, t0)
    pxor(b0, t0)
    pclmulqdq(imm(0x00), b0, acc0)
    pclmulqdq(imm(0x11), b0, acc1)
    pclmulqdq(imm(0x00), t0, accm)
    pxor(acc0, accm)
    pxor(acc1, accm)
    movou(accm, t0)
    psrldq(imm(8), accm)
    pslldq(imm(8), t0)
    pxor(accm, acc1)
    pxor(t0, acc0)
    reduce_round(acc0)
    reduce_round(acc0)
    pxor(acc1, acc0)
    leaq(Mem { ptx }.offset(16 * 1), ptx)
    leaq(Mem { ctx }.offset(16 * 1), ctx)
    jmp(label_ref("gcmAesEncSinglesLoop"))
}

function gcm_aes_enc_tail(ks: GPPhysical, ptx_len: GPPhysical, nr: GPPhysical) {
    label("gcmAesEncTail")
    testq(ptx_len, ptx_len)
    je(label_ref("gcmAesEncDone"))
    movou(Mem { sp }.offset(8 * 16 + 0 * 16), b0)
    aesenc(b1, b0)
    aesenc(b2, b0)
    aesenc(b3, b0)
    aesenc(b4, b0)
    aesenc(b5, b0)
    aesenc(b6, b0)
    aesenc(b7, b0)
    movou(Mem { ks }.offset(16 * 8), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 9), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 10), t0)
    cmpq(nr, imm(12))
    jb(label_ref("encLast4"))
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 11), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 12), t0)
    je(label_ref("encLast4"))
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 13), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 14), t0)
}

function enc_last4(ptx: GPPhysical, ptx_len: GPPhysical, alu_ctr: GPPhysical, alu_tmp: GPPhysical) {
    label("encLast4")
    aesenclast(t0, b0)
    movou(b0, t0)
    leaq(Mem { ptx, ptx_len, 1 }.offset(-1), ptx)
    instruction(&ir::Instruction { "MOVQ", [ptx_len, alu_tmp] })
    instruction(&ir::Instruction { "SHLQ", [imm(4), alu_tmp] })
    let and_mask = and_mask_data()
    instruction(&ir::Instruction { "LEAQ", [and_mask, alu_ctr] })
    movou(Mem { alu_ctr, alu_tmp, 1 }.offset(-16), t1)
    pxor(b0, b0)
}

// load_loop loads count bytes from src into the low bytes of dst, one byte at a
// time, to avoid reading past the end of a partial block. dst must be zeroed
// and src must point at the last byte to load. Bytes are read in increasing
// memory order into increasing byte positions, like a MOVOU of a full block,
// leaving the upper 16-count bytes of dst zero. It clobbers src and count.
function load_loop(label: string, dst: VecPhysical, src: Register, count: Register) {
    label(label)
    pslldq(imm(1), dst)
    pinsrb(imm(0), Mem { src }, dst)
    leaq(Mem { src }.offset(-1), src)
    decq(count)
    jne(label_ref(label))
}

function ptx_load_loop(p_tbl: GPPhysical, ctx: GPPhysical, ptx: GPPhysical, ptx_len: GPPhysical) {
    let tail_len = gp64()
    movq(ptx_len, tail_len)
    load_loop("ptxLoadLoop", b0, ptx, ptx_len)
    pxor(t0, b0)
    pand(t1, b0)
    movou(b0, t1)
    store_loop("ctxStoreLoop", t1, ctx, tail_len)
    pshufb(bswap, b0)
    pxor(acc0, b0)
    movou(t2, acc0)
    movou(t2, acc1)
    movou(Mem { p_tbl }.offset(16 * 15), accm)
    pshufd(imm(78), b0, t0)
    pxor(b0, t0)
    pclmulqdq(imm(0x00), b0, acc0)
    pclmulqdq(imm(0x11), b0, acc1)
    pclmulqdq(imm(0x00), t0, accm)
    pxor(acc0, accm)
    pxor(acc1, accm)
    movou(accm, t0)
    psrldq(imm(8), accm)
    pslldq(imm(8), t0)
    pxor(accm, acc1)
    pxor(t0, acc0)
    reduce_round(acc0)
    reduce_round(acc0)
    pxor(acc1, acc0)
}

function gcm_aes_enc_done(t_ptr: GPPhysical) {
    label("gcmAesEncDone")
    movou(acc0, Mem { t_ptr })
    ret()
}

function gcm_aes_dec() {
    implement("gcmAesDec")
    attributes(0)
    alloc_local(128)
    let p_tbl: GPPhysical = rdi
    let ctx = rdx
    let ctr_ptr = rcx
    let ptx = rsi
    let ks = rax
    let t_ptr = r8
    let ptx_len = r9
    let alu_ctr = r10_l
    let alu_tmp = r11_l
    let alu_k = r12_l
    let nr = r13
    load(param("productTable"), p_tbl)
    load(param("dst").base(), ptx)
    load(param("src").base(), ctx)
    load(param("src").len(), ptx_len)
    load(param("ctr"), ctr_ptr)
    load(param("T"), t_ptr)
    load(param("ks").base(), ks)
    load(param("ks").len(), nr)
    shrq(imm(2), nr)
    decq(nr)
    let bswap_mask = bswap_mask_data()
    let gcm_poly = gcm_poly_data()
    movou(bswap_mask, bswap)
    movou(gcm_poly, poly)
    movou(Mem { t_ptr }, acc0)
    pxor(acc1, acc1)
    pxor(accm, accm)
    movou(Mem { ctr_ptr }, b0)
    movl(Mem { ctr_ptr }.offset(3 * 4), alu_ctr)
    movou(Mem { ks }, t0)
    movl(Mem { ks }.offset(3 * 4), alu_k)
    bswapl(alu_ctr)
    bswapl(alu_k)
    pxor(b0, t0)
    movou(t0, Mem { sp }.offset(0 * 16))
    increment_dec(0, alu_ctr, alu_tmp, alu_k)
    cmpq(ptx_len, imm(128))
    jb(label_ref("gcmAesDecSingles"))
    movou(t0, Mem { sp }.offset(1 * 16))
    increment_dec(1, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(2 * 16))
    increment_dec(2, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(3 * 16))
    increment_dec(3, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(4 * 16))
    increment_dec(4, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(5 * 16))
    increment_dec(5, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(6 * 16))
    increment_dec(6, alu_ctr, alu_tmp, alu_k)
    movou(t0, Mem { sp }.offset(7 * 16))
    increment_dec(7, alu_ctr, alu_tmp, alu_k)
    gcm_aes_dec_octets_loop(p_tbl, ctx, ks, ptx_len, alu_ctr, alu_tmp, alu_k, nr)
    dec_last1(ctx, ptx)
    gcm_aes_dec_end_octets(alu_ctr)
    gcm_aes_dec_singles(p_tbl, ks)
    gcm_aes_dec_singles_loop(p_tbl, ctx, ks, ptx_len, alu_ctr, alu_tmp, alu_k, nr)
    dec_last2(ctx, ptx)
    gcm_aes_dec_tail(p_tbl, ctx, ks, ptx_len, alu_ctr, alu_tmp, alu_k, nr)
    dec_last3()
    store_loop("ptxStoreLoop", b0, ptx, ptx_len)
    gcm_aes_dec_done(t_ptr)
}

function increment_dec(i: integer, alu_ctr: GPPhysical, alu_tmp: GPPhysical, alu_k: GPPhysical) {
    addl(imm(1), alu_ctr)
    movl(alu_ctr, alu_tmp)
    xorl(alu_k, alu_tmp)
    bswapl(alu_tmp)
    movl(alu_tmp, Mem { sp }.offset(3 * 4 + i * 16))
}

function combined_dec_round(i: integer, p_tbl: GPPhysical, ctx: GPPhysical, ks: GPPhysical) {
    movou(Mem { ks }.offset(16 * i), t0)
    aesenc(t0, b0)
    aesenc(t0, b1)
    aesenc(t0, b2)
    aesenc(t0, b3)
    movou(Mem { p_tbl }.offset(16 * i * 2), t1)
    movou(t1, t2)
    aesenc(t0, b4)
    aesenc(t0, b5)
    aesenc(t0, b6)
    aesenc(t0, b7)
    movou(Mem { ctx }.offset(16 * i), t0)
    pshufb(bswap, t0)
    pclmulqdq(imm(0x00), t0, t1)
    pxor(t1, acc0)
    pshufd(imm(78), t0, t1)
    pclmulqdq(imm(0x11), t0, t2)
    pxor(t1, t0)
    pxor(t2, acc1)
    movou(Mem { p_tbl }.offset(16 * (i * 2 + 1)), t2)
    pclmulqdq(imm(0x00), t2, t0)
    pxor(t0, accm)
}

function gcm_aes_dec_octets_loop(p_tbl: GPPhysical, ctx: GPPhysical, ks: GPPhysical, ptx_len: GPPhysical, alu_ctr: GPPhysical, alu_tmp: GPPhysical, alu_k: GPPhysical, nr: GPPhysical) {
    label("gcmAesDecOctetsLoop")
    cmpq(ptx_len, imm(128))
    jb(label_ref("gcmAesDecEndOctets"))
    subq(imm(128), ptx_len)
    movou(Mem { sp }.offset(0 * 16), b0)
    movou(Mem { sp }.offset(1 * 16), b1)
    movou(Mem { sp }.offset(2 * 16), b2)
    movou(Mem { sp }.offset(3 * 16), b3)
    movou(Mem { sp }.offset(4 * 16), b4)
    movou(Mem { sp }.offset(5 * 16), b5)
    movou(Mem { sp }.offset(6 * 16), b6)
    movou(Mem { sp }.offset(7 * 16), b7)
    movou(Mem { ctx }.offset(16 * 0), t0)
    pshufb(bswap, t0)
    pxor(acc0, t0)
    pshufd(imm(78), t0, t1)
    pxor(t0, t1)
    movou(Mem { p_tbl }.offset(16 * 0), acc0)
    movou(Mem { p_tbl }.offset(16 * 1), accm)
    movou(acc0, acc1)
    pclmulqdq(imm(0x00), t1, accm)
    pclmulqdq(imm(0x00), t0, acc0)
    pclmulqdq(imm(0x11), t0, acc1)
    combined_dec_round(1, p_tbl, ctx, ks)
    increment_dec(0, alu_ctr, alu_tmp, alu_k)
    combined_dec_round(2, p_tbl, ctx, ks)
    increment_dec(1, alu_ctr, alu_tmp, alu_k)
    combined_dec_round(3, p_tbl, ctx, ks)
    increment_dec(2, alu_ctr, alu_tmp, alu_k)
    combined_dec_round(4, p_tbl, ctx, ks)
    increment_dec(3, alu_ctr, alu_tmp, alu_k)
    combined_dec_round(5, p_tbl, ctx, ks)
    increment_dec(4, alu_ctr, alu_tmp, alu_k)
    combined_dec_round(6, p_tbl, ctx, ks)
    increment_dec(5, alu_ctr, alu_tmp, alu_k)
    combined_dec_round(7, p_tbl, ctx, ks)
    increment_dec(6, alu_ctr, alu_tmp, alu_k)
    aes_round(8, ks)
    increment_dec(7, alu_ctr, alu_tmp, alu_k)
    pxor(acc0, accm)
    pxor(acc1, accm)
    movou(accm, t0)
    psrldq(imm(8), accm)
    pslldq(imm(8), t0)
    pxor(accm, acc1)
    pxor(t0, acc0)
    reduce_round(acc0)
    aes_round(9, ks)
    reduce_round(acc0)
    pxor(acc1, acc0)
    movou(Mem { ks }.offset(16 * 10), t0)
    cmpq(nr, imm(12))
    jb(label_ref("decLast1"))
    aes_rnd(t0)
    aes_round(11, ks)
    movou(Mem { ks }.offset(16 * 12), t0)
    je(label_ref("decLast1"))
    aes_rnd(t0)
    aes_round(13, ks)
    movou(Mem { ks }.offset(16 * 14), t0)
}

function dec_last1(ctx: GPPhysical, ptx: GPPhysical) {
    label("decLast1")
    aes_rnd_last(t0)
    movou(Mem { ctx }.offset(16 * 0), t0)
    pxor(t0, b0)
    movou(Mem { ctx }.offset(16 * 1), t0)
    pxor(t0, b1)
    movou(Mem { ctx }.offset(16 * 2), t0)
    pxor(t0, b2)
    movou(Mem { ctx }.offset(16 * 3), t0)
    pxor(t0, b3)
    movou(Mem { ctx }.offset(16 * 4), t0)
    pxor(t0, b4)
    movou(Mem { ctx }.offset(16 * 5), t0)
    pxor(t0, b5)
    movou(Mem { ctx }.offset(16 * 6), t0)
    pxor(t0, b6)
    movou(Mem { ctx }.offset(16 * 7), t0)
    pxor(t0, b7)
    movou(b0, Mem { ptx }.offset(16 * 0))
    movou(b1, Mem { ptx }.offset(16 * 1))
    movou(b2, Mem { ptx }.offset(16 * 2))
    movou(b3, Mem { ptx }.offset(16 * 3))
    movou(b4, Mem { ptx }.offset(16 * 4))
    movou(b5, Mem { ptx }.offset(16 * 5))
    movou(b6, Mem { ptx }.offset(16 * 6))
    movou(b7, Mem { ptx }.offset(16 * 7))
    leaq(Mem { ptx }.offset(128), ptx)
    leaq(Mem { ctx }.offset(128), ctx)
    jmp(label_ref("gcmAesDecOctetsLoop"))
}

function gcm_aes_dec_end_octets(alu_ctr: GPPhysical) {
    label("gcmAesDecEndOctets")
    instruction(&ir::Instruction { "SUBQ", [imm(7), alu_ctr] })
}

function gcm_aes_dec_singles(p_tbl: GPPhysical, ks: GPPhysical) {
    label("gcmAesDecSingles")
    movou(Mem { ks }.offset(16 * 1), b1)
    movou(Mem { ks }.offset(16 * 2), b2)
    movou(Mem { ks }.offset(16 * 3), b3)
    movou(Mem { ks }.offset(16 * 4), b4)
    movou(Mem { ks }.offset(16 * 5), b5)
    movou(Mem { ks }.offset(16 * 6), b6)
    movou(Mem { ks }.offset(16 * 7), b7)
    movou(Mem { p_tbl }.offset(16 * 14), t2)
}

function gcm_aes_dec_singles_loop(p_tbl: GPPhysical, ctx: GPPhysical, ks: GPPhysical, ptx_len: GPPhysical, alu_ctr: GPPhysical, alu_tmp: GPPhysical, alu_k: GPPhysical, nr: GPPhysical) {
    label("gcmAesDecSinglesLoop")
    cmpq(ptx_len, imm(16))
    jb(label_ref("gcmAesDecTail"))
    subq(imm(16), ptx_len)
    movou(Mem { ctx }, b0)
    movou(b0, t1)
    pshufb(bswap, b0)
    pxor(acc0, b0)
    movou(t2, acc0)
    movou(t2, acc1)
    movou(Mem { p_tbl }.offset(16 * 15), accm)
    pclmulqdq(imm(0x00), b0, acc0)
    pclmulqdq(imm(0x11), b0, acc1)
    pshufd(imm(78), b0, t0)
    pxor(b0, t0)
    pclmulqdq(imm(0x00), t0, accm)
    pxor(acc0, accm)
    pxor(acc1, accm)
    movou(accm, t0)
    psrldq(imm(8), accm)
    pslldq(imm(8), t0)
    pxor(accm, acc1)
    pxor(t0, acc0)
    reduce_round(acc0)
    reduce_round(acc0)
    pxor(acc1, acc0)
    movou(Mem { sp }.offset(0 * 16), b0)
    increment_dec(0, alu_ctr, alu_tmp, alu_k)
    aesenc(b1, b0)
    aesenc(b2, b0)
    aesenc(b3, b0)
    aesenc(b4, b0)
    aesenc(b5, b0)
    aesenc(b6, b0)
    aesenc(b7, b0)
    movou(Mem { ks }.offset(16 * 8), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 9), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 10), t0)
    cmpq(nr, imm(12))
    jb(label_ref("decLast2"))
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 11), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 12), t0)
    je(label_ref("decLast2"))
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 13), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 14), t0)
}

function dec_last2(ctx: GPPhysical, ptx: GPPhysical) {
    label("decLast2")
    aesenclast(t0, b0)
    pxor(t1, b0)
    movou(b0, Mem { ptx })
    leaq(Mem { ptx }.offset(16 * 1), ptx)
    leaq(Mem { ctx }.offset(16 * 1), ctx)
    jmp(label_ref("gcmAesDecSinglesLoop"))
}

function gcm_aes_dec_tail(p_tbl: GPPhysical, ctx: GPPhysical, ks: GPPhysical, ptx_len: GPPhysical, alu_ctr: GPPhysical, alu_tmp: GPPhysical, alu_k: GPPhysical, nr: GPPhysical) {
    label("gcmAesDecTail")
    testq(ptx_len, ptx_len)
    je(label_ref("gcmAesDecDone"))
    let tail_len = gp64()
    movq(ptx_len, tail_len)
    leaq(Mem { ctx, ptx_len, 1 }.offset(-1), ctx)
    pxor(b0, b0)
    load_loop("ctxLoadLoop", b0, ctx, tail_len)
    movou(b0, t1)
    pshufb(bswap, b0)
    pxor(acc0, b0)
    movou(Mem { p_tbl }.offset(16 * 14), acc0)
    movou(Mem { p_tbl }.offset(16 * 15), accm)
    movou(acc0, acc1)
    pclmulqdq(imm(0x00), b0, acc0)
    pclmulqdq(imm(0x11), b0, acc1)
    pshufd(imm(78), b0, t0)
    pxor(b0, t0)
    pclmulqdq(imm(0x00), t0, accm)
    pxor(acc0, accm)
    pxor(acc1, accm)
    movou(accm, t0)
    psrldq(imm(8), accm)
    pslldq(imm(8), t0)
    pxor(accm, acc1)
    pxor(t0, acc0)
    reduce_round(acc0)
    reduce_round(acc0)
    pxor(acc1, acc0)
    movou(Mem { sp }.offset(0 * 16), b0)
    increment_dec(0, alu_ctr, alu_tmp, alu_k)
    aesenc(b1, b0)
    aesenc(b2, b0)
    aesenc(b3, b0)
    aesenc(b4, b0)
    aesenc(b5, b0)
    aesenc(b6, b0)
    aesenc(b7, b0)
    movou(Mem { ks }.offset(16 * 8), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 9), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 10), t0)
    cmpq(nr, imm(12))
    jb(label_ref("decLast3"))
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 11), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 12), t0)
    je(label_ref("decLast3"))
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 13), t0)
    aesenc(t0, b0)
    movou(Mem { ks }.offset(16 * 14), t0)
}

function dec_last3() {
    label("decLast3")
    aesenclast(t0, b0)
    pxor(t1, b0)
}

// store_loop stores the low count bytes of src at dst, one byte at a time, to
// avoid writing past the end of a partial block. It clobbers src, dst, and
// count.
function store_loop(label: string, src: VecPhysical, dst: Register, count: Register) {
    label(label)
    pextrb(imm(0), src, Mem { dst })
    psrldq(imm(1), src)
    leaq(Mem { dst }.offset(1), dst)
    decq(count)
    jne(label_ref(label))
}

function gcm_aes_dec_done(t_ptr: GPPhysical) {
    label("gcmAesDecDone")
    movou(acc0, Mem { t_ptr })
    ret()
}

let mutable bswap_mask_data_ptr: &Mem = any::zero()

let mutable gcm_poly_data_ptr: &Mem = any::zero()

let mutable and_mask_data_ptr: &Mem = any::zero()

function bswap_mask_data() -> Mem {
    if bswap_mask_data_ptr != nil {
        return *bswap_mask_data_ptr
    }
    let mutable bswap_mask = globl("bswapMask", noptr | rodata)
    bswap_mask_data_ptr = &bswap_mask
    data(0x00, u64(0x08090a0b0c0d0e0f))
    data(0x08, u64(0x0001020304050607))
    return bswap_mask
}

function gcm_poly_data() -> Mem {
    if gcm_poly_data_ptr != nil {
        return *gcm_poly_data_ptr
    }
    let mutable gcm_poly = globl("gcmPoly", noptr | rodata)
    gcm_poly_data_ptr = &gcm_poly
    data(0x00, u64(0x0000000000000001))
    data(0x08, u64(0xc200000000000000))
    return gcm_poly
}

let and_mask_k: [uint64; 30] = [
    0x00000000000000ff, 0x0000000000000000, 0x000000000000ffff, 0x0000000000000000,
    0x0000000000ffffff, 0x0000000000000000, 0x00000000ffffffff, 0x0000000000000000,
    0x000000ffffffffff, 0x0000000000000000, 0x0000ffffffffffff, 0x0000000000000000,
    0x00ffffffffffffff, 0x0000000000000000, 0xffffffffffffffff, 0x0000000000000000,
    0xffffffffffffffff, 0x00000000000000ff, 0xffffffffffffffff, 0x000000000000ffff,
    0xffffffffffffffff, 0x0000000000ffffff, 0xffffffffffffffff, 0x00000000ffffffff,
    0xffffffffffffffff, 0x000000ffffffffff, 0xffffffffffffffff, 0x0000ffffffffffff,
    0xffffffffffffffff, 0x00ffffffffffffff
]

function and_mask_data() -> Mem {
    if and_mask_data_ptr != nil {
        return *and_mask_data_ptr
    }
    let mutable and_mask = globl("andMask", noptr | rodata)
    and_mask_data_ptr = &and_mask
    for (i, k) in and_mask_k {
        data(i * 8, u64(k))
    }
    return and_mask
}
