// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (mips64 || mips64le)

// Translated from go1.27.5 src/runtime/signal_linux_mips64x.go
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

function (mutable c: &Sigctxt).r0() -> uint64 {
    return c.regs().sc_regs[0]
}

function (mutable c: &Sigctxt).r1() -> uint64 {
    return c.regs().sc_regs[1]
}

function (mutable c: &Sigctxt).r2() -> uint64 {
    return c.regs().sc_regs[2]
}

function (mutable c: &Sigctxt).r3() -> uint64 {
    return c.regs().sc_regs[3]
}

function (mutable c: &Sigctxt).r4() -> uint64 {
    return c.regs().sc_regs[4]
}

function (mutable c: &Sigctxt).r5() -> uint64 {
    return c.regs().sc_regs[5]
}

function (mutable c: &Sigctxt).r6() -> uint64 {
    return c.regs().sc_regs[6]
}

function (mutable c: &Sigctxt).r7() -> uint64 {
    return c.regs().sc_regs[7]
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().sc_regs[8]
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().sc_regs[9]
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().sc_regs[10]
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().sc_regs[11]
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().sc_regs[12]
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().sc_regs[13]
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().sc_regs[14]
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().sc_regs[15]
}

function (mutable c: &Sigctxt).r16() -> uint64 {
    return c.regs().sc_regs[16]
}

function (mutable c: &Sigctxt).r17() -> uint64 {
    return c.regs().sc_regs[17]
}

function (mutable c: &Sigctxt).r18() -> uint64 {
    return c.regs().sc_regs[18]
}

function (mutable c: &Sigctxt).r19() -> uint64 {
    return c.regs().sc_regs[19]
}

function (mutable c: &Sigctxt).r20() -> uint64 {
    return c.regs().sc_regs[20]
}

function (mutable c: &Sigctxt).r21() -> uint64 {
    return c.regs().sc_regs[21]
}

function (mutable c: &Sigctxt).r22() -> uint64 {
    return c.regs().sc_regs[22]
}

function (mutable c: &Sigctxt).r23() -> uint64 {
    return c.regs().sc_regs[23]
}

function (mutable c: &Sigctxt).r24() -> uint64 {
    return c.regs().sc_regs[24]
}

function (mutable c: &Sigctxt).r25() -> uint64 {
    return c.regs().sc_regs[25]
}

function (mutable c: &Sigctxt).r26() -> uint64 {
    return c.regs().sc_regs[26]
}

function (mutable c: &Sigctxt).r27() -> uint64 {
    return c.regs().sc_regs[27]
}

function (mutable c: &Sigctxt).r28() -> uint64 {
    return c.regs().sc_regs[28]
}

function (mutable c: &Sigctxt).r29() -> uint64 {
    return c.regs().sc_regs[29]
}

function (mutable c: &Sigctxt).r30() -> uint64 {
    return c.regs().sc_regs[30]
}

function (mutable c: &Sigctxt).r31() -> uint64 {
    return c.regs().sc_regs[31]
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().sc_regs[29]
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().sc_pc
}

function (mutable c: &Sigctxt).link() -> uint64 {
    return c.regs().sc_regs[31]
}

function (mutable c: &Sigctxt).lo() -> uint64 {
    return c.regs().sc_mdlo
}

function (mutable c: &Sigctxt).hi() -> uint64 {
    return c.regs().sc_mdhi
}

function (c: &Sigctxt).sigcode() -> uint32 {
    return c.info.siginfo_fields.si_code as uint32
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.siginfo_fields.si_addr
}

function (mutable c: &Sigctxt).set_r28(x: uint64) {
    c.regs().sc_regs[28] = x
}

function (mutable c: &Sigctxt).set_r30(x: uint64) {
    c.regs().sc_regs[30] = x
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().sc_pc = x
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().sc_regs[29] = x
}

function (mutable c: &Sigctxt).set_link(x: uint64) {
    c.regs().sc_regs[31] = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.siginfo_fields.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint64) {
    *(add(c.info as unsafe::Pointer, 2 * goarch::PTR_SIZE) as &uintptr) = x as uintptr
}
