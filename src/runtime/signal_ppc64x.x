// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (aix || linux || openbsd) && (ppc64 || ppc64le)

// Translated from go1.27.5 src/runtime/signal_ppc64x.go
module runtime

import internal.abi
import internal.runtime.sys
import unsafe

function dumpregs(mutable c: &Sigctxt) {
    print("r0   ", c.r0() as Hex, "\t")
    print("r1   ", c.r1() as Hex, "\n")
    print("r2   ", c.r2() as Hex, "\t")
    print("r3   ", c.r3() as Hex, "\n")
    print("r4   ", c.r4() as Hex, "\t")
    print("r5   ", c.r5() as Hex, "\n")
    print("r6   ", c.r6() as Hex, "\t")
    print("r7   ", c.r7() as Hex, "\n")
    print("r8   ", c.r8() as Hex, "\t")
    print("r9   ", c.r9() as Hex, "\n")
    print("r10  ", c.r10() as Hex, "\t")
    print("r11  ", c.r11() as Hex, "\n")
    print("r12  ", c.r12() as Hex, "\t")
    print("r13  ", c.r13() as Hex, "\n")
    print("r14  ", c.r14() as Hex, "\t")
    print("r15  ", c.r15() as Hex, "\n")
    print("r16  ", c.r16() as Hex, "\t")
    print("r17  ", c.r17() as Hex, "\n")
    print("r18  ", c.r18() as Hex, "\t")
    print("r19  ", c.r19() as Hex, "\n")
    print("r20  ", c.r20() as Hex, "\t")
    print("r21  ", c.r21() as Hex, "\n")
    print("r22  ", c.r22() as Hex, "\t")
    print("r23  ", c.r23() as Hex, "\n")
    print("r24  ", c.r24() as Hex, "\t")
    print("r25  ", c.r25() as Hex, "\n")
    print("r26  ", c.r26() as Hex, "\t")
    print("r27  ", c.r27() as Hex, "\n")
    print("r28  ", c.r28() as Hex, "\t")
    print("r29  ", c.r29() as Hex, "\n")
    print("r30  ", c.r30() as Hex, "\t")
    print("r31  ", c.r31() as Hex, "\n")
    print("pc   ", c.pc() as Hex, "\t")
    print("ctr  ", c.ctr() as Hex, "\n")
    print("link ", c.link() as Hex, "\t")
    print("xer  ", c.xer() as Hex, "\n")
    print("ccr  ", c.ccr() as Hex, "\t")
    print("trap ", c.trap() as Hex, "\n")
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).sigpc() -> uintptr {
    return c.pc() as uintptr
}

function (mutable c: &Sigctxt).setsigpc(x: uint64) {
    c.set_pc(x)
}

function (mutable c: &Sigctxt).sigsp() -> uintptr {
    return c.sp() as uintptr
}

function (mutable c: &Sigctxt).siglr() -> uintptr {
    return c.link() as uintptr
}

// Sigctxt.prepare_panic sets up the stack to look like a call to sigpanic.
function (mutable c: &Sigctxt).prepare_panic(sig: uint32, gp: &G) {
    let sp = c.sp() - sys::MIN_FRAME_SIZE
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = c.link()
    let pc = gp.sigpc
    if should_push_sigpanic(gp, pc, c.link() as uintptr) {
        c.set_link(pc as uint64)
    }
    c.set_r0(0)
    c.set_r30(gp as unsafe::Pointer as uintptr as uint64)
    c.set_r12(abi::func_pcabi_internal(sigpanic) as uint64)
    c.set_pc(abi::func_pcabi_internal(sigpanic) as uint64)
}

function (mutable c: &Sigctxt).push_call(target_pc: uintptr, resume_pc: uintptr) {
    let sp = c.sp() - sys::MIN_FRAME_SIZE
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = c.link()
    *(((sp as uintptr) + 8) as unsafe::Pointer as &uint64) = c.r2()
    *(((sp as uintptr) + 16) as unsafe::Pointer as &uint64) = c.r12()
    c.set_link(resume_pc as uint64)
    c.set_r12(target_pc as uint64)
    c.set_pc(target_pc as uint64)
}
