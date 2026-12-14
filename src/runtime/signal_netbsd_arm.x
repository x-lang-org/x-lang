// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_netbsd_arm.go
module runtime

import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Mcontextt {
    return &(c.ctxt as &Ucontextt).uc_mcontext
}

function (mutable c: &Sigctxt).r0() -> uint32 {
    return c.regs().gregs[REG_R0]
}

function (mutable c: &Sigctxt).r1() -> uint32 {
    return c.regs().gregs[REG_R1]
}

function (mutable c: &Sigctxt).r2() -> uint32 {
    return c.regs().gregs[REG_R2]
}

function (mutable c: &Sigctxt).r3() -> uint32 {
    return c.regs().gregs[REG_R3]
}

function (mutable c: &Sigctxt).r4() -> uint32 {
    return c.regs().gregs[REG_R4]
}

function (mutable c: &Sigctxt).r5() -> uint32 {
    return c.regs().gregs[REG_R5]
}

function (mutable c: &Sigctxt).r6() -> uint32 {
    return c.regs().gregs[REG_R6]
}

function (mutable c: &Sigctxt).r7() -> uint32 {
    return c.regs().gregs[REG_R7]
}

function (mutable c: &Sigctxt).r8() -> uint32 {
    return c.regs().gregs[REG_R8]
}

function (mutable c: &Sigctxt).r9() -> uint32 {
    return c.regs().gregs[REG_R9]
}

function (mutable c: &Sigctxt).r10() -> uint32 {
    return c.regs().gregs[REG_R10]
}

function (mutable c: &Sigctxt).fp() -> uint32 {
    return c.regs().gregs[REG_R11]
}

function (mutable c: &Sigctxt).ip() -> uint32 {
    return c.regs().gregs[REG_R12]
}

function (mutable c: &Sigctxt).sp() -> uint32 {
    return c.regs().gregs[REG_R13]
}

function (mutable c: &Sigctxt).lr() -> uint32 {
    return c.regs().gregs[REG_R14]
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint32 {
    return c.regs().gregs[REG_R15]
}

function (mutable c: &Sigctxt).cpsr() -> uint32 {
    return c.regs().gregs[REG_CPSR]
}

function (c: &Sigctxt).fault() -> uintptr {
    return c.info.reason as uintptr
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
    return c.info.code as uint32
}

function (c: &Sigctxt).sigaddr() -> uint32 {
    return c.info.reason as uint32
}

function (mutable c: &Sigctxt).set_pc(x: uint32) {
    c.regs().gregs[REG_R15] = x
}

function (mutable c: &Sigctxt).set_sp(x: uint32) {
    c.regs().gregs[REG_R13] = x
}

function (mutable c: &Sigctxt).set_lr(x: uint32) {
    c.regs().gregs[REG_R14] = x
}

function (mutable c: &Sigctxt).set_r10(x: uint32) {
    c.regs().gregs[REG_R10] = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.code = x as int32
}

function (mutable c: &Sigctxt).set_sigaddr(x: uint32) {
    c.info.reason = x as uintptr
}
