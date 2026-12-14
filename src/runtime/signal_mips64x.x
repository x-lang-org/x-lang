// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (mips64 || mips64le)

// Translated from go1.27.5 src/runtime/signal_mips64x.go
module runtime

import internal.abi
import internal.goarch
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
    print("link ", c.link() as Hex, "\n")
    print("lo   ", c.lo() as Hex, "\t")
    print("hi   ", c.hi() as Hex, "\n")
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).sigpc() -> uintptr {
    return c.pc() as uintptr
}

function (mutable c: &Sigctxt).sigsp() -> uintptr {
    return c.sp() as uintptr
}

function (mutable c: &Sigctxt).siglr() -> uintptr {
    return c.link() as uintptr
}

function (mutable c: &Sigctxt).fault() -> uintptr {
    return c.sigaddr() as uintptr
}

// Sigctxt.prepare_panic sets up the stack to look like a call to sigpanic.
function (mutable c: &Sigctxt).prepare_panic(sig: uint32, gp: &G) {
    let sp = c.sp() - goarch::PTR_SIZE
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = c.link()
    let pc = gp.sigpc
    if should_push_sigpanic(gp, pc, c.link() as uintptr) {
        c.set_link(pc as uint64)
    }
    let sigpanic_pc = abi::func_pcabi_internal(sigpanic) as uint64
    c.set_r28((sigpanic_pc >> 32) << 32)
    c.set_r30(gp as unsafe::Pointer as uintptr as uint64)
    c.set_pc(sigpanic_pc)
}

function (mutable c: &Sigctxt).push_call(target_pc: uintptr, resume_pc: uintptr) {
    let sp = c.sp() - 8
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = c.link()
    c.set_link(resume_pc as uint64)
    c.set_pc(target_pc as uint64)
}
