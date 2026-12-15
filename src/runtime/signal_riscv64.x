// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (linux || freebsd || openbsd) && riscv64

// X 0.0.3 — src/runtime/signal_riscv64.x
module runtime

import internal.abi
import internal.goarch
import unsafe

function dumpregs(mutable c: &Sigctxt) {
    print("ra  ", c.ra() as hex, "\t")
    print("sp  ", c.sp() as hex, "\n")
    print("gp  ", c.gp() as hex, "\t")
    print("tp  ", c.tp() as hex, "\n")
    print("t0  ", c.t0() as hex, "\t")
    print("t1  ", c.t1() as hex, "\n")
    print("t2  ", c.t2() as hex, "\t")
    print("s0  ", c.s0() as hex, "\n")
    print("s1  ", c.s1() as hex, "\t")
    print("a0  ", c.a0() as hex, "\n")
    print("a1  ", c.a1() as hex, "\t")
    print("a2  ", c.a2() as hex, "\n")
    print("a3  ", c.a3() as hex, "\t")
    print("a4  ", c.a4() as hex, "\n")
    print("a5  ", c.a5() as hex, "\t")
    print("a6  ", c.a6() as hex, "\n")
    print("a7  ", c.a7() as hex, "\t")
    print("s2  ", c.s2() as hex, "\n")
    print("s3  ", c.s3() as hex, "\t")
    print("s4  ", c.s4() as hex, "\n")
    print("s5  ", c.s5() as hex, "\t")
    print("s6  ", c.s6() as hex, "\n")
    print("s7  ", c.s7() as hex, "\t")
    print("s8  ", c.s8() as hex, "\n")
    print("s9  ", c.s9() as hex, "\t")
    print("s10 ", c.s10() as hex, "\n")
    print("s11 ", c.s11() as hex, "\t")
    print("t3  ", c.t3() as hex, "\n")
    print("t4  ", c.t4() as hex, "\t")
    print("t5  ", c.t5() as hex, "\n")
    print("t6  ", c.t6() as hex, "\t")
    print("pc  ", c.pc() as hex, "\n")
}

//x:nosplit
//x:nowritebarrierrec
function (mutable c: &Sigctxt).sigpc() -> uintptr {
    return c.pc() as uintptr
}

function (mutable c: &Sigctxt).sigsp() -> uintptr {
    return c.sp() as uintptr
}

function (mutable c: &Sigctxt).siglr() -> uintptr {
    return c.ra() as uintptr
}

function (mutable c: &Sigctxt).fault() -> uintptr {
    return c.sigaddr() as uintptr
}

// Sigctxt.prepare_panic sets up the stack to look like a call to sigpanic.
function (mutable c: &Sigctxt).prepare_panic(sig: uint32, gp: &G_inner) {
    let sp = c.sp() - goarch::PTR_SIZE
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = c.ra()
    let pc = gp.sigpc
    if should_push_sigpanic(gp, pc, c.ra() as uintptr) {
        c.set_ra(pc as uint64)
    }
    c.set_gp(gp as unsafe::Pointer as uintptr as uint64)
    c.set_pc(abi::func_pcabi_internal(sigpanic) as uint64)
}

function (mutable c: &Sigctxt).push_call(target_pc: uintptr, resume_pc: uintptr) {
    let sp = c.sp() - goarch::PTR_SIZE
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = c.ra()
    c.set_ra(resume_pc as uint64)
    c.set_pc(target_pc as uint64)
}
