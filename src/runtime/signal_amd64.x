// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 && (darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris)

// X 0.0.3 — src/runtime/signal_amd64.x
module runtime

import internal.abi
import internal.goarch
import unsafe

function dumpregs(mutable c: &Sigctxt) {
    print("rax    ", c.rax() as hex, "\n")
    print("rbx    ", c.rbx() as hex, "\n")
    print("rcx    ", c.rcx() as hex, "\n")
    print("rdx    ", c.rdx() as hex, "\n")
    print("rdi    ", c.rdi() as hex, "\n")
    print("rsi    ", c.rsi() as hex, "\n")
    print("rbp    ", c.rbp() as hex, "\n")
    print("rsp    ", c.rsp() as hex, "\n")
    print("r8     ", c.r8() as hex, "\n")
    print("r9     ", c.r9() as hex, "\n")
    print("r10    ", c.r10() as hex, "\n")
    print("r11    ", c.r11() as hex, "\n")
    print("r12    ", c.r12() as hex, "\n")
    print("r13    ", c.r13() as hex, "\n")
    print("r14    ", c.r14() as hex, "\n")
    print("r15    ", c.r15() as hex, "\n")
    print("rip    ", c.rip() as hex, "\n")
    print("rflags ", c.rflags() as hex, "\n")
    print("cs     ", c.cs() as hex, "\n")
    print("fs     ", c.fs() as hex, "\n")
    print("gs     ", c.gs() as hex, "\n")
}

//x:nosplit
//x:nowritebarrierrec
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
function (mutable c: &Sigctxt).prepare_panic(sig: uint32, mutable gp: &G_inner) {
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
