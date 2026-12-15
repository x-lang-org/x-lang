// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/signal_linux_s390x.x
module runtime

import internal.abi
import internal.goarch
import internal.runtime.sys
import unsafe

struct Sigctxt {
    info: &Siginfo_inner,
    ctxt: unsafe::Pointer,
}

//x:nosplit
//x:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Sigcontext {
    return (&(c.ctxt as &Ucontext).uc_mcontext) as unsafe::Pointer as &Sigcontext
}

function (mutable c: &Sigctxt).r0() -> uint64 {
    return c.regs().gregs[0]
}

function (mutable c: &Sigctxt).r1() -> uint64 {
    return c.regs().gregs[1]
}

function (mutable c: &Sigctxt).r2() -> uint64 {
    return c.regs().gregs[2]
}

function (mutable c: &Sigctxt).r3() -> uint64 {
    return c.regs().gregs[3]
}

function (mutable c: &Sigctxt).r4() -> uint64 {
    return c.regs().gregs[4]
}

function (mutable c: &Sigctxt).r5() -> uint64 {
    return c.regs().gregs[5]
}

function (mutable c: &Sigctxt).r6() -> uint64 {
    return c.regs().gregs[6]
}

function (mutable c: &Sigctxt).r7() -> uint64 {
    return c.regs().gregs[7]
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().gregs[8]
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().gregs[9]
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().gregs[10]
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().gregs[11]
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().gregs[12]
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().gregs[13]
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().gregs[14]
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().gregs[15]
}

function (mutable c: &Sigctxt).link() -> uint64 {
    return c.regs().gregs[14]
}

function (mutable c: &Sigctxt).sp() -> uint64 {
    return c.regs().gregs[15]
}

//x:nosplit
//x:nowritebarrierrec
function (mutable c: &Sigctxt).pc() -> uint64 {
    return c.regs().psw_addr
}

function (c: &Sigctxt).sigcode() -> uint32 {
    return c.info.siginfo_fields.si_code as uint32
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.siginfo_fields.si_addr
}

function (mutable c: &Sigctxt).set_r0(x: uint64) {
    c.regs().gregs[0] = x
}

function (mutable c: &Sigctxt).set_r13(x: uint64) {
    c.regs().gregs[13] = x
}

function (mutable c: &Sigctxt).set_link(x: uint64) {
    c.regs().gregs[14] = x
}

function (mutable c: &Sigctxt).set_sp(x: uint64) {
    c.regs().gregs[15] = x
}

function (mutable c: &Sigctxt).set_pc(x: uint64) {
    c.regs().psw_addr = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.siginfo_fields.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint64) {
    *(add(c.info as unsafe::Pointer, 2 * goarch::PTR_SIZE) as &uintptr) = x as uintptr
}

function dumpregs(mutable c: &Sigctxt) {
    print("r0   ", c.r0() as hex, "\t")
    print("r1   ", c.r1() as hex, "\n")
    print("r2   ", c.r2() as hex, "\t")
    print("r3   ", c.r3() as hex, "\n")
    print("r4   ", c.r4() as hex, "\t")
    print("r5   ", c.r5() as hex, "\n")
    print("r6   ", c.r6() as hex, "\t")
    print("r7   ", c.r7() as hex, "\n")
    print("r8   ", c.r8() as hex, "\t")
    print("r9   ", c.r9() as hex, "\n")
    print("r10  ", c.r10() as hex, "\t")
    print("r11  ", c.r11() as hex, "\n")
    print("r12  ", c.r12() as hex, "\t")
    print("r13  ", c.r13() as hex, "\n")
    print("r14  ", c.r14() as hex, "\t")
    print("r15  ", c.r15() as hex, "\n")
    print("pc   ", c.pc() as hex, "\t")
    print("link ", c.link() as hex, "\n")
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
    return c.link() as uintptr
}

function (mutable c: &Sigctxt).fault() -> uintptr {
    return c.sigaddr() as uintptr
}

// Sigctxt.prepare_panic sets up the stack to look like a call to sigpanic.
function (mutable c: &Sigctxt).prepare_panic(sig: uint32, gp: &G_inner) {
    let sp = c.sp() - sys::MIN_FRAME_SIZE
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = c.link()
    let pc = gp.sigpc as uintptr
    if should_push_sigpanic(gp, pc, c.link() as uintptr) {
        c.set_link(pc as uint64)
    }
    c.set_r0(0)
    c.set_r13(gp as unsafe::Pointer as uintptr as uint64)
    c.set_pc(abi::func_pcabi_internal(sigpanic) as uint64)
}

function (mutable c: &Sigctxt).push_call(target_pc: uintptr, resume_pc: uintptr) {
    let sp = c.sp() - 8
    c.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = c.link()
    c.set_link(resume_pc as uint64)
    c.set_pc(target_pc as uint64)
}
