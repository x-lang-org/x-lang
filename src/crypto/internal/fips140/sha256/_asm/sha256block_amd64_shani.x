// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/sha256/_asm/sha256block_amd64_shani.go
module main

import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

function block_shani() {
    implement("blockSHANI")
    load(param("dig"), digest_ptr)
    load(param("p").base(), data_ptr)
    load(param("p").len(), num_bytes_inner)
    shrq(imm(6), num_bytes_inner)
    shlq(imm(6), num_bytes_inner)
    cmpq(num_bytes_inner, imm(0))
    jeq(label_ref("done"))
    addq(data_ptr, num_bytes_inner)
    vmovdqu(Mem { base: digest_ptr }.offset(0 * 16), state0)
    vmovdqu(Mem { base: digest_ptr }.offset(1 * 16), state1)
    pshufd(imm(0xb1), state0, state0)
    pshufd(imm(0x1b), state1, state1)
    vmovdqa(state0, m4)
    palignr(imm(8), state1, state0)
    pblendw(imm(0xf0), m4, state1)
    let flip_mask = flip_mask_data()
    vmovdqa(flip_mask, shuf_mask)
    leaq(k256_data(), sha256_constants)
    round_loop()
    done()
}

function round_loop() {
    label("roundLoop")
    comment("save hash values for addition after rounds")
    vmovdqa(state0, abef_save)
    vmovdqa(state1, cdgh_save)
    comment("do rounds 0-59")
    rounds0to11(m0, nil, 0, nop)
    rounds0to11(m1, m0, 1, sha256msg1)
    rounds0to11(m2, m1, 2, sha256msg1)
    vmovdqu(Mem { base: data_ptr }.offset(3 * 16), msg)
    pshufb(shuf_mask, msg)
    rounds12to59(m3, 3, m2, m0, sha256msg1, vmovrev)
    rounds12to59(m0, 4, m3, m1, sha256msg1, vmov)
    rounds12to59(m1, 5, m0, m2, sha256msg1, vmov)
    rounds12to59(m2, 6, m1, m3, sha256msg1, vmov)
    rounds12to59(m3, 7, m2, m0, sha256msg1, vmov)
    rounds12to59(m0, 8, m3, m1, sha256msg1, vmov)
    rounds12to59(m1, 9, m0, m2, sha256msg1, vmov)
    rounds12to59(m2, 10, m1, m3, sha256msg1, vmov)
    rounds12to59(m3, 11, m2, m0, sha256msg1, vmov)
    rounds12to59(m0, 12, m3, m1, sha256msg1, vmov)
    rounds12to59(m1, 13, m0, m2, nop, vmov)
    rounds12to59(m2, 14, m1, m3, nop, vmov)
    comment("do rounds 60-63")
    vmovdqa(m3, msg)
    paddd(Mem { base: sha256_constants }.offset(15 * 32), msg)
    sha256_rnds2(msg, state0, state1)
    pshufd(imm(0x0e), msg, msg)
    sha256_rnds2(msg, state1, state0)
    comment("add current hash values with previously saved")
    paddd(abef_save, state0)
    paddd(cdgh_save, state1)
    comment("advance data pointer; loop until buffer empty")
    addq(imm(64), data_ptr)
    cmpq(num_bytes_inner, data_ptr)
    jne(label_ref("roundLoop"))
    comment("write hash values back in the correct order")
    pshufd(imm(0x1b), state0, state0)
    pshufd(imm(0xb1), state1, state1)
    vmovdqa(state0, m4)
    pblendw(imm(0xf0), state1, state0)
    palignr(imm(8), m4, state1)
    vmovdqu(state0, Mem { base: digest_ptr }.offset(0 * 16))
    vmovdqu(state1, Mem { base: digest_ptr }.offset(1 * 16))
}

function done() {
    label("done")
    ret()
}

let digest_ptr: GPPhysical = rdi

let data_ptr = rsi

let num_bytes_inner = rdx

let sha256_constants = rax

let msg: VecPhysical = x0

let state0 = x1

let state1 = x2

let m0 = x3

let m1 = x4

let m2 = x5

let m3 = x6

let m4 = x7

let shuf_mask = x8

let abef_save = x9

let cdgh_save = x10

// nop instead of final SHA256MSG1 for first and last few rounds
function nop(m: VecPhysical, a: VecPhysical) {
}

// final SHA256MSG1 for middle rounds that require it
function sha256msg1(m: VecPhysical, a: VecPhysical) {
    sha256_msg1(m, a)
}

// msg copy for all but rounds 12-15
function vmov(a: VecPhysical, b: VecPhysical) {
    vmovdqa(a, b)
}

// reverse copy for rounds 12-15
function vmovrev(a: VecPhysical, b: VecPhysical) {
    vmovdqa(b, a)
}

export type VecFunc = (VecPhysical, VecPhysical) -> unit

// sha rounds 0 to 11
// identical with the exception of the final msg op
// which is replaced with a nop for rounds where it is not needed
// refer to Gulley, et al for more information
function rounds0to11(m: VecPhysical, a: VecPhysical, c: integer, sha256msg1: VecFunc) {
    vmovdqu(Mem { base: data_ptr }.offset(c * 16), msg)
    pshufb(shuf_mask, msg)
    vmovdqa(msg, m)
    paddd(Mem { base: sha256_constants }.offset(c * 32), msg)
    sha256_rnds2(msg, state0, state1)
    pshufd(u8(0x0e), msg, msg)
    sha256_rnds2(msg, state1, state0)
    sha256msg1(m, a)
}

// sha rounds 12 to 59
// identical with the exception of the final msg op
// and the reverse copy(m,msg) in round 12 which is required
// after the last data load
// refer to Gulley, et al for more information
function rounds12to59(m: VecPhysical, c: integer, a: VecPhysical, t: VecPhysical, sha256msg1: VecFunc, movop: VecFunc) {
    movop(m, msg)
    paddd(Mem { base: sha256_constants }.offset(c * 32), msg)
    sha256_rnds2(msg, state0, state1)
    vmovdqa(m, m4)
    palignr(imm(4), a, m4)
    paddd(m4, t)
    sha256_msg2(m, t)
    pshufd(imm(0x0e), msg, msg)
    sha256_rnds2(msg, state1, state0)
    sha256msg1(m, a)
}
