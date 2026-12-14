// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_linux_arm64.go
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
    return c.regs().regs[0]
}

function (mutable c: &Sigctxt).r1() -> uint64 {
    return c.regs().regs[1]
}

function (mutable c: &Sigctxt).r2() -> uint64 {
    return c.regs().regs[2]
}

function (mutable c: &Sigctxt).r3() -> uint64 {
    return c.regs().regs[3]
}

function (mutable c: &Sigctxt).r4() -> uint64 {
    return c.regs().regs[4]
}

function (mutable c: &Sigctxt).r5() -> uint64 {
    return c.regs().regs[5]
}

function (mutable c: &Sigctxt).r6() -> uint64 {
    return c.regs().regs[6]
}

function (mutable c: &Sigctxt).r7() -> uint64 {
    return c.regs().regs[7]
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().regs[8]
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().regs[9]
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().regs[10]
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().regs[11]
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().regs[12]
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().regs[13]
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().regs[14]
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().regs[15]
}

function (mutable c: &Sigctxt).r16() -> uint64 {
    return c.regs().regs[16]
}

function (mutable c: &Sigctxt).r17() -> uint64 {
    return c.regs().regs[17]
}

function (mutable c: &Sigctxt).r18() -> uint64 {
    return c.regs().regs[18]
}

function (mutable c: &Sigctxt).r19() -> uint64 {
    return c.regs().regs[19]
}

function (mutable c: &Sigctxt).r20() -> uint64 {
    return c.regs().regs[20]
}

function (mutable c: &Sigctxt).r21() -> uint64 {
    return c.regs().regs[21]
}

function (mutable c: &Sigctxt).r22() -> uint64 {
    return c.regs().regs[22]
}

function (mutable c: &Sigctxt).r23() -> uint64 {
    return c.regs().regs[23]
}

function (mutable c: &Sigctxt).r24() -> uint64 {
    return c.regs().regs[24]
}

function (mutable c: &Sigctxt).r25() -> uint64 {
    return c.regs().regs[25]
}

function (mutable c: &Sigctxt).r26() -> uint64 {
    return c.regs().regs[26]
}

function (mutable c: &Sigctxt).r27() -> uint64 {
    return c.regs().regs[27]
}

function (mutable c: &Sigctxt).r28() -> uint64 {
    return c.regs().regs[28]
}

function (mutable c: &Sigctxt).r29() -> uint64 {
    return c.regs().regs[29]
}

function (mutable c: &Sigctxt).lr() -> uint64 {
    return c.regs().regs[30]
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().sp
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().pc
}

function (mutable c: &Sigctxt).pstate() -> uint64 {
    return c.regs().pstate
}

function (mutable c: &Sigctxt).fault() -> uintptr {
    return c.regs().fault_address as uintptr
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.siginfo_fields.si_code as uint64
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.siginfo_fields.si_addr
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().pc = x
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().sp = x
}

function (mutable c: &Sigctxt).set_lr(x: uint64) {
    c.regs().regs[30] = x
}

function (mutable c: &Sigctxt).set_r28(x: uint64) {
    c.regs().regs[28] = x
}

function (c: &Sigctxt).set_sigaddr(x: uint64) {
    *(add(c.info as unsafe::Pointer, 2 * goarch::PTR_SIZE) as &uintptr) = x as uintptr
}

//go:linkname dump_sig_stack runtime.dumpSigStack
function dump_sig_stack(s: string, sp: uintptr, stackhi: uintptr, ctx: uintptr) {
    println(s)
    println("SP:\t", sp as Hex)
    println("ctx:\t", ctx as Hex)
    let entries_start = (&(ctx as unsafe::Pointer as &Ucontext).uc_mcontext.reserved) as unsafe::Pointer as uintptr
    hexdump_words(sp, stackhi, function(p: uintptr, hm: HexdumpMarker) {
        when p is {
            ctx => {
                hm.start()
                print("C")
                println()
            }
            entries_start => {
                hm.start()
                print("E")
                println()
            }
        }
    })
}
