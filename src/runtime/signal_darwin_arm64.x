// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_darwin_arm64.go
module runtime

import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Regs64 {
    return &(c.ctxt as &Ucontext).uc_mcontext.ss
}

function (mutable c: &Sigctxt).r0() -> uint64 {
    return c.regs().x[0]
}

function (mutable c: &Sigctxt).r1() -> uint64 {
    return c.regs().x[1]
}

function (mutable c: &Sigctxt).r2() -> uint64 {
    return c.regs().x[2]
}

function (mutable c: &Sigctxt).r3() -> uint64 {
    return c.regs().x[3]
}

function (mutable c: &Sigctxt).r4() -> uint64 {
    return c.regs().x[4]
}

function (mutable c: &Sigctxt).r5() -> uint64 {
    return c.regs().x[5]
}

function (mutable c: &Sigctxt).r6() -> uint64 {
    return c.regs().x[6]
}

function (mutable c: &Sigctxt).r7() -> uint64 {
    return c.regs().x[7]
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().x[8]
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().x[9]
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().x[10]
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().x[11]
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().x[12]
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().x[13]
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().x[14]
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().x[15]
}

function (mutable c: &Sigctxt).r16() -> uint64 {
    return c.regs().x[16]
}

function (mutable c: &Sigctxt).r17() -> uint64 {
    return c.regs().x[17]
}

function (mutable c: &Sigctxt).r18() -> uint64 {
    return c.regs().x[18]
}

function (mutable c: &Sigctxt).r19() -> uint64 {
    return c.regs().x[19]
}

function (mutable c: &Sigctxt).r20() -> uint64 {
    return c.regs().x[20]
}

function (mutable c: &Sigctxt).r21() -> uint64 {
    return c.regs().x[21]
}

function (mutable c: &Sigctxt).r22() -> uint64 {
    return c.regs().x[22]
}

function (mutable c: &Sigctxt).r23() -> uint64 {
    return c.regs().x[23]
}

function (mutable c: &Sigctxt).r24() -> uint64 {
    return c.regs().x[24]
}

function (mutable c: &Sigctxt).r25() -> uint64 {
    return c.regs().x[25]
}

function (mutable c: &Sigctxt).r26() -> uint64 {
    return c.regs().x[26]
}

function (mutable c: &Sigctxt).r27() -> uint64 {
    return c.regs().x[27]
}

function (mutable c: &Sigctxt).r28() -> uint64 {
    return c.regs().x[28]
}

function (mutable c: &Sigctxt).r29() -> uint64 {
    return c.regs().fp
}

function (mutable c: &Sigctxt).lr() -> uint64 {
    return c.regs().lr
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().sp
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().pc
}

function (c: &Sigctxt).fault() -> uintptr {
    return c.info.si_addr as unsafe::Pointer as uintptr
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.si_code as uint64
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.si_addr as unsafe::Pointer as uintptr as uint64
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().pc = x
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().sp = x
}

function (mutable c: &Sigctxt).set_lr(x: uint64) {
    c.regs().lr = x
}

function (mutable c: &Sigctxt).set_r28(x: uint64) {
    c.regs().x[28] = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint64) {
    c.info.si_code = x as int32
}

function (mutable c: &Sigctxt).set_sigaddr(x: uint64) {
    c.info.si_addr = x as uintptr as unsafe::Pointer as &byte
}

//go:nosplit
function (mutable c: &Sigctxt).fixsigcode(sig: uint32) {
    when sig is {
        SIGTRAP => {
            let pc = c.pc() as uintptr
            let code = (pc - 4) as unsafe::Pointer as &uint32
            if *code != 0xd4200000 {
                c.set_sigcode(SI_USER)
            }
        }
    }
}
