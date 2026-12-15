// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || freebsd || linux || netbsd || openbsd

// X 0.0.1 — src/runtime/signal_arm64.x
module runtime

import internal.abi
import internal.goarch
import internal.runtime.sys
import unsafe

function dumpregs(mutable c: &Sigctxt) {
    print("r0      ", c.r0() as hex, "\n")
    print("r1      ", c.r1() as hex, "\n")
    print("r2      ", c.r2() as hex, "\n")
    print("r3      ", c.r3() as hex, "\n")
    print("r4      ", c.r4() as hex, "\n")
    print("r5      ", c.r5() as hex, "\n")
    print("r6      ", c.r6() as hex, "\n")
    print("r7      ", c.r7() as hex, "\n")
    print("r8      ", c.r8() as hex, "\n")
    print("r9      ", c.r9() as hex, "\n")
    print("r10     ", c.r10() as hex, "\n")
    print("r11     ", c.r11() as hex, "\n")
    print("r12     ", c.r12() as hex, "\n")
    print("r13     ", c.r13() as hex, "\n")
    print("r14     ", c.r14() as hex, "\n")
    print("r15     ", c.r15() as hex, "\n")
    print("r16     ", c.r16() as hex, "\n")
    print("r17     ", c.r17() as hex, "\n")
    print("r18     ", c.r18() as hex, "\n")
    print("r19     ", c.r19() as hex, "\n")
    print("r20     ", c.r20() as hex, "\n")
    print("r21     ", c.r21() as hex, "\n")
    print("r22     ", c.r22() as hex, "\n")
    print("r23     ", c.r23() as hex, "\n")
    print("r24     ", c.r24() as hex, "\n")
    print("r25     ", c.r25() as hex, "\n")
    print("r26     ", c.r26() as hex, "\n")
    print("r27     ", c.r27() as hex, "\n")
    print("r28     ", c.r28() as hex, "\n")
    print("r29     ", c.r29() as hex, "\n")
    print("lr      ", c.lr() as hex, "\n")
    print("sp      ", c.sp() as hex, "\n")
    print("pc      ", c.pc() as hex, "\n")
    print("fault   ", c.fault() as hex, "\n")
}

//x:nosplit
//x:nowritebarrierrec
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
    return c.lr() as uintptr
}

// Sigctxt.prepare_panic sets up the stack to look like a call to sigpanic.
function (mutable c: &Sigctxt).prepare_panic(sig: uint32, gp: &G_inner) {
    let sp = c.sp() - sys::STACK_ALIGN
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = c.lr()
    *((sp - goarch::PTR_SIZE) as uintptr as unsafe::Pointer as &uint64) = c.r29()
    let pc = gp.sigpc
    if should_push_sigpanic(gp, pc, c.lr() as uintptr) {
        c.set_lr(pc as uint64)
    }
    c.set_r28(gp as unsafe::Pointer as uintptr as uint64)
    c.set_pc(abi::func_pcabi_internal(sigpanic) as uint64)
}

function (mutable c: &Sigctxt).push_call(target_pc: uintptr, resume_pc: uintptr) {
    let sp = c.sp() - 16
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = c.lr()
    *((sp - goarch::PTR_SIZE) as uintptr as unsafe::Pointer as &uint64) = c.r29()
    c.set_lr(resume_pc as uint64)
    c.set_pc(target_pc as uint64)
}
