// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/defs_plan9_arm.go
module runtime

const PAGESIZE = 0x1000

struct Ureg {
    r0: uint32,
    r1: uint32,
    r2: uint32,
    r3: uint32,
    r4: uint32,
    r5: uint32,
    r6: uint32,
    r7: uint32,
    r8: uint32,
    r9: uint32,
    r10: uint32,
    r11: uint32,
    r12: uint32,
    sp: uint32,
    link: uint32,
    trap: uint32,
    psr: uint32,
    pc: uint32,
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
    return c.u.link as uintptr
}

function (mutable c: &Sigctxt).setpc(x: uintptr) {
    c.u.pc = x as uint32
}

function (mutable c: &Sigctxt).setsp(x: uintptr) {
    c.u.sp = x as uint32
}

function (mutable c: &Sigctxt).setlr(x: uintptr) {
    c.u.link = x as uint32
}

function (mutable c: &Sigctxt).savelr(x: uintptr) {
    c.u.r0 = x as uint32
}

function dumpregs(u: &Ureg) {
    print("r0    ", u.r0 as Hex, "\n")
    print("r1    ", u.r1 as Hex, "\n")
    print("r2    ", u.r2 as Hex, "\n")
    print("r3    ", u.r3 as Hex, "\n")
    print("r4    ", u.r4 as Hex, "\n")
    print("r5    ", u.r5 as Hex, "\n")
    print("r6    ", u.r6 as Hex, "\n")
    print("r7    ", u.r7 as Hex, "\n")
    print("r8    ", u.r8 as Hex, "\n")
    print("r9    ", u.r9 as Hex, "\n")
    print("r10   ", u.r10 as Hex, "\n")
    print("r11   ", u.r11 as Hex, "\n")
    print("r12   ", u.r12 as Hex, "\n")
    print("sp    ", u.sp as Hex, "\n")
    print("link  ", u.link as Hex, "\n")
    print("pc    ", u.pc as Hex, "\n")
    print("psr   ", u.psr as Hex, "\n")
}

extern function sigpanictramp()
