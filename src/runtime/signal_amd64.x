// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 && (darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris)

// Translated from go1.27.5 src/runtime/signal_amd64.go
module runtime

import internal.abi
import internal.goarch
import unsafe

function dumpregs(mutable c: &Sigctxt) {
    print("rax    ", c.rax() as Hex, "\n")
    print("rbx    ", c.rbx() as Hex, "\n")
    print("rcx    ", c.rcx() as Hex, "\n")
    print("rdx    ", c.rdx() as Hex, "\n")
    print("rdi    ", c.rdi() as Hex, "\n")
    print("rsi    ", c.rsi() as Hex, "\n")
    print("rbp    ", c.rbp() as Hex, "\n")
    print("rsp    ", c.rsp() as Hex, "\n")
    print("r8     ", c.r8() as Hex, "\n")
    print("r9     ", c.r9() as Hex, "\n")
    print("r10    ", c.r10() as Hex, "\n")
    print("r11    ", c.r11() as Hex, "\n")
    print("r12    ", c.r12() as Hex, "\n")
    print("r13    ", c.r13() as Hex, "\n")
    print("r14    ", c.r14() as Hex, "\n")
    print("r15    ", c.r15() as Hex, "\n")
    print("rip    ", c.rip() as Hex, "\n")
    print("rflags ", c.rflags() as Hex, "\n")
    print("cs     ", c.cs() as Hex, "\n")
    print("fs     ", c.fs() as Hex, "\n")
    print("gs     ", c.gs() as Hex, "\n")
}

//go:nosplit
//go:nowritebarrierrec
function (mutable c: &Sigctxt).sigpc() -> uintptr {
    return c.rip() as uintptr
}

function (mutable c: &Sigctxt).setsigpc(x: uint64) {
    c.set_rip(x)
}

function (mutable c: &Sigctxt).sigsp() -> uintptr {
    return c.rsp() as uintptr
}

function (c: &Sigctxt).siglr() -> uintptr {
    return 0
}

function (mutable c: &Sigctxt).fault() -> uintptr {
    return c.sigaddr() as uintptr
}

// Sigctxt.prepare_panic sets up the stack to look like a call to sigpanic.
function (mutable c: &Sigctxt).prepare_panic(sig: uint32, mutable gp: &G) {
    if GOOS == "darwin" and sig == SIGFPE and gp.sigcode0 == 0 {
        let pc = gp.sigpc as unsafe::Pointer as &[byte; 4]
        let mutable i = 0
        if pc[i] & 0xF0 == 0x40 {
            i += 1
        } else if pc[i] == 0x66 {
            i += 1
        }
        if pc[i] == 0xF6 or pc[i] == 0xF7 {
            gp.sigcode0 = FPE_INTDIV
        }
    }
    let pc = c.rip() as uintptr
    let sp = c.rsp() as uintptr
    if should_push_sigpanic(gp, pc, *(sp as unsafe::Pointer as &uintptr)) {
        c.push_call(abi::func_pcabi0(sigpanic0), pc)
    } else {
        c.set_rip(abi::func_pcabi0(sigpanic0) as uint64)
    }
}

function (mutable c: &Sigctxt).push_call(target_pc: uintptr, resume_pc: uintptr) {
    let mutable sp = c.rsp() as uintptr
    sp -= goarch::PTR_SIZE
    *(sp as unsafe::Pointer as &uintptr) = resume_pc
    c.set_rsp(sp as uint64)
    c.set_rip(target_pc as uint64)
}
