// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_openbsd_amd64.go
module runtime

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

function (mutable c: &Sigctxt).rax() -> uint64 {
    return c.regs().sc_rax
}

function (mutable c: &Sigctxt).rbx() -> uint64 {
    return c.regs().sc_rbx
}

function (mutable c: &Sigctxt).rcx() -> uint64 {
    return c.regs().sc_rcx
}

function (mutable c: &Sigctxt).rdx() -> uint64 {
    return c.regs().sc_rdx
}

function (mutable c: &Sigctxt).rdi() -> uint64 {
    return c.regs().sc_rdi
}

function (mutable c: &Sigctxt).rsi() -> uint64 {
    return c.regs().sc_rsi
}

function (mutable c: &Sigctxt).rbp() -> uint64 {
    return c.regs().sc_rbp
}

function (mutable c: &Sigctxt).rsp() -> uint64 {
    return c.regs().sc_rsp
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().sc_r8
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().sc_r9
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().sc_r10
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().sc_r11
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().sc_r12
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().sc_r13
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().sc_r14
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().sc_r15
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).rip() -> uint64 {
    return c.regs().sc_rip
}

function (mutable c: &Sigctxt).rflags() -> uint64 {
    return c.regs().sc_rflags
}

function (mutable c: &Sigctxt).cs() -> uint64 {
    return c.regs().sc_cs
}

function (mutable c: &Sigctxt).fs() -> uint64 {
    return c.regs().sc_fs
}

function (mutable c: &Sigctxt).gs() -> uint64 {
    return c.regs().sc_gs
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.si_code as uint64
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return *(add(c.info as unsafe::Pointer, 16) as &uint64)
}

function (mutable c: &Sigctxt).set_rip(x: uint64) {
    c.regs().sc_rip = x
}

function (mutable c: &Sigctxt).set_rsp(x: uint64) {
    c.regs().sc_rsp = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint64) {
    c.info.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint64) {
    *(add(c.info as unsafe::Pointer, 16) as &uint64) = x
}
