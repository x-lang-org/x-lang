// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_linux_arm.go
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

function (mutable c: &Sigctxt).r0() -> uint32 {
    return c.regs().r0
}

function (mutable c: &Sigctxt).r1() -> uint32 {
    return c.regs().r1
}

function (mutable c: &Sigctxt).r2() -> uint32 {
    return c.regs().r2
}

function (mutable c: &Sigctxt).r3() -> uint32 {
    return c.regs().r3
}

function (mutable c: &Sigctxt).r4() -> uint32 {
    return c.regs().r4
}

function (mutable c: &Sigctxt).r5() -> uint32 {
    return c.regs().r5
}

function (mutable c: &Sigctxt).r6() -> uint32 {
    return c.regs().r6
}

function (mutable c: &Sigctxt).r7() -> uint32 {
    return c.regs().r7
}

function (mutable c: &Sigctxt).r8() -> uint32 {
    return c.regs().r8
}

function (mutable c: &Sigctxt).r9() -> uint32 {
    return c.regs().r9
}

function (mutable c: &Sigctxt).r10() -> uint32 {
    return c.regs().r10
}

function (mutable c: &Sigctxt).fp() -> uint32 {
    return c.regs().fp
}

function (mutable c: &Sigctxt).ip() -> uint32 {
    return c.regs().ip
}

function (mutable c: &Sigctxt).sp() -> uint32 {
    return c.regs().sp
}

function (mutable c: &Sigctxt).lr() -> uint32 {
    return c.regs().lr
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint32 {
    return c.regs().pc
}

function (mutable c: &Sigctxt).cpsr() -> uint32 {
    return c.regs().cpsr
}

function (mutable c: &Sigctxt).fault() -> uintptr {
    return c.regs().fault_address as uintptr
}

function (mutable c: &Sigctxt).trap() -> uint32 {
    return c.regs().trap_no
}

function (mutable c: &Sigctxt).error() -> uint32 {
    return c.regs().error_code
}

function (mutable c: &Sigctxt).oldmask() -> uint32 {
    return c.regs().oldmask
}

function (c: &Sigctxt).sigcode() -> uint32 {
    return c.info.siginfo_fields.si_code as uint32
}

function (c: &Sigctxt).sigaddr() -> uint32 {
    return c.info.siginfo_fields.si_addr
}

function (mutable c: &Sigctxt).set_pc(x: uint32) {
    c.regs().pc = x
}

function (mutable c: &Sigctxt).set_sp(x: uint32) {
    c.regs().sp = x
}

function (mutable c: &Sigctxt).set_lr(x: uint32) {
    c.regs().lr = x
}

function (mutable c: &Sigctxt).set_r10(x: uint32) {
    c.regs().r10 = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.siginfo_fields.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint32) {
    *(add(c.info as unsafe::Pointer, 2 * goarch::PTR_SIZE) as &uintptr) = x as uintptr
}
