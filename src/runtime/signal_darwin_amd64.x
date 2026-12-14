// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_darwin_amd64.go
module runtime

import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Regs64 {
    return &(c.ctxt as &Ucontext).uc_mcontext.ss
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

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).rip() -> uint64 {
    return c.regs().rip
}

function (mutable c: &Sigctxt).rflags() -> uint64 {
    return c.regs().rflags
}

function (mutable c: &Sigctxt).cs() -> uint64 {
    return c.regs().cs
}

function (mutable c: &Sigctxt).fs() -> uint64 {
    return c.regs().fs
}

function (mutable c: &Sigctxt).gs() -> uint64 {
    return c.regs().gs
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.si_code as uint64
}

function (c: &Sigctxt).sigaddr() -> uint64 {
    return c.info.si_addr
}

function (mutable c: &Sigctxt).set_rip(x: uint64) {
    c.regs().rip = x
}

function (mutable c: &Sigctxt).set_rsp(x: uint64) {
    c.regs().rsp = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint64) {
    c.info.si_code = x as int32
}

function (mutable c: &Sigctxt).set_sigaddr(x: uint64) {
    c.info.si_addr = x
}

//go:nosplit
function (mutable c: &Sigctxt).fixsigcode(sig: uint32) {
    when sig is {
        SIGTRAP => {
            let pc = c.rip() as uintptr
            let code = (pc - 2) as unsafe::Pointer as &[byte; 2]
            if code[1] != 0xCC and (code[0] != 0xCD or code[1] != 3) {
                c.set_sigcode(SI_USER)
            }
        }
        SIGSEGV => {
            if c.sigcode() == SI_USER {
                c.set_sigcode(SI_USER + 1)
                c.set_sigaddr(0xb01dfacedebac1e)
            }
        }
    }
}
