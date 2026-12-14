// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd || openbsd

// Translated from go1.27.5 src/runtime/signal_386.go
module runtime

import internal.abi
import internal.goarch
import unsafe

function dumpregs(c: &Sigctxt) {
    print("eax    ", c.eax() as Hex, "\n")
    print("ebx    ", c.ebx() as Hex, "\n")
    print("ecx    ", c.ecx() as Hex, "\n")
    print("edx    ", c.edx() as Hex, "\n")
    print("edi    ", c.edi() as Hex, "\n")
    print("esi    ", c.esi() as Hex, "\n")
    print("ebp    ", c.ebp() as Hex, "\n")
    print("esp    ", c.esp() as Hex, "\n")
    print("eip    ", c.eip() as Hex, "\n")
    print("eflags ", c.eflags() as Hex, "\n")
    print("cs     ", c.cs() as Hex, "\n")
    print("fs     ", c.fs() as Hex, "\n")
    print("gs     ", c.gs() as Hex, "\n")
}

//go:nosplit
//go:nowritebarrierrec
function (c: &Sigctxt).sigpc() -> uintptr {
    return c.eip() as uintptr
}

function (c: &Sigctxt).sigsp() -> uintptr {
    return c.esp() as uintptr
}

function (c: &Sigctxt).siglr() -> uintptr {
    return 0
}

function (c: &Sigctxt).fault() -> uintptr {
    return c.sigaddr() as uintptr
}

// Sigctxt.prepare_panic sets up the stack to look like a call to sigpanic.
function (c: &Sigctxt).prepare_panic(sig: uint32, gp: &G) {
    let pc = c.eip() as uintptr
    let sp = c.esp() as uintptr
    if should_push_sigpanic(gp, pc, *(sp as unsafe::Pointer as &uintptr)) {
        c.push_call(abi::func_pcabi_internal(sigpanic), pc)
    } else {
        c.set_eip(abi::func_pcabi_internal(sigpanic) as uint32)
    }
}

function (c: &Sigctxt).push_call(target_pc: uintptr, resume_pc: uintptr) {
    let mutable sp = c.esp() as uintptr
    sp -= goarch::PTR_SIZE
    *(sp as unsafe::Pointer as &uintptr) = resume_pc
    c.set_esp(sp as uint32)
    c.set_eip(target_pc as uint32)
}
