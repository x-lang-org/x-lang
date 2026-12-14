// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_openbsd_riscv64.go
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
    return c.ctxt as &Sigcontext
}

function (mutable c: &Sigctxt).ra() -> uint64 {
    return c.regs().sc_ra as uint64
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().sc_sp as uint64
}

function (mutable c: &Sigctxt).gp() -> uint64 {
    return c.regs().sc_gp as uint64
}

function (mutable c: &Sigctxt).tp() -> uint64 {
    return c.regs().sc_tp as uint64
}

function (mutable c: &Sigctxt).t0() -> uint64 {
    return c.regs().sc_t[0] as uint64
}

function (mutable c: &Sigctxt).t1() -> uint64 {
    return c.regs().sc_t[1] as uint64
}

function (mutable c: &Sigctxt).t2() -> uint64 {
    return c.regs().sc_t[2] as uint64
}

function (mutable c: &Sigctxt).s0() -> uint64 {
    return c.regs().sc_s[0] as uint64
}

function (mutable c: &Sigctxt).s1() -> uint64 {
    return c.regs().sc_s[1] as uint64
}

function (mutable c: &Sigctxt).a0() -> uint64 {
    return c.regs().sc_a[0] as uint64
}

function (mutable c: &Sigctxt).a1() -> uint64 {
    return c.regs().sc_a[1] as uint64
}

function (mutable c: &Sigctxt).a2() -> uint64 {
    return c.regs().sc_a[2] as uint64
}

function (mutable c: &Sigctxt).a3() -> uint64 {
    return c.regs().sc_a[3] as uint64
}

function (mutable c: &Sigctxt).a4() -> uint64 {
    return c.regs().sc_a[4] as uint64
}

function (mutable c: &Sigctxt).a5() -> uint64 {
    return c.regs().sc_a[5] as uint64
}

function (mutable c: &Sigctxt).a6() -> uint64 {
    return c.regs().sc_a[6] as uint64
}

function (mutable c: &Sigctxt).a7() -> uint64 {
    return c.regs().sc_a[7] as uint64
}

function (mutable c: &Sigctxt).s2() -> uint64 {
    return c.regs().sc_s[2] as uint64
}

function (mutable c: &Sigctxt).s3() -> uint64 {
    return c.regs().sc_s[3] as uint64
}

function (mutable c: &Sigctxt).s4() -> uint64 {
    return c.regs().sc_s[4] as uint64
}

function (mutable c: &Sigctxt).s5() -> uint64 {
    return c.regs().sc_s[5] as uint64
}

function (mutable c: &Sigctxt).s6() -> uint64 {
    return c.regs().sc_s[6] as uint64
}

function (mutable c: &Sigctxt).s7() -> uint64 {
    return c.regs().sc_s[7] as uint64
}

function (mutable c: &Sigctxt).s8() -> uint64 {
    return c.regs().sc_s[8] as uint64
}

function (mutable c: &Sigctxt).s9() -> uint64 {
    return c.regs().sc_s[9] as uint64
}

function (mutable c: &Sigctxt).s10() -> uint64 {
    return c.regs().sc_s[10] as uint64
}

function (mutable c: &Sigctxt).s11() -> uint64 {
    return c.regs().sc_s[11] as uint64
}

function (mutable c: &Sigctxt).t3() -> uint64 {
    return c.regs().sc_t[3] as uint64
}

function (mutable c: &Sigctxt).t4() -> uint64 {
    return c.regs().sc_t[4] as uint64
}

function (mutable c: &Sigctxt).t5() -> uint64 {
    return c.regs().sc_t[5] as uint64
}

function (mutable c: &Sigctxt).t6() -> uint64 {
    return c.regs().sc_t[6] as uint64
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().sc_sepc as uint64
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.si_code as uint64
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return *(add(c.info as unsafe::Pointer, 2 * goarch::PTR_SIZE) as &uint64)
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().sc_sepc = x as uintptr
}

function (mutable c: &Sigctxt).set_ra(x: uint64) {
    c.regs().sc_ra = x as uintptr
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().sc_sp = x as uintptr
}

function (mutable c: &Sigctxt).set_gp(x: uint64) {
    c.regs().sc_gp = x as uintptr
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint64) {
    *(add(c.info as unsafe::Pointer, 2 * goarch::PTR_SIZE) as &uintptr) = x as uintptr
}
