// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/defs_plan9_386.go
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

//go:nosplit
//go:nowritebarrierrec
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
    print("ax    ", u.ax as Hex, "\n")
    print("bx    ", u.bx as Hex, "\n")
    print("cx    ", u.cx as Hex, "\n")
    print("dx    ", u.dx as Hex, "\n")
    print("di    ", u.di as Hex, "\n")
    print("si    ", u.si as Hex, "\n")
    print("bp    ", u.bp as Hex, "\n")
    print("sp    ", u.sp as Hex, "\n")
    print("pc    ", u.pc as Hex, "\n")
    print("flags ", u.flags as Hex, "\n")
    print("cs    ", u.cs as Hex, "\n")
    print("fs    ", u.fs as Hex, "\n")
    print("gs    ", u.gs as Hex, "\n")
}

extern function sigpanictramp()
