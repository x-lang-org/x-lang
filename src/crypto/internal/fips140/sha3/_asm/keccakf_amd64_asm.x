// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This code was translated into a form compatible with 6a from the public
// domain sources at https://github.com/gvanas/KeccakCodePackage

// Translated from go1.27.5 src/crypto/internal/fips140/sha3/_asm/keccakf_amd64_asm.go
module main

import os
import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

// Round Constants for use in the ι step.
export let round_constants: [uint64; 24] = [
    0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000,
    0x000000000000808B, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
    0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
    0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003,
    0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
    0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008
]

// Temporary registers
let r_t1: GPPhysical = rax

// Round vars
let rp_state = Mem { rdi }

let rp_stack = Mem { rsp }

let r_da = rbx

let r_de = rcx

let r_di = rdx

let r_do = r8

let r_du = r9

let r_ba = r10

let r_be = r11

let r_bi = r12

let r_bo = r13

let r_bu = r14

let r_ca = rsi

let r_ce = rbp

let r_ci = r_bi

let r_co = r_bo

let r_cu = r15

const BA = 0

const BE = 8

const BI = 16

const BO = 24

const BU = 32

const GA = 40

const GE = 48

const GI = 56

const GO = 64

const GU = 72

const KA = 80

const KE = 88

const KI = 96

const KO = 104

const KU = 112

const MA = 120

const ME = 128

const MI = 136

const MO = 144

const MU = 152

const SA = 160

const SE = 168

const SI = 176

const SO = 184

const SU = 192

function main() {
    os::setenv("GOOS", "linux")
    os::setenv("GOARCH", "amd64")
    package("crypto/internal/fips140/sha3")
    constraint_expr("!purego")
    keccak_f1600()
    generate()
}

export function movq_rbi_rce() {
    movq(r_bi, r_ce)
}

export function xorq_rt1_rca() {
    xorq(r_t1, r_ca)
}

export function xorq_rt1_rce() {
    xorq(r_t1, r_ce)
}

export function xorq_rba_rcu() {
    xorq(r_ba, r_cu)
}

export function xorq_rbe_rcu() {
    xorq(r_be, r_cu)
}

export function xorq_rdu_rcu() {
    xorq(r_du, r_cu)
}

export function xorq_rda_rca() {
    xorq(r_da, r_ca)
}

export function xorq_rde_rce() {
    xorq(r_de, r_ce)
}

export type ArgMacro = () -> unit

function m_keccak_round(i_state: Mem, o_state: Mem, rc: U64, b_rbi_rce: ArgMacro, g_rt1_rca: ArgMacro, g_rt1_rce: ArgMacro, g_rba_rcu: ArgMacro, k_rt1_rca: ArgMacro, k_rt1_rce: ArgMacro, k_rba_rcu: ArgMacro, m_rt1_rca: ArgMacro, m_rt1_rce: ArgMacro, m_rbe_rcu: ArgMacro, s_rdu_rcu: ArgMacro, s_rda_rca: ArgMacro, s_rde_rce: ArgMacro) {
    comment("Prepare round")
    movq(r_ce, r_da)
    rolq(imm(1), r_da)
    movq(i_state.offset(BI), r_ci)
    xorq(i_state.offset(GI), r_di)
    xorq(r_cu, r_da)
    xorq(i_state.offset(KI), r_ci)
    xorq(i_state.offset(MI), r_di)
    xorq(r_di, r_ci)
    movq(r_ci, r_de)
    rolq(imm(1), r_de)
    movq(i_state.offset(BO), r_co)
    xorq(i_state.offset(GO), r_do)
    xorq(r_ca, r_de)
    xorq(i_state.offset(KO), r_co)
    xorq(i_state.offset(MO), r_do)
    xorq(r_do, r_co)
    movq(r_co, r_di)
    rolq(imm(1), r_di)
    movq(r_cu, r_do)
    xorq(r_ce, r_di)
    rolq(imm(1), r_do)
    movq(r_ca, r_du)
    xorq(r_ci, r_do)
    rolq(imm(1), r_du)
    comment("Result b")
    movq(i_state.offset(BA), r_ba)
    movq(i_state.offset(GE), r_be)
    xorq(r_co, r_du)
    movq(i_state.offset(KI), r_bi)
    movq(i_state.offset(MO), r_bo)
    movq(i_state.offset(SU), r_bu)
    xorq(r_de, r_be)
    rolq(imm(44), r_be)
    xorq(r_di, r_bi)
    xorq(r_da, r_ba)
    rolq(imm(43), r_bi)
    movq(r_be, r_ca)
    movq(rc, r_t1)
    orq(r_bi, r_ca)
    xorq(r_ba, r_t1)
    xorq(r_t1, r_ca)
    movq(r_ca, o_state.offset(BA))
    xorq(r_du, r_bu)
    rolq(imm(14), r_bu)
    movq(r_ba, r_cu)
    andq(r_be, r_cu)
    xorq(r_bu, r_cu)
    movq(r_cu, o_state.offset(BU))
    xorq(r_do, r_bo)
    rolq(imm(21), r_bo)
    movq(r_bo, r_t1)
    andq(r_bu, r_t1)
    xorq(r_bi, r_t1)
    movq(r_t1, o_state.offset(BI))
    notq(r_bi)
    orq(r_ba, r_bu)
    orq(r_bo, r_bi)
    xorq(r_bo, r_bu)
    xorq(r_be, r_bi)
    movq(r_bu, o_state.offset(BO))
    movq(r_bi, o_state.offset(BE))
    b_rbi_rce()
    comment("Result g")
    movq(i_state.offset(GU), r_be)
    xorq(r_du, r_be)
    movq(i_state.offset(KA), r_bi)
    rolq(imm(20), r_be)
    xorq(r_da, r_bi)
    rolq(imm(3), r_bi)
    movq(i_state.offset(BO), r_ba)
    movq(r_be, r_t1)
    orq(r_bi, r_t1)
    xorq(r_do, r_ba)
    movq(i_state.offset(ME), r_bo)
    movq(i_state.offset(SI), r_bu)
    rolq(imm(28), r_ba)
    xorq(r_ba, r_t1)
    movq(r_t1, o_state.offset(GA))
    g_rt1_rca()
    xorq(r_de, r_bo)
    rolq(imm(45), r_bo)
    movq(r_bi, r_t1)
    andq(r_bo, r_t1)
    xorq(r_be, r_t1)
    movq(r_t1, o_state.offset(GE))
    g_rt1_rce()
    xorq(r_di, r_bu)
    rolq(imm(61), r_bu)
    movq(r_bu, r_t1)
    orq(r_ba, r_t1)
    xorq(r_bo, r_t1)
    movq(r_t1, o_state.offset(GO))
    andq(r_be, r_ba)
    xorq(r_bu, r_ba)
    movq(r_ba, o_state.offset(GU))
    notq(r_bu)
    g_rba_rcu()
    orq(r_bu, r_bo)
    xorq(r_bi, r_bo)
    movq(r_bo, o_state.offset(GI))
    comment("Result k")
    movq(i_state.offset(BE), r_ba)
    movq(i_state.offset(GI), r_be)
    movq(i_state.offset(KO), r_bi)
    movq(i_state.offset(MU), r_bo)
    movq(i_state.offset(SA), r_bu)
    xorq(r_di, r_be)
    rolq(imm(6), r_be)
    xorq(r_do, r_bi)
    rolq(imm(25), r_bi)
    movq(r_be, r_t1)
    orq(r_bi, r_t1)
    xorq(r_de, r_ba)
    rolq(imm(1), r_ba)
    xorq(r_ba, r_t1)
    movq(r_t1, o_state.offset(KA))
    k_rt1_rca()
    xorq(r_du, r_bo)
    rolq(imm(8), r_bo)
    movq(r_bi, r_t1)
    andq(r_bo, r_t1)
    xorq(r_be, r_t1)
    movq(r_t1, o_state.offset(KE))
    k_rt1_rce()
    xorq(r_da, r_bu)
    rolq(imm(18), r_bu)
    notq(r_bo)
    movq(r_bo, r_t1)
    andq(r_bu, r_t1)
    xorq(r_bi, r_t1)
    movq(r_t1, o_state.offset(KI))
    movq(r_bu, r_t1)
    orq(r_ba, r_t1)
    xorq(r_bo, r_t1)
    movq(r_t1, o_state.offset(KO))
    andq(r_be, r_ba)
    xorq(r_bu, r_ba)
    movq(r_ba, o_state.offset(KU))
    k_rba_rcu()
    comment("Result m")
    movq(i_state.offset(GA), r_be)
    xorq(r_da, r_be)
    movq(i_state.offset(KE), r_bi)
    rolq(imm(36), r_be)
    xorq(r_de, r_bi)
    movq(i_state.offset(BU), r_ba)
    rolq(imm(10), r_bi)
    movq(r_be, r_t1)
    movq(i_state.offset(MI), r_bo)
    andq(r_bi, r_t1)
    xorq(r_du, r_ba)
    movq(i_state.offset(SO), r_bu)
    rolq(imm(27), r_ba)
    xorq(r_ba, r_t1)
    movq(r_t1, o_state.offset(MA))
    m_rt1_rca()
    xorq(r_di, r_bo)
    rolq(imm(15), r_bo)
    movq(r_bi, r_t1)
    orq(r_bo, r_t1)
    xorq(r_be, r_t1)
    movq(r_t1, o_state.offset(ME))
    m_rt1_rce()
    xorq(r_do, r_bu)
    rolq(imm(56), r_bu)
    notq(r_bo)
    movq(r_bo, r_t1)
    orq(r_bu, r_t1)
    xorq(r_bi, r_t1)
    movq(r_t1, o_state.offset(MI))
    orq(r_ba, r_be)
    xorq(r_bu, r_be)
    movq(r_be, o_state.offset(MU))
    andq(r_ba, r_bu)
    xorq(r_bo, r_bu)
    movq(r_bu, o_state.offset(MO))
    m_rbe_rcu()
    comment("Result s")
    movq(i_state.offset(BI), r_ba)
    movq(i_state.offset(GO), r_be)
    movq(i_state.offset(KU), r_bi)
    xorq(r_di, r_ba)
    movq(i_state.offset(MA), r_bo)
    rolq(imm(62), r_ba)
    xorq(r_do, r_be)
    movq(i_state.offset(SE), r_bu)
    rolq(imm(55), r_be)
    xorq(r_du, r_bi)
    movq(r_ba, r_du)
    xorq(r_de, r_bu)
    rolq(imm(2), r_bu)
    andq(r_be, r_du)
    xorq(r_bu, r_du)
    movq(r_du, o_state.offset(SU))
    rolq(imm(39), r_bi)
    s_rdu_rcu()
    notq(r_be)
    xorq(r_da, r_bo)
    movq(r_be, r_da)
    andq(r_bi, r_da)
    xorq(r_ba, r_da)
    movq(r_da, o_state.offset(SA))
    s_rda_rca()
    rolq(imm(41), r_bo)
    movq(r_bi, r_de)
    orq(r_bo, r_de)
    xorq(r_be, r_de)
    movq(r_de, o_state.offset(SE))
    s_rde_rce()
    movq(r_bo, r_di)
    movq(r_bu, r_do)
    andq(r_bu, r_di)
    orq(r_ba, r_do)
    xorq(r_bi, r_di)
    xorq(r_bo, r_do)
    movq(r_di, o_state.offset(SI))
    movq(r_do, o_state.offset(SO))
}

// keccak_f1600 applies the Keccak permutation to a 1600b-wide
// state represented as a slice of 25 uint64s.
function keccak_f1600() {
    implement("keccakF1600")
    alloc_local(200)
    load(param("a"), rp_state.base)
    comment("Convert the user state into an internal state")
    notq(rp_state.offset(BE))
    notq(rp_state.offset(BI))
    notq(rp_state.offset(GO))
    notq(rp_state.offset(KI))
    notq(rp_state.offset(MI))
    notq(rp_state.offset(SA))
    comment("Execute the KeccakF permutation")
    movq(rp_state.offset(BA), r_ca)
    movq(rp_state.offset(BE), r_ce)
    movq(rp_state.offset(BU), r_cu)
    xorq(rp_state.offset(GA), r_ca)
    xorq(rp_state.offset(GE), r_ce)
    xorq(rp_state.offset(GU), r_cu)
    xorq(rp_state.offset(KA), r_ca)
    xorq(rp_state.offset(KE), r_ce)
    xorq(rp_state.offset(KU), r_cu)
    xorq(rp_state.offset(MA), r_ca)
    xorq(rp_state.offset(ME), r_ce)
    xorq(rp_state.offset(MU), r_cu)
    xorq(rp_state.offset(SA), r_ca)
    xorq(rp_state.offset(SE), r_ce)
    movq(rp_state.offset(SI), r_di)
    movq(rp_state.offset(SO), r_do)
    xorq(rp_state.offset(SU), r_cu)
    for (i, rc) in round_constants[..<round_constants.length() - 1] {
        let mutable i_state: Mem = any::zero()
        let mutable o_state: Mem = any::zero()
        if i % 2 == 0 {
            (i_state, o_state) = (rp_state, rp_stack)
        } else {
            (i_state, o_state) = (rp_stack, rp_state)
        }
        m_keccak_round(i_state, o_state, u64(rc), movq_rbi_rce, xorq_rt1_rca, xorq_rt1_rce, xorq_rba_rcu, xorq_rt1_rca, xorq_rt1_rce, xorq_rba_rcu, xorq_rt1_rca, xorq_rt1_rce, xorq_rbe_rcu, xorq_rdu_rcu, xorq_rda_rca, xorq_rde_rce)
    }
    m_keccak_round(rp_stack, rp_state, u64(round_constants[round_constants.length() - 1]), nop, nop, nop, nop, nop, nop, nop, nop, nop, nop, nop, nop, nop)
    comment("Revert the internal state to the user state")
    notq(rp_state.offset(BE))
    notq(rp_state.offset(BI))
    notq(rp_state.offset(GO))
    notq(rp_state.offset(KI))
    notq(rp_state.offset(MI))
    notq(rp_state.offset(SA))
    ret()
}
