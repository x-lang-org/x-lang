// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_openbsd_386.go
module runtime

import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Sigcontext {
    return c.ctxt as &Sigcontext
}

function (mutable c: &Sigctxt).eax() -> uint32 {
    return c.regs().sc_eax
}

function (mutable c: &Sigctxt).ebx() -> uint32 {
    return c.regs().sc_ebx
}

function (mutable c: &Sigctxt).ecx() -> uint32 {
    return c.regs().sc_ecx
}

function (mutable c: &Sigctxt).edx() -> uint32 {
    return c.regs().sc_edx
}

function (mutable c: &Sigctxt).edi() -> uint32 {
    return c.regs().sc_edi
}

function (mutable c: &Sigctxt).esi() -> uint32 {
    return c.regs().sc_esi
}

function (mutable c: &Sigctxt).ebp() -> uint32 {
    return c.regs().sc_ebp
}

function (mutable c: &Sigctxt).esp() -> uint32 {
    return c.regs().sc_esp
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).eip() -> uint32 {
    return c.regs().sc_eip
}

function (mutable c: &Sigctxt).eflags() -> uint32 {
    return c.regs().sc_eflags
}

function (mutable c: &Sigctxt).cs() -> uint32 {
    return c.regs().sc_cs
}

function (mutable c: &Sigctxt).fs() -> uint32 {
    return c.regs().sc_fs
}

function (mutable c: &Sigctxt).gs() -> uint32 {
    return c.regs().sc_gs
}

function (c: &Sigctxt).sigcode() -> uint32 {
    return c.info.si_code as uint32
}

function (c: &Sigctxt).sigaddr() -> uint32 {
    return *(add(c.info as unsafe::Pointer, 12) as &uint32)
}

function (mutable c: &Sigctxt).set_eip(x: uint32) {
    c.regs().sc_eip = x
}

function (mutable c: &Sigctxt).set_esp(x: uint32) {
    c.regs().sc_esp = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint32) {
    *(add(c.info as unsafe::Pointer, 12) as &uint32) = x
}
