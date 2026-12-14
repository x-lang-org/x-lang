// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_solaris_amd64.go
module runtime

import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Mcontext {
    return (&(c.ctxt as &Ucontext).uc_mcontext) as unsafe::Pointer as &Mcontext
}

function (mutable c: &Sigctxt).rax() -> uint64 {
    return c.regs().gregs[REG_RAX] as uint64
}

function (mutable c: &Sigctxt).rbx() -> uint64 {
    return c.regs().gregs[REG_RBX] as uint64
}

function (mutable c: &Sigctxt).rcx() -> uint64 {
    return c.regs().gregs[REG_RCX] as uint64
}

function (mutable c: &Sigctxt).rdx() -> uint64 {
    return c.regs().gregs[REG_RDX] as uint64
}

function (mutable c: &Sigctxt).rdi() -> uint64 {
    return c.regs().gregs[REG_RDI] as uint64
}

function (mutable c: &Sigctxt).rsi() -> uint64 {
    return c.regs().gregs[REG_RSI] as uint64
}

function (mutable c: &Sigctxt).rbp() -> uint64 {
    return c.regs().gregs[REG_RBP] as uint64
}

function (mutable c: &Sigctxt).rsp() -> uint64 {
    return c.regs().gregs[REG_RSP] as uint64
}

function (mutable c: &Sigctxt).r8() -> uint64 {
    return c.regs().gregs[REG_R8] as uint64
}

function (mutable c: &Sigctxt).r9() -> uint64 {
    return c.regs().gregs[REG_R9] as uint64
}

function (mutable c: &Sigctxt).r10() -> uint64 {
    return c.regs().gregs[REG_R10] as uint64
}

function (mutable c: &Sigctxt).r11() -> uint64 {
    return c.regs().gregs[REG_R11] as uint64
}

function (mutable c: &Sigctxt).r12() -> uint64 {
    return c.regs().gregs[REG_R12] as uint64
}

function (mutable c: &Sigctxt).r13() -> uint64 {
    return c.regs().gregs[REG_R13] as uint64
}

function (mutable c: &Sigctxt).r14() -> uint64 {
    return c.regs().gregs[REG_R14] as uint64
}

function (mutable c: &Sigctxt).r15() -> uint64 {
    return c.regs().gregs[REG_R15] as uint64
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).rip() -> uint64 {
    return c.regs().gregs[REG_RIP] as uint64
}

function (mutable c: &Sigctxt).rflags() -> uint64 {
    return c.regs().gregs[REG_RFLAGS] as uint64
}

function (mutable c: &Sigctxt).cs() -> uint64 {
    return c.regs().gregs[REG_CS] as uint64
}

function (mutable c: &Sigctxt).fs() -> uint64 {
    return c.regs().gregs[REG_FS] as uint64
}

function (mutable c: &Sigctxt).gs() -> uint64 {
    return c.regs().gregs[REG_GS] as uint64
}

function (c: &Sigctxt).sigcode() -> uint64 {
    return c.info.si_code as uint64
}

function (mutable c: &Sigctxt).sigaddr() -> uint64 {
    return *((&c.info.data[0]) as unsafe::Pointer as &uint64)
}

function (mutable c: &Sigctxt).set_rip(x: uint64) {
    c.regs().gregs[REG_RIP] = x as int64
}

function (mutable c: &Sigctxt).set_rsp(x: uint64) {
    c.regs().gregs[REG_RSP] = x as int64
}

function (mutable c: &Sigctxt).set_sigcode(x: uint64) {
    c.info.si_code = x as int32
}

function (mutable c: &Sigctxt).set_sigaddr(x: uint64) {
    *((&c.info.data[0]) as unsafe::Pointer as &uintptr) = x as uintptr
}
