// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (mips || mipsle)

// Translated from go1.27.5 src/runtime/signal_linux_mipsx.go
module runtime

import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

function (c: &Sigctxt).regs() -> &Sigcontext {
    return &(c.ctxt as &Ucontext).uc_mcontext
}

function (mutable c: &Sigctxt).r0() -> uint32 {
    return c.regs().sc_regs[0] as uint32
}

function (mutable c: &Sigctxt).r1() -> uint32 {
    return c.regs().sc_regs[1] as uint32
}

function (mutable c: &Sigctxt).r2() -> uint32 {
    return c.regs().sc_regs[2] as uint32
}

function (mutable c: &Sigctxt).r3() -> uint32 {
    return c.regs().sc_regs[3] as uint32
}

function (mutable c: &Sigctxt).r4() -> uint32 {
    return c.regs().sc_regs[4] as uint32
}

function (mutable c: &Sigctxt).r5() -> uint32 {
    return c.regs().sc_regs[5] as uint32
}

function (mutable c: &Sigctxt).r6() -> uint32 {
    return c.regs().sc_regs[6] as uint32
}

function (mutable c: &Sigctxt).r7() -> uint32 {
    return c.regs().sc_regs[7] as uint32
}

function (mutable c: &Sigctxt).r8() -> uint32 {
    return c.regs().sc_regs[8] as uint32
}

function (mutable c: &Sigctxt).r9() -> uint32 {
    return c.regs().sc_regs[9] as uint32
}

function (mutable c: &Sigctxt).r10() -> uint32 {
    return c.regs().sc_regs[10] as uint32
}

function (mutable c: &Sigctxt).r11() -> uint32 {
    return c.regs().sc_regs[11] as uint32
}

function (mutable c: &Sigctxt).r12() -> uint32 {
    return c.regs().sc_regs[12] as uint32
}

function (mutable c: &Sigctxt).r13() -> uint32 {
    return c.regs().sc_regs[13] as uint32
}

function (mutable c: &Sigctxt).r14() -> uint32 {
    return c.regs().sc_regs[14] as uint32
}

function (mutable c: &Sigctxt).r15() -> uint32 {
    return c.regs().sc_regs[15] as uint32
}

function (mutable c: &Sigctxt).r16() -> uint32 {
    return c.regs().sc_regs[16] as uint32
}

function (mutable c: &Sigctxt).r17() -> uint32 {
    return c.regs().sc_regs[17] as uint32
}

function (mutable c: &Sigctxt).r18() -> uint32 {
    return c.regs().sc_regs[18] as uint32
}

function (mutable c: &Sigctxt).r19() -> uint32 {
    return c.regs().sc_regs[19] as uint32
}

function (mutable c: &Sigctxt).r20() -> uint32 {
    return c.regs().sc_regs[20] as uint32
}

function (mutable c: &Sigctxt).r21() -> uint32 {
    return c.regs().sc_regs[21] as uint32
}

function (mutable c: &Sigctxt).r22() -> uint32 {
    return c.regs().sc_regs[22] as uint32
}

function (mutable c: &Sigctxt).r23() -> uint32 {
    return c.regs().sc_regs[23] as uint32
}

function (mutable c: &Sigctxt).r24() -> uint32 {
    return c.regs().sc_regs[24] as uint32
}

function (mutable c: &Sigctxt).r25() -> uint32 {
    return c.regs().sc_regs[25] as uint32
}

function (mutable c: &Sigctxt).r26() -> uint32 {
    return c.regs().sc_regs[26] as uint32
}

function (mutable c: &Sigctxt).r27() -> uint32 {
    return c.regs().sc_regs[27] as uint32
}

function (mutable c: &Sigctxt).r28() -> uint32 {
    return c.regs().sc_regs[28] as uint32
}

function (mutable c: &Sigctxt).r29() -> uint32 {
    return c.regs().sc_regs[29] as uint32
}

function (mutable c: &Sigctxt).r30() -> uint32 {
    return c.regs().sc_regs[30] as uint32
}

function (mutable c: &Sigctxt).r31() -> uint32 {
    return c.regs().sc_regs[31] as uint32
}

function (mutable c: &Sigctxt).sp() -> uint32 {
    return c.regs().sc_regs[29] as uint32
}

function (mutable c: &Sigctxt).pc() -> uint32 {
    return c.regs().sc_pc as uint32
}

function (mutable c: &Sigctxt).link() -> uint32 {
    return c.regs().sc_regs[31] as uint32
}

function (mutable c: &Sigctxt).lo() -> uint32 {
    return c.regs().sc_mdlo as uint32
}

function (mutable c: &Sigctxt).hi() -> uint32 {
    return c.regs().sc_mdhi as uint32
}

function (c: &Sigctxt).sigcode() -> uint32 {
    return c.info.siginfo_fields.si_code as uint32
}

function (c: &Sigctxt).sigaddr() -> uint32 {
    return c.info.siginfo_fields.si_addr
}

function (mutable c: &Sigctxt).set_r30(x: uint32) {
    c.regs().sc_regs[30] = x as uint64
}

function (mutable c: &Sigctxt).set_pc(x: uint32) {
    c.regs().sc_pc = x as uint64
}

function (mutable c: &Sigctxt).set_sp(x: uint32) {
    c.regs().sc_regs[29] = x as uint64
}

function (mutable c: &Sigctxt).set_link(x: uint32) {
    c.regs().sc_regs[31] = x as uint64
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.siginfo_fields.si_code = x as int32
}

function (mutable c: &Sigctxt).set_sigaddr(x: uint32) {
    c.info.siginfo_fields.si_addr = x
}
