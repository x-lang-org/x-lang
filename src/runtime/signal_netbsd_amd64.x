// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_netbsd_amd64.go
module runtime

import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Mcontextt {
    return (&(c.ctxt as &Ucontextt).uc_mcontext) as unsafe::Pointer as &Mcontextt
}

function (mutable c: &Sigctxt).rax() -> uint64 {
    return c.regs().gregs[REG_RAX]
}

function (mutable c: &Sigctxt).rbx() -> uint64 {
    return c.regs().gregs[REG_RBX]
}

function (mutable c: &Sigctxt).rcx() -> uint64 {
    return c.regs().gregs[REG_RCX]
}

function (mutable c: &Sigctxt).rdx() -> uint64 {
    return c.regs().gregs[REG_RDX]
}

function (mutable c: &Sigctxt).rdi() -> uint64 {
    return c.regs().gregs[REG_RDI]
}

function (mutable c: &Sigctxt).rsi() -> uint64 {
    return c.regs().gregs[REG_RSI]
}

function (mutable c: &Sigctxt).rbp() -> uint64 {
    return c.regs().gregs[REG_RBP]
}

function (mutable c: &Sigctxt).rsp() -> uint64 {
    return c.regs().gregs[REG_RSP]
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().gregs[REG_R8]
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().gregs[REG_R9]
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().gregs[REG_R10]
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().gregs[REG_R11]
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().gregs[REG_R12]
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().gregs[REG_R13]
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().gregs[REG_R14]
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().gregs[REG_R15]
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).rip() -> uint64 {
    return c.regs().gregs[REG_RIP]
}

function (mutable c: &Sigctxt).rflags() -> uint64 {
    return c.regs().gregs[REG_RFLAGS]
}

function (mutable c: &Sigctxt).cs() -> uint64 {
    return c.regs().gregs[REG_CS]
}

function (mutable c: &Sigctxt).fs() -> uint64 {
    return c.regs().gregs[REG_FS]
}

function (mutable c: &Sigctxt).gs() -> uint64 {
    return c.regs().gregs[REG_GS]
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.code as uint64
}

function (mutable c: &Sigctxt).sigaddr() -> uint64 {
    return *((&c.info.reason[0]) as unsafe::Pointer as &uint64)
}

function (mutable c: &Sigctxt).set_rip(x: uint64) {
    c.regs().gregs[REG_RIP] = x
}

function (mutable c: &Sigctxt).set_rsp(x: uint64) {
    c.regs().gregs[REG_RSP] = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint64) {
    c.info.code = x as int32
}

function (mutable c: &Sigctxt).set_sigaddr(x: uint64) {
    *((&c.info.reason[0]) as unsafe::Pointer as &uint64) = x
}
