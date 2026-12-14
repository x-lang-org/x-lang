// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_freebsd_riscv64.go
module runtime

import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Mcontext {
    return &(c.ctxt as &Ucontext).uc_mcontext
}

function (mutable c: &Sigctxt).ra() -> uint64 {
    return c.regs().mc_gpregs.gp_ra
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().mc_gpregs.gp_sp
}

function (mutable c: &Sigctxt).gp() -> uint64 {
    return c.regs().mc_gpregs.gp_gp
}

function (mutable c: &Sigctxt).tp() -> uint64 {
    return c.regs().mc_gpregs.gp_tp
}

function (mutable c: &Sigctxt).t0() -> uint64 {
    return c.regs().mc_gpregs.gp_t[0]
}

function (mutable c: &Sigctxt).t1() -> uint64 {
    return c.regs().mc_gpregs.gp_t[1]
}

function (mutable c: &Sigctxt).t2() -> uint64 {
    return c.regs().mc_gpregs.gp_t[2]
}

function (mutable c: &Sigctxt).s0() -> uint64 {
    return c.regs().mc_gpregs.gp_s[0]
}

function (mutable c: &Sigctxt).s1() -> uint64 {
    return c.regs().mc_gpregs.gp_s[1]
}

function (mutable c: &Sigctxt).a0() -> uint64 {
    return c.regs().mc_gpregs.gp_a[0]
}

function (mutable c: &Sigctxt).a1() -> uint64 {
    return c.regs().mc_gpregs.gp_a[1]
}

function (mutable c: &Sigctxt).a2() -> uint64 {
    return c.regs().mc_gpregs.gp_a[2]
}

function (mutable c: &Sigctxt).a3() -> uint64 {
    return c.regs().mc_gpregs.gp_a[3]
}

function (mutable c: &Sigctxt).a4() -> uint64 {
    return c.regs().mc_gpregs.gp_a[4]
}

function (mutable c: &Sigctxt).a5() -> uint64 {
    return c.regs().mc_gpregs.gp_a[5]
}

function (mutable c: &Sigctxt).a6() -> uint64 {
    return c.regs().mc_gpregs.gp_a[6]
}

function (mutable c: &Sigctxt).a7() -> uint64 {
    return c.regs().mc_gpregs.gp_a[7]
}

function (mutable c: &Sigctxt).s2() -> uint64 {
    return c.regs().mc_gpregs.gp_s[2]
}

function (mutable c: &Sigctxt).s3() -> uint64 {
    return c.regs().mc_gpregs.gp_s[3]
}

function (mutable c: &Sigctxt).s4() -> uint64 {
    return c.regs().mc_gpregs.gp_s[4]
}

function (mutable c: &Sigctxt).s5() -> uint64 {
    return c.regs().mc_gpregs.gp_s[5]
}

function (mutable c: &Sigctxt).s6() -> uint64 {
    return c.regs().mc_gpregs.gp_s[6]
}

function (mutable c: &Sigctxt).s7() -> uint64 {
    return c.regs().mc_gpregs.gp_s[7]
}

function (mutable c: &Sigctxt).s8() -> uint64 {
    return c.regs().mc_gpregs.gp_s[8]
}

function (mutable c: &Sigctxt).s9() -> uint64 {
    return c.regs().mc_gpregs.gp_s[9]
}

function (mutable c: &Sigctxt).s10() -> uint64 {
    return c.regs().mc_gpregs.gp_s[10]
}

function (mutable c: &Sigctxt).s11() -> uint64 {
    return c.regs().mc_gpregs.gp_s[11]
}

function (mutable c: &Sigctxt).t3() -> uint64 {
    return c.regs().mc_gpregs.gp_t[3]
}

function (mutable c: &Sigctxt).t4() -> uint64 {
    return c.regs().mc_gpregs.gp_t[4]
}

function (mutable c: &Sigctxt).t5() -> uint64 {
    return c.regs().mc_gpregs.gp_t[5]
}

function (mutable c: &Sigctxt).t6() -> uint64 {
    return c.regs().mc_gpregs.gp_t[6]
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().mc_gpregs.gp_sepc
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.si_code as uint64
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.si_addr
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().mc_gpregs.gp_sepc = x
}

function (mutable c: &Sigctxt).set_ra(x: uint64) {
    c.regs().mc_gpregs.gp_ra = x
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().mc_gpregs.gp_sp = x
}

function (mutable c: &Sigctxt).set_gp(x: uint64) {
    c.regs().mc_gpregs.gp_gp = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint64) {
    c.info.si_code = x as int32
}

function (mutable c: &Sigctxt).set_sigaddr(x: uint64) {
    c.info.si_addr = x
}
