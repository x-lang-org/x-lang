// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix

// Translated from go1.27.5 src/runtime/signal_aix_ppc64.go
module runtime

import internal.goarch
import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Context64 {
    return &(c.ctxt as &Ucontext).uc_mcontext
}

function (mutable c: &Sigctxt).r0() -> uint64 {
    return c.regs().gpr[0]
}

function (mutable c: &Sigctxt).r1() -> uint64 {
    return c.regs().gpr[1]
}

function (mutable c: &Sigctxt).r2() -> uint64 {
    return c.regs().gpr[2]
}

function (mutable c: &Sigctxt).r3() -> uint64 {
    return c.regs().gpr[3]
}

function (mutable c: &Sigctxt).r4() -> uint64 {
    return c.regs().gpr[4]
}

function (mutable c: &Sigctxt).r5() -> uint64 {
    return c.regs().gpr[5]
}

function (mutable c: &Sigctxt).r6() -> uint64 {
    return c.regs().gpr[6]
}

function (mutable c: &Sigctxt).r7() -> uint64 {
    return c.regs().gpr[7]
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().gpr[8]
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().gpr[9]
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().gpr[10]
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().gpr[11]
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().gpr[12]
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().gpr[13]
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().gpr[14]
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().gpr[15]
}

function (mutable c: &Sigctxt).r16() -> uint64 {
    return c.regs().gpr[16]
}

function (mutable c: &Sigctxt).r17() -> uint64 {
    return c.regs().gpr[17]
}

function (mutable c: &Sigctxt).r18() -> uint64 {
    return c.regs().gpr[18]
}

function (mutable c: &Sigctxt).r19() -> uint64 {
    return c.regs().gpr[19]
}

function (mutable c: &Sigctxt).r20() -> uint64 {
    return c.regs().gpr[20]
}

function (mutable c: &Sigctxt).r21() -> uint64 {
    return c.regs().gpr[21]
}

function (mutable c: &Sigctxt).r22() -> uint64 {
    return c.regs().gpr[22]
}

function (mutable c: &Sigctxt).r23() -> uint64 {
    return c.regs().gpr[23]
}

function (mutable c: &Sigctxt).r24() -> uint64 {
    return c.regs().gpr[24]
}

function (mutable c: &Sigctxt).r25() -> uint64 {
    return c.regs().gpr[25]
}

function (mutable c: &Sigctxt).r26() -> uint64 {
    return c.regs().gpr[26]
}

function (mutable c: &Sigctxt).r27() -> uint64 {
    return c.regs().gpr[27]
}

function (mutable c: &Sigctxt).r28() -> uint64 {
    return c.regs().gpr[28]
}

function (mutable c: &Sigctxt).r29() -> uint64 {
    return c.regs().gpr[29]
}

function (mutable c: &Sigctxt).r30() -> uint64 {
    return c.regs().gpr[30]
}

function (mutable c: &Sigctxt).r31() -> uint64 {
    return c.regs().gpr[31]
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().gpr[1]
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().iar
}

function (mutable c: &Sigctxt).ctr() -> uint64 {
    return c.regs().ctr
}

function (mutable c: &Sigctxt).link() -> uint64 {
    return c.regs().lr
}

function (mutable c: &Sigctxt).xer() -> uint32 {
    return c.regs().xer
}

function (mutable c: &Sigctxt).ccr() -> uint32 {
    return c.regs().cr
}

function (mutable c: &Sigctxt).fpscr() -> uint32 {
    return c.regs().fpscr
}

function (mutable c: &Sigctxt).fpscrx() -> uint32 {
    return c.regs().fpscrx
}

// TODO(aix): find trap equivalent
function (c: &Sigctxt).trap() -> uint32 {
    return 0x0
}

function (c: &Sigctxt).sigcode() -> uint32 {
    return c.info.si_code as uint32
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.si_addr as uint64
}

function (mutable c: &Sigctxt).fault() -> uintptr {
    return c.sigaddr() as uintptr
}

function (mutable c: &Sigctxt).set_r0(x: uint64) {
    c.regs().gpr[0] = x
}

function (mutable c: &Sigctxt).set_r12(x: uint64) {
    c.regs().gpr[12] = x
}

function (mutable c: &Sigctxt).set_r30(x: uint64) {
    c.regs().gpr[30] = x
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().iar = x
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().gpr[1] = x
}

function (mutable c: &Sigctxt).set_link(x: uint64) {
    c.regs().lr = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint64) {
    *(add(c.info as unsafe::Pointer, 2 * goarch::PTR_SIZE) as &uintptr) = x as uintptr
}
