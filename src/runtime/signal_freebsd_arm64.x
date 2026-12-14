// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_freebsd_arm64.go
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

function (mutable c: &Sigctxt).r0() -> uint64 {
    return c.regs().mc_gpregs.gp_x[0]
}

function (mutable c: &Sigctxt).r1() -> uint64 {
    return c.regs().mc_gpregs.gp_x[1]
}

function (mutable c: &Sigctxt).r2() -> uint64 {
    return c.regs().mc_gpregs.gp_x[2]
}

function (mutable c: &Sigctxt).r3() -> uint64 {
    return c.regs().mc_gpregs.gp_x[3]
}

function (mutable c: &Sigctxt).r4() -> uint64 {
    return c.regs().mc_gpregs.gp_x[4]
}

function (mutable c: &Sigctxt).r5() -> uint64 {
    return c.regs().mc_gpregs.gp_x[5]
}

function (mutable c: &Sigctxt).r6() -> uint64 {
    return c.regs().mc_gpregs.gp_x[6]
}

function (mutable c: &Sigctxt).r7() -> uint64 {
    return c.regs().mc_gpregs.gp_x[7]
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().mc_gpregs.gp_x[8]
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().mc_gpregs.gp_x[9]
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().mc_gpregs.gp_x[10]
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().mc_gpregs.gp_x[11]
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().mc_gpregs.gp_x[12]
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().mc_gpregs.gp_x[13]
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().mc_gpregs.gp_x[14]
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().mc_gpregs.gp_x[15]
}

function (mutable c: &Sigctxt).r16() -> uint64 {
    return c.regs().mc_gpregs.gp_x[16]
}

function (mutable c: &Sigctxt).r17() -> uint64 {
    return c.regs().mc_gpregs.gp_x[17]
}

function (mutable c: &Sigctxt).r18() -> uint64 {
    return c.regs().mc_gpregs.gp_x[18]
}

function (mutable c: &Sigctxt).r19() -> uint64 {
    return c.regs().mc_gpregs.gp_x[19]
}

function (mutable c: &Sigctxt).r20() -> uint64 {
    return c.regs().mc_gpregs.gp_x[20]
}

function (mutable c: &Sigctxt).r21() -> uint64 {
    return c.regs().mc_gpregs.gp_x[21]
}

function (mutable c: &Sigctxt).r22() -> uint64 {
    return c.regs().mc_gpregs.gp_x[22]
}

function (mutable c: &Sigctxt).r23() -> uint64 {
    return c.regs().mc_gpregs.gp_x[23]
}

function (mutable c: &Sigctxt).r24() -> uint64 {
    return c.regs().mc_gpregs.gp_x[24]
}

function (mutable c: &Sigctxt).r25() -> uint64 {
    return c.regs().mc_gpregs.gp_x[25]
}

function (mutable c: &Sigctxt).r26() -> uint64 {
    return c.regs().mc_gpregs.gp_x[26]
}

function (mutable c: &Sigctxt).r27() -> uint64 {
    return c.regs().mc_gpregs.gp_x[27]
}

function (mutable c: &Sigctxt).r28() -> uint64 {
    return c.regs().mc_gpregs.gp_x[28]
}

function (mutable c: &Sigctxt).r29() -> uint64 {
    return c.regs().mc_gpregs.gp_x[29]
}

function (mutable c: &Sigctxt).lr() -> uint64 {
    return c.regs().mc_gpregs.gp_lr
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().mc_gpregs.gp_sp
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().mc_gpregs.gp_elr
}

function (c: &Sigctxt).fault() -> uintptr {
    return c.info.si_addr as uintptr
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.si_code as uint64
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.si_addr
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().mc_gpregs.gp_elr = x
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().mc_gpregs.gp_sp = x
}

function (mutable c: &Sigctxt).set_lr(x: uint64) {
    c.regs().mc_gpregs.gp_lr = x
}

function (mutable c: &Sigctxt).set_r28(x: uint64) {
    c.regs().mc_gpregs.gp_x[28] = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint64) {
    c.info.si_code = x as int32
}

function (mutable c: &Sigctxt).set_sigaddr(x: uint64) {
    c.info.si_addr = x
}
