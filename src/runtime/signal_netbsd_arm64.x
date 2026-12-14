// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_netbsd_arm64.go
module runtime

import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Mcontextt {
    return (&(c.ctxt as &Ucontextt).uc_mcontext) as unsafe::Pointer as &Mcontextt
}

function (mutable c: &Sigctxt).r0() -> uint64 {
    return c.regs().gregs[REG_X0]
}

function (mutable c: &Sigctxt).r1() -> uint64 {
    return c.regs().gregs[REG_X1]
}

function (mutable c: &Sigctxt).r2() -> uint64 {
    return c.regs().gregs[REG_X2]
}

function (mutable c: &Sigctxt).r3() -> uint64 {
    return c.regs().gregs[REG_X3]
}

function (mutable c: &Sigctxt).r4() -> uint64 {
    return c.regs().gregs[REG_X4]
}

function (mutable c: &Sigctxt).r5() -> uint64 {
    return c.regs().gregs[REG_X5]
}

function (mutable c: &Sigctxt).r6() -> uint64 {
    return c.regs().gregs[REG_X6]
}

function (mutable c: &Sigctxt).r7() -> uint64 {
    return c.regs().gregs[REG_X7]
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().gregs[REG_X8]
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().gregs[REG_X9]
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().gregs[REG_X10]
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().gregs[REG_X11]
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().gregs[REG_X12]
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().gregs[REG_X13]
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().gregs[REG_X14]
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().gregs[REG_X15]
}

function (mutable c: &Sigctxt).r16() -> uint64 {
    return c.regs().gregs[REG_X16]
}

function (mutable c: &Sigctxt).r17() -> uint64 {
    return c.regs().gregs[REG_X17]
}

function (mutable c: &Sigctxt).r18() -> uint64 {
    return c.regs().gregs[REG_X18]
}

function (mutable c: &Sigctxt).r19() -> uint64 {
    return c.regs().gregs[REG_X19]
}

function (mutable c: &Sigctxt).r20() -> uint64 {
    return c.regs().gregs[REG_X20]
}

function (mutable c: &Sigctxt).r21() -> uint64 {
    return c.regs().gregs[REG_X21]
}

function (mutable c: &Sigctxt).r22() -> uint64 {
    return c.regs().gregs[REG_X22]
}

function (mutable c: &Sigctxt).r23() -> uint64 {
    return c.regs().gregs[REG_X23]
}

function (mutable c: &Sigctxt).r24() -> uint64 {
    return c.regs().gregs[REG_X24]
}

function (mutable c: &Sigctxt).r25() -> uint64 {
    return c.regs().gregs[REG_X25]
}

function (mutable c: &Sigctxt).r26() -> uint64 {
    return c.regs().gregs[REG_X26]
}

function (mutable c: &Sigctxt).r27() -> uint64 {
    return c.regs().gregs[REG_X27]
}

function (mutable c: &Sigctxt).r28() -> uint64 {
    return c.regs().gregs[REG_X28]
}

function (mutable c: &Sigctxt).r29() -> uint64 {
    return c.regs().gregs[REG_X29]
}

function (mutable c: &Sigctxt).lr() -> uint64 {
    return c.regs().gregs[REG_X30]
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().gregs[REG_X31]
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().gregs[REG_ELR]
}

function (c: &Sigctxt).fault() -> uintptr {
    return c.info.reason as uintptr
}

function (c: &Sigctxt).trap() -> uint64 {
    return 0
}

function (c: &Sigctxt).error() -> uint64 {
    return 0
}

function (c: &Sigctxt).oldmask() -> uint64 {
    return 0
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.code as uint64
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.reason as uint64
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().gregs[REG_ELR] = x
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().gregs[REG_X31] = x
}

function (mutable c: &Sigctxt).set_lr(x: uint64) {
    c.regs().gregs[REG_X30] = x
}

function (mutable c: &Sigctxt).set_r28(x: uint64) {
    c.regs().gregs[REG_X28] = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint64) {
    c.info.code = x as int32
}

function (mutable c: &Sigctxt).set_sigaddr(x: uint64) {
    c.info.reason = x as uintptr
}
