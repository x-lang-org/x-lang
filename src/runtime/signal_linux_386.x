// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_linux_386.go
module runtime

import internal.goarch
import unsafe

struct Sigctxt {
    info: &Siginfo,
    ctxt: unsafe::Pointer,
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).regs() -> &Sigcontext {
    return &(c.ctxt as &Ucontext).uc_mcontext
}

function (mutable c: &Sigctxt).eax() -> uint32 {
    return c.regs().eax
}

function (mutable c: &Sigctxt).ebx() -> uint32 {
    return c.regs().ebx
}

function (mutable c: &Sigctxt).ecx() -> uint32 {
    return c.regs().ecx
}

function (mutable c: &Sigctxt).edx() -> uint32 {
    return c.regs().edx
}

function (mutable c: &Sigctxt).edi() -> uint32 {
    return c.regs().edi
}

function (mutable c: &Sigctxt).esi() -> uint32 {
    return c.regs().esi
}

function (mutable c: &Sigctxt).ebp() -> uint32 {
    return c.regs().ebp
}

function (mutable c: &Sigctxt).esp() -> uint32 {
    return c.regs().esp
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).eip() -> uint32 {
    return c.regs().eip
}

function (mutable c: &Sigctxt).eflags() -> uint32 {
    return c.regs().eflags
}

function (mutable c: &Sigctxt).cs() -> uint32 {
    return c.regs().cs as uint32
}

function (mutable c: &Sigctxt).fs() -> uint32 {
    return c.regs().fs as uint32
}

function (mutable c: &Sigctxt).gs() -> uint32 {
    return c.regs().gs as uint32
}

function (c: &Sigctxt).sigcode() -> uint32 {
    return c.info.siginfo_fields.si_code as uint32
}

function (c: &Sigctxt).sigaddr() -> uint32 {
    return c.info.siginfo_fields.si_addr
}

function (mutable c: &Sigctxt).set_eip(x: uint32) {
    c.regs().eip = x
}

function (mutable c: &Sigctxt).set_esp(x: uint32) {
    c.regs().esp = x
}

function (mutable c: &Sigctxt).set_sigcode(x: uint32) {
    c.info.siginfo_fields.si_code = x as int32
}

function (c: &Sigctxt).set_sigaddr(x: uint32) {
    *(add(c.info as unsafe::Pointer, 2 * goarch::PTR_SIZE) as &uintptr) = x as uintptr
}
