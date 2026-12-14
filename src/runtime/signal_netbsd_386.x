// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_netbsd_386.go
module runtime

import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Mcontextt {
    return &(c.ctxt as &Ucontextt).uc_mcontext
}

function (mutable c: &Sigctxt).eax() -> uint32 {
    return c.regs().gregs[REG_EAX]
}

function (mutable c: &Sigctxt).ebx() -> uint32 {
    return c.regs().gregs[REG_EBX]
}

function (mutable c: &Sigctxt).ecx() -> uint32 {
    return c.regs().gregs[REG_ECX]
}

function (mutable c: &Sigctxt).edx() -> uint32 {
    return c.regs().gregs[REG_EDX]
}

function (mutable c: &Sigctxt).edi() -> uint32 {
    return c.regs().gregs[REG_EDI]
}

function (mutable c: &Sigctxt).esi() -> uint32 {
    return c.regs().gregs[REG_ESI]
}

function (mutable c: &Sigctxt).ebp() -> uint32 {
    return c.regs().gregs[REG_EBP]
}

function (mutable c: &Sigctxt).esp() -> uint32 {
    return c.regs().gregs[REG_UESP]
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).eip() -> uint32 {
    return c.regs().gregs[REG_EIP]
}

function (mutable c: &Sigctxt).eflags() -> uint32 {
    return c.regs().gregs[REG_EFL]
}

function (mutable c: &Sigctxt).cs() -> uint32 {
    return c.regs().gregs[REG_CS]
}

function (mutable c: &Sigctxt).fs() -> uint32 {
    return c.regs().gregs[REG_FS]
}

function (mutable c: &Sigctxt).gs() -> uint32 {
    return c.regs().gregs[REG_GS]
}

function (c: &Sigctxt).sigcode() -> uint32 {
    return c.info.code as uint32
}

function (mutable c: &Sigctxt).sigaddr() -> uint32 {
    return *((&c.info.reason[0]) as unsafe::Pointer as &uint32)
}

function (mutable c: &Sigctxt).set_eip(x: uint32) {
    c.regs().gregs[REG_EIP] = x
}

function (mutable c: &Sigctxt).set_esp(x: uint32) {
    c.regs().gregs[REG_UESP] = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.code = x as int32
}

function (mutable c: &Sigctxt).set_sigaddr(x: uint32) {
    *((&c.info.reason[0]) as unsafe::Pointer as &uint32) = x
}
