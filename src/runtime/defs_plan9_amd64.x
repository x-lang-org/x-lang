// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/defs_plan9_amd64.x
module runtime

const PAGESIZE = 0x1000

struct Ureg {
    ax: uint64,
    bx: uint64,
    cx: uint64,
    dx: uint64,
    si: uint64,
    di: uint64,
    bp: uint64,
    r8: uint64,
    r9: uint64,
    r10: uint64,
    r11: uint64,
    r12: uint64,
    r13: uint64,
    r14: uint64,
    r15: uint64,
    ds: uint16,
    es: uint16,
    fs: uint16,
    gs: uint16,
    type: uint64,
    error: uint64,
    ip: uint64,
    cs: uint64,
    flags: uint64,
    sp: uint64,
    ss: uint64,
}

struct Sigctxt {
    u: &Ureg,
}

//x:nosplit
//x:nowritebarrierrec
function (c: &Sigctxt).pc() -> uintptr {
    return c.u.ip as uintptr
}

function (c: &Sigctxt).sp() -> uintptr {
    return c.u.sp as uintptr
}

function (c: &Sigctxt).lr() -> uintptr {
    return 0 as uintptr
}

function (mutable c: &Sigctxt).setpc(x: uintptr) {
    c.u.ip = x as uint64
}

function (mutable c: &Sigctxt).setsp(x: uintptr) {
    c.u.sp = x as uint64
}

function (c: &Sigctxt).setlr(x: uintptr) {
}

function (c: &Sigctxt).savelr(x: uintptr) {
}

function dumpregs(u: &Ureg) {
    print("ax    ", u.ax as hex, "\n")
    print("bx    ", u.bx as hex, "\n")
    print("cx    ", u.cx as hex, "\n")
    print("dx    ", u.dx as hex, "\n")
    print("di    ", u.di as hex, "\n")
    print("si    ", u.si as hex, "\n")
    print("bp    ", u.bp as hex, "\n")
    print("sp    ", u.sp as hex, "\n")
    print("r8    ", u.r8 as hex, "\n")
    print("r9    ", u.r9 as hex, "\n")
    print("r10   ", u.r10 as hex, "\n")
    print("r11   ", u.r11 as hex, "\n")
    print("r12   ", u.r12 as hex, "\n")
    print("r13   ", u.r13 as hex, "\n")
    print("r14   ", u.r14 as hex, "\n")
    print("r15   ", u.r15 as hex, "\n")
    print("ip    ", u.ip as hex, "\n")
    print("flags ", u.flags as hex, "\n")
    print("cs    ", u.cs as hex, "\n")
    print("fs    ", u.fs as hex, "\n")
    print("gs    ", u.gs as hex, "\n")
}

extern function sigpanictramp()
