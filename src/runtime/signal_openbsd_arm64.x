// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_openbsd_arm64.go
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

function (mutable c: &Sigctxt).r0() -> uint64 {
    return c.regs().sc_x[0] as uint64
}

function (mutable c: &Sigctxt).r1() -> uint64 {
    return c.regs().sc_x[1] as uint64
}

function (mutable c: &Sigctxt).r2() -> uint64 {
    return c.regs().sc_x[2] as uint64
}

function (mutable c: &Sigctxt).r3() -> uint64 {
    return c.regs().sc_x[3] as uint64
}

function (mutable c: &Sigctxt).r4() -> uint64 {
    return c.regs().sc_x[4] as uint64
}

function (mutable c: &Sigctxt).r5() -> uint64 {
    return c.regs().sc_x[5] as uint64
}

function (mutable c: &Sigctxt).r6() -> uint64 {
    return c.regs().sc_x[6] as uint64
}

function (mutable c: &Sigctxt).r7() -> uint64 {
    return c.regs().sc_x[7] as uint64
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().sc_x[8] as uint64
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().sc_x[9] as uint64
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().sc_x[10] as uint64
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().sc_x[11] as uint64
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().sc_x[12] as uint64
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().sc_x[13] as uint64
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().sc_x[14] as uint64
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().sc_x[15] as uint64
}

function (mutable c: &Sigctxt).r16() -> uint64 {
    return c.regs().sc_x[16] as uint64
}

function (mutable c: &Sigctxt).r17() -> uint64 {
    return c.regs().sc_x[17] as uint64
}

function (mutable c: &Sigctxt).r18() -> uint64 {
    return c.regs().sc_x[18] as uint64
}

function (mutable c: &Sigctxt).r19() -> uint64 {
    return c.regs().sc_x[19] as uint64
}

function (mutable c: &Sigctxt).r20() -> uint64 {
    return c.regs().sc_x[20] as uint64
}

function (mutable c: &Sigctxt).r21() -> uint64 {
    return c.regs().sc_x[21] as uint64
}

function (mutable c: &Sigctxt).r22() -> uint64 {
    return c.regs().sc_x[22] as uint64
}

function (mutable c: &Sigctxt).r23() -> uint64 {
    return c.regs().sc_x[23] as uint64
}

function (mutable c: &Sigctxt).r24() -> uint64 {
    return c.regs().sc_x[24] as uint64
}

function (mutable c: &Sigctxt).r25() -> uint64 {
    return c.regs().sc_x[25] as uint64
}

function (mutable c: &Sigctxt).r26() -> uint64 {
    return c.regs().sc_x[26] as uint64
}

function (mutable c: &Sigctxt).r27() -> uint64 {
    return c.regs().sc_x[27] as uint64
}

function (mutable c: &Sigctxt).r28() -> uint64 {
    return c.regs().sc_x[28] as uint64
}

function (mutable c: &Sigctxt).r29() -> uint64 {
    return c.regs().sc_x[29] as uint64
}

function (mutable c: &Sigctxt).lr() -> uint64 {
    return c.regs().sc_lr as uint64
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().sc_sp as uint64
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).rip() -> uint64 {
    return c.regs().sc_lr as uint64
}

function (mutable c: &Sigctxt).fault() -> uintptr {
    return c.sigaddr() as uintptr
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.si_code as uint64
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return *(add(c.info as unsafe::Pointer, 16) as &uint64)
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().sc_elr as uint64
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().sc_elr = x as uintptr
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().sc_sp = x as uintptr
}

function (mutable c: &Sigctxt).set_lr(x: uint64) {
    c.regs().sc_lr = x as uintptr
}

function (mutable c: &Sigctxt).set_r28(x: uint64) {
    c.regs().sc_x[28] = x as uintptr
}

function (mutable c: &Sigctxt).set_sigcode(x: uint64) {
    c.info.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint64) {
    *(add(c.info as unsafe::Pointer, 16) as &uint64) = x
}
