// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_linux_riscv64.go
module runtime

import internal.goarch
import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Sigcontext {
    return &(c.ctxt as &Ucontext).uc_mcontext
}

function (mutable c: &Sigctxt).ra() -> uint64 {
    return c.regs().sc_regs.ra
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().sc_regs.sp
}

function (mutable c: &Sigctxt).gp() -> uint64 {
    return c.regs().sc_regs.gp
}

function (mutable c: &Sigctxt).tp() -> uint64 {
    return c.regs().sc_regs.tp
}

function (mutable c: &Sigctxt).t0() -> uint64 {
    return c.regs().sc_regs.t0
}

function (mutable c: &Sigctxt).t1() -> uint64 {
    return c.regs().sc_regs.t1
}

function (mutable c: &Sigctxt).t2() -> uint64 {
    return c.regs().sc_regs.t2
}

function (mutable c: &Sigctxt).s0() -> uint64 {
    return c.regs().sc_regs.s0
}

function (mutable c: &Sigctxt).s1() -> uint64 {
    return c.regs().sc_regs.s1
}

function (mutable c: &Sigctxt).a0() -> uint64 {
    return c.regs().sc_regs.a0
}

function (mutable c: &Sigctxt).a1() -> uint64 {
    return c.regs().sc_regs.a1
}

function (mutable c: &Sigctxt).a2() -> uint64 {
    return c.regs().sc_regs.a2
}

function (mutable c: &Sigctxt).a3() -> uint64 {
    return c.regs().sc_regs.a3
}

function (mutable c: &Sigctxt).a4() -> uint64 {
    return c.regs().sc_regs.a4
}

function (mutable c: &Sigctxt).a5() -> uint64 {
    return c.regs().sc_regs.a5
}

function (mutable c: &Sigctxt).a6() -> uint64 {
    return c.regs().sc_regs.a6
}

function (mutable c: &Sigctxt).a7() -> uint64 {
    return c.regs().sc_regs.a7
}

function (mutable c: &Sigctxt).s2() -> uint64 {
    return c.regs().sc_regs.s2
}

function (mutable c: &Sigctxt).s3() -> uint64 {
    return c.regs().sc_regs.s3
}

function (mutable c: &Sigctxt).s4() -> uint64 {
    return c.regs().sc_regs.s4
}

function (mutable c: &Sigctxt).s5() -> uint64 {
    return c.regs().sc_regs.s5
}

function (mutable c: &Sigctxt).s6() -> uint64 {
    return c.regs().sc_regs.s6
}

function (mutable c: &Sigctxt).s7() -> uint64 {
    return c.regs().sc_regs.s7
}

function (mutable c: &Sigctxt).s8() -> uint64 {
    return c.regs().sc_regs.s8
}

function (mutable c: &Sigctxt).s9() -> uint64 {
    return c.regs().sc_regs.s9
}

function (mutable c: &Sigctxt).s10() -> uint64 {
    return c.regs().sc_regs.s10
}

function (mutable c: &Sigctxt).s11() -> uint64 {
    return c.regs().sc_regs.s11
}

function (mutable c: &Sigctxt).t3() -> uint64 {
    return c.regs().sc_regs.t3
}

function (mutable c: &Sigctxt).t4() -> uint64 {
    return c.regs().sc_regs.t4
}

function (mutable c: &Sigctxt).t5() -> uint64 {
    return c.regs().sc_regs.t5
}

function (mutable c: &Sigctxt).t6() -> uint64 {
    return c.regs().sc_regs.t6
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().sc_regs.pc
}

function (c: &Sigctxt).sigcode() -> uint32 {
    return c.info.siginfo_fields.si_code as uint32
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.siginfo_fields.si_addr
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().sc_regs.pc = x
}

function (mutable c: &Sigctxt).set_ra(x: uint64) {
    c.regs().sc_regs.ra = x
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().sc_regs.sp = x
}

function (mutable c: &Sigctxt).set_gp(x: uint64) {
    c.regs().sc_regs.gp = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.siginfo_fields.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint64) {
    *(add(c.info as unsafe::Pointer, 2 * goarch::PTR_SIZE) as &uintptr) = x as uintptr
}
