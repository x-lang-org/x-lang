// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_openbsd_arm.go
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

function (mutable c: &Sigctxt).r0() -> uint32 {
    return c.regs().sc_r0
}

function (mutable c: &Sigctxt).r1() -> uint32 {
    return c.regs().sc_r1
}

function (mutable c: &Sigctxt).r2() -> uint32 {
    return c.regs().sc_r2
}

function (mutable c: &Sigctxt).r3() -> uint32 {
    return c.regs().sc_r3
}

function (mutable c: &Sigctxt).r4() -> uint32 {
    return c.regs().sc_r4
}

function (mutable c: &Sigctxt).r5() -> uint32 {
    return c.regs().sc_r5
}

function (mutable c: &Sigctxt).r6() -> uint32 {
    return c.regs().sc_r6
}

function (mutable c: &Sigctxt).r7() -> uint32 {
    return c.regs().sc_r7
}

function (mutable c: &Sigctxt).r8() -> uint32 {
    return c.regs().sc_r8
}

function (mutable c: &Sigctxt).r9() -> uint32 {
    return c.regs().sc_r9
}

function (mutable c: &Sigctxt).r10() -> uint32 {
    return c.regs().sc_r10
}

function (mutable c: &Sigctxt).fp() -> uint32 {
    return c.regs().sc_r11
}

function (mutable c: &Sigctxt).ip() -> uint32 {
    return c.regs().sc_r12
}

function (mutable c: &Sigctxt).sp() -> uint32 {
    return c.regs().sc_usr_sp
}

function (mutable c: &Sigctxt).lr() -> uint32 {
    return c.regs().sc_usr_lr
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint32 {
    return c.regs().sc_pc
}

function (mutable c: &Sigctxt).cpsr() -> uint32 {
    return c.regs().sc_spsr
}

function (mutable c: &Sigctxt).fault() -> uintptr {
    return c.sigaddr() as uintptr
}

function (c: &Sigctxt).trap() -> uint32 {
    return 0
}

function (c: &Sigctxt).error() -> uint32 {
    return 0
}

function (c: &Sigctxt).oldmask() -> uint32 {
    return 0
}

function (c: &Sigctxt).sigcode() -> uint32 {
    return c.info.si_code as uint32
}

function (c: &Sigctxt).sigaddr() -> uint32 {
    return *(add(c.info as unsafe::Pointer, 16) as &uint32)
}

function (mutable c: &Sigctxt).set_pc(x: uint32) {
    c.regs().sc_pc = x
}

function (mutable c: &Sigctxt).set_sp(x: uint32) {
    c.regs().sc_usr_sp = x
}

function (mutable c: &Sigctxt).set_lr(x: uint32) {
    c.regs().sc_usr_lr = x
}

function (mutable c: &Sigctxt).set_r10(x: uint32) {
    c.regs().sc_r10 = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint32) {
    *(add(c.info as unsafe::Pointer, 16) as &uint32) = x
}
