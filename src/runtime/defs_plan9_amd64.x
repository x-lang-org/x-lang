// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/defs_plan9_amd64.go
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

//go:nosplit
//go:nowritebarrierrec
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
    print("ax    ", u.ax as Hex, "\n")
    print("bx    ", u.bx as Hex, "\n")
    print("cx    ", u.cx as Hex, "\n")
    print("dx    ", u.dx as Hex, "\n")
    print("di    ", u.di as Hex, "\n")
    print("si    ", u.si as Hex, "\n")
    print("bp    ", u.bp as Hex, "\n")
    print("sp    ", u.sp as Hex, "\n")
    print("r8    ", u.r8 as Hex, "\n")
    print("r9    ", u.r9 as Hex, "\n")
    print("r10   ", u.r10 as Hex, "\n")
    print("r11   ", u.r11 as Hex, "\n")
    print("r12   ", u.r12 as Hex, "\n")
    print("r13   ", u.r13 as Hex, "\n")
    print("r14   ", u.r14 as Hex, "\n")
    print("r15   ", u.r15 as Hex, "\n")
    print("ip    ", u.ip as Hex, "\n")
    print("flags ", u.flags as Hex, "\n")
    print("cs    ", u.cs as Hex, "\n")
    print("fs    ", u.fs as Hex, "\n")
    print("gs    ", u.gs as Hex, "\n")
}

extern function sigpanictramp()
