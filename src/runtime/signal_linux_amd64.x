// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/signal_linux_amd64.x
module runtime

import internal.goarch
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

function (mutable c: &Sigctxt).rax() -> uint64 {
    return c.regs().rax
}

function (mutable c: &Sigctxt).rbx() -> uint64 {
    return c.regs().rbx
}

function (mutable c: &Sigctxt).rcx() -> uint64 {
    return c.regs().rcx
}

function (mutable c: &Sigctxt).rdx() -> uint64 {
    return c.regs().rdx
}

function (mutable c: &Sigctxt).rdi() -> uint64 {
    return c.regs().rdi
}

function (mutable c: &Sigctxt).rsi() -> uint64 {
    return c.regs().rsi
}

function (mutable c: &Sigctxt).rbp() -> uint64 {
    return c.regs().rbp
}

function (mutable c: &Sigctxt).rsp() -> uint64 {
    return c.regs().rsp
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().r8
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().r9
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().r10
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().r11
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().r12
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().r13
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().r14
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().r15
}

//x:nosplit
//x:nowritebarrierrec
function (mutable c: &Sigctxt).rip() -> uint64 {
    return c.regs().rip
}

function (mutable c: &Sigctxt).rflags() -> uint64 {
    return c.regs().eflags
}

function (mutable c: &Sigctxt).cs() -> uint64 {
    return c.regs().cs as uint64
}

function (mutable c: &Sigctxt).fs() -> uint64 {
    return c.regs().fs as uint64
}

function (mutable c: &Sigctxt).gs() -> uint64 {
    return c.regs().gs as uint64
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.siginfo_fields.si_code as uint64
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.siginfo_fields.si_addr
}

function (mutable c: &Sigctxt).set_rip(x: uint64) {
    c.regs().rip = x
}

function (mutable c: &Sigctxt).set_rsp(x: uint64) {
    c.regs().rsp = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint64) {
    c.info.siginfo_fields.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint64) {
    *(add(c.info as unsafe::Pointer, 2 * goarch::PTR_SIZE) as &uintptr) = x as uintptr
}

//x:linkname dump_sig_stack runtime.dumpSigStack
// dump_sig_stack prints a signal stack with the context, fpstate pointer field within that context and
// the beginning of the fpstate annotated by C/F/S respectively
function dump_sig_stack(s: string, sp: uintptr, stackhi: uintptr, ctx: uintptr) {
    println(s)
    println("SP:\t", sp as Hex)
    println("ctx:\t", ctx as Hex)
    let fpfield = ctx + unsafe::offsetof(Ucontext {}.uc_mcontext) + unsafe::offsetof(Mcontext {}.fpregs)
    println("fpfield:\t", fpfield as Hex)
    let fpbegin = (&Sigctxt { info: nil, ctxt: ctx as unsafe::Pointer }).regs().fpstate as unsafe::Pointer as uintptr
    println("fpstate:\t", fpbegin as Hex)
    hexdump_words_inner(sp, stackhi, function(p: uintptr, hm: HexdumpMarker) {
        when p is {
            ctx => {
                hm.start()
                print("C")
                println()
            }
            fpfield => {
                hm.start()
                print("F")
                println()
            }
            fpbegin => {
                hm.start()
                print("S")
                println()
            }
        }
    })
}
