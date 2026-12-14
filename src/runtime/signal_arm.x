// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd || openbsd

// Translated from go1.27.5 src/runtime/signal_arm.go
module runtime

import internal.abi
import unsafe

function dumpregs(c: &Sigctxt) {
    print("trap    ", c.trap() as Hex, "\n")
    print("error   ", c.error() as Hex, "\n")
    print("oldmask ", c.oldmask() as Hex, "\n")
    print("r0      ", c.r0() as Hex, "\n")
    print("r1      ", c.r1() as Hex, "\n")
    print("r2      ", c.r2() as Hex, "\n")
    print("r3      ", c.r3() as Hex, "\n")
    print("r4      ", c.r4() as Hex, "\n")
    print("r5      ", c.r5() as Hex, "\n")
    print("r6      ", c.r6() as Hex, "\n")
    print("r7      ", c.r7() as Hex, "\n")
    print("r8      ", c.r8() as Hex, "\n")
    print("r9      ", c.r9() as Hex, "\n")
    print("r10     ", c.r10() as Hex, "\n")
    print("fp      ", c.fp() as Hex, "\n")
    print("ip      ", c.ip() as Hex, "\n")
    print("sp      ", c.sp() as Hex, "\n")
    print("lr      ", c.lr() as Hex, "\n")
    print("pc      ", c.pc() as Hex, "\n")
    print("cpsr    ", c.cpsr() as Hex, "\n")
    print("fault   ", c.fault() as Hex, "\n")
}

//go:nosplit
//go:nowritebarrierrec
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
function (c: &Sigctxt).prepare_panic(sig: uint32, gp: &G) {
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
