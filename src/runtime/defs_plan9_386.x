// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/defs_plan9_386.x
module runtime

const PAGESIZE = 0x1000

struct Ureg {
    di: uint32,
    si: uint32,
    bp: uint32,
    nsp: uint32,
    bx: uint32,
    dx: uint32,
    cx: uint32,
    ax: uint32,
    gs: uint32,
    fs: uint32,
    es: uint32,
    ds: uint32,
    trap: uint32,
    ecode: uint32,
    pc: uint32,
    cs: uint32,
    flags: uint32,
    sp: uint32,
    ss: uint32,
}

struct Sigctxt {
    u: &Ureg,
}

//x:nosplit
//x:nowritebarrierrec
function (c: &Sigctxt).pc() -> uintptr {
    return c.u.pc as uintptr
}

function (c: &Sigctxt).sp() -> uintptr {
    return c.u.sp as uintptr
}

function (c: &Sigctxt).lr() -> uintptr {
    return 0 as uintptr
}

function (mutable c: &Sigctxt).setpc(x: uintptr) {
    c.u.pc = x as uint32
}

function (mutable c: &Sigctxt).setsp(x: uintptr) {
    c.u.sp = x as uint32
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
    print("pc    ", u.pc as hex, "\n")
    print("flags ", u.flags as hex, "\n")
    print("cs    ", u.cs as hex, "\n")
    print("fs    ", u.fs as hex, "\n")
    print("gs    ", u.gs as hex, "\n")
}

extern function sigpanictramp()
