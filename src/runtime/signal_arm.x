// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build dragonfly || freebsd || linux || netbsd || openbsd

// X 0.0.3 — src/runtime/signal_arm.x
module runtime

import internal.abi
import unsafe

function dumpregs(c: &Sigctxt) {
    print("trap    ", c.trap() as hex, "\n")
    print("error   ", c.error() as hex, "\n")
    print("oldmask ", c.oldmask() as hex, "\n")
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
    print("fp      ", c.fp() as hex, "\n")
    print("ip      ", c.ip() as hex, "\n")
    print("sp      ", c.sp() as hex, "\n")
    print("lr      ", c.lr() as hex, "\n")
    print("pc      ", c.pc() as hex, "\n")
    print("cpsr    ", c.cpsr() as hex, "\n")
    print("fault   ", c.fault() as hex, "\n")
}

//x:nosplit
//x:nowritebarrierrec
function (c: &Sigctxt).sigpc() -> uintptr {
    return c.pc() as uintptr
}

function (c: &Sigctxt).sigsp() -> uintptr {
    return c.sp() as uintptr
}

function (c: &Sigctxt).siglr() -> uintptr {
    return c.lr() as uintptr
}

// Sigctxt.prepare_panic sets up the stack to look like a call to sigpanic.
function (c: &Sigctxt).prepare_panic(sig: uint32, gp: &G_inner) {
    let sp = c.sp() - 4
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint32) = c.lr()
    let pc = gp.sigpc
    if should_push_sigpanic(gp, pc, c.lr() as uintptr) {
        c.set_lr(pc as uint32)
    }
    c.set_r10(gp as unsafe::Pointer as uintptr as uint32)
    c.set_pc(abi::func_pcabi_internal(sigpanic) as uint32)
}

function (c: &Sigctxt).push_call(target_pc: uintptr, resume_pc: uintptr) {
    let sp = c.sp() - 4
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint32) = c.lr()
    c.set_lr(resume_pc as uint32)
    c.set_pc(target_pc as uint32)
}
