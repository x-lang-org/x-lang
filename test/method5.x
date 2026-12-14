// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/method5.x
module main

export interface Tinter {
    function m(_: integer, _: byte) -> (byte, integer)
}

export type Tsmallv = byte

export function (v: Tsmallv).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (v as integer))
}

export type Tsmallp = byte

export function (p: &Tsmallp).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + ((*p) as integer))
}

export type Twordv = uintptr

export function (v: Twordv).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (v as integer))
}

export type Twordp = uintptr

export function (p: &Twordp).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + ((*p) as integer))
}

export type Tbigv = [uintptr; 2]

export function (v: Tbigv).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (v[0] as integer) + (v[1] as integer))
}

export type Tbigp = [uintptr; 2]

export function (p: &Tbigp).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (p[0] as integer) + (p[1] as integer))
}

type Tsmallv_inner = byte

function (v: Tsmallv_inner).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (v as integer))
}

type Tsmallp_inner = byte

function (p: &Tsmallp_inner).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + ((*p) as integer))
}

type Twordv_inner = uintptr

function (v: Twordv_inner).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (v as integer))
}

type Twordp_inner = uintptr

function (p: &Twordp_inner).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + ((*p) as integer))
}

type Tbigv_inner = [uintptr; 2]

function (v: Tbigv_inner).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (v[0] as integer) + (v[1] as integer))
}

type Tbigp_inner = [uintptr; 2]

function (p: &Tbigp_inner).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (p[0] as integer) + (p[1] as integer))
}

interface Tinter_inner {
    private function m(_: integer, _: byte) -> (byte, integer)
}

export struct T1 {
    export t2: T2,
}

export function (self_recv: T1).m(x: integer, b: byte) -> (byte, integer) {
    return self_recv.t2.t3.t4.m(x, b)
}

export struct T2 {
    export t3: &T3,
}

export function (self_recv: T2).m(x: integer, b: byte) -> (byte, integer) {
    return self_recv.t3.t4.m(x, b)
}

export struct T3 {
    export t4: &T4,
}

export function (self_recv: T3).m(x: integer, b: byte) -> (byte, integer) {
    return self_recv.t4.m(x, b)
}

export struct T4 {}

export function (t4: T4).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + 40)
}

let failed = false

export function check_i(name: string, i: Tinter, inc: integer) {
    let (b, x) = i.m(1000, 99)
    if b != 99 or x != 1000 + inc {
        failed = true
        print(name, ".M(1000, 99) = ", b, ", ", x, " want 99, ", 1000 + inc, "\n")
    }
    check_f("(i=" + name + ")", i.m, inc)
}

export function check_f(name: string, f: (integer, byte) -> (byte, integer), inc: integer) {
    let (b, x) = f(1000, 99)
    if b != 99 or x != 1000 + inc {
        failed = true
        print(name, "(1000, 99) = ", b, ", ", x, " want 99, ", 1000 + inc, "\n")
    }
}

function check_i_inner(name: string, i: Tinter_inner, inc: integer) {
    let (b, x) = i.m(1000, 99)
    if b != 99 or x != 1000 + inc {
        failed = true
        print(name, ".m(1000, 99) = ", b, ", ", x, " want 99, ", 1000 + inc, "\n")
    }
    check_f_inner("(i=" + name + ")", i.m, inc)
}

function check_f_inner(name: string, f: (integer, byte) -> (byte, integer), inc: integer) {
    let (b, x) = f(1000, 99)
    if b != 99 or x != 1000 + inc {
        failed = true
        print(name, "(1000, 99) = ", b, ", ", x, " want 99, ", 1000 + inc, "\n")
    }
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("not panicking")
        }
    }()
    f()
}

function should_not_panic(f: () -> unit) {
    f()
}

function main() {
    let mutable sv = 1 as Tsmallv
    check_i("sv", sv, 1)
    check_f("sv.M", sv.m, 1)
    check_f("(&sv).M", (&sv).m, 1)
    let mutable psv = &sv
    check_i("psv", psv, 1)
    check_f("psv.M", psv.m, 1)
    check_f("(*psv).M", (*psv).m, 1)
    let mutable sp = 2 as Tsmallp
    check_i("&sp", &sp, 2)
    check_f("sp.M", sp.m, 2)
    check_f("(&sp).M", (&sp).m, 2)
    let mutable psp = &sp
    check_i("psp", psp, 2)
    check_f("psp.M", psp.m, 2)
    check_f("(*psp).M", (*psp).m, 2)
    let mutable wv = 3 as Twordv
    check_i("wv", wv, 3)
    check_f("wv.M", wv.m, 3)
    check_f("(&wv).M", (&wv).m, 3)
    let mutable pwv = &wv
    check_i("pwv", pwv, 3)
    check_f("pwv.M", pwv.m, 3)
    check_f("(*pwv).M", (*pwv).m, 3)
    let mutable wp = 4 as Twordp
    check_i("&wp", &wp, 4)
    check_f("wp.M", wp.m, 4)
    check_f("(&wp).M", (&wp).m, 4)
    let mutable pwp = &wp
    check_i("pwp", pwp, 4)
    check_f("pwp.M", pwp.m, 4)
    check_f("(*pwp).M", (*pwp).m, 4)
    let mutable bv = ([uintptr; 2]) { 5, 6 } as Tbigv
    let mutable pbv = &bv
    check_i("bv", bv, 11)
    check_f("bv.M", bv.m, 11)
    check_f("(&bv).M", (&bv).m, 11)
    check_i("pbv", pbv, 11)
    check_f("pbv.M", pbv.m, 11)
    check_f("(*pbv).M", (*pbv).m, 11)
    let mutable bp = ([uintptr; 2]) { 7, 8 } as Tbigp
    check_i("&bp", &bp, 15)
    check_f("bp.M", bp.m, 15)
    check_f("(&bp).M", (&bp).m, 15)
    let mutable pbp = &bp
    check_i("pbp", pbp, 15)
    check_f("pbp.M", pbp.m, 15)
    check_f("(*pbp).M", (*pbp).m, 15)
    let mutable sv_1 = 1 as Tsmallv_inner
    check_i_inner("_sv", sv_1, 1)
    check_f_inner("_sv.m", sv_1.m, 1)
    check_f_inner("(&_sv).m", (&sv_1).m, 1)
    let mutable psv_1 = &sv_1
    check_i_inner("_psv", psv_1, 1)
    check_f_inner("_psv.m", psv_1.m, 1)
    check_f_inner("(*_psv).m", (*psv_1).m, 1)
    let mutable sp_1 = 2 as Tsmallp_inner
    check_i_inner("&_sp", &sp_1, 2)
    check_f_inner("_sp.m", sp_1.m, 2)
    check_f_inner("(&_sp).m", (&sp_1).m, 2)
    let mutable psp_1 = &sp_1
    check_i_inner("_psp", psp_1, 2)
    check_f_inner("_psp.m", psp_1.m, 2)
    check_f_inner("(*_psp).m", (*psp_1).m, 2)
    let mutable wv_1 = 3 as Twordv_inner
    check_i_inner("_wv", wv_1, 3)
    check_f_inner("_wv.m", wv_1.m, 3)
    check_f_inner("(&_wv).m", (&wv_1).m, 3)
    let mutable pwv_1 = &wv_1
    check_i_inner("_pwv", pwv_1, 3)
    check_f_inner("_pwv.m", pwv_1.m, 3)
    check_f_inner("(*_pwv).m", (*pwv_1).m, 3)
    let mutable wp_1 = 4 as Twordp_inner
    check_i_inner("&_wp", &wp_1, 4)
    check_f_inner("_wp.m", wp_1.m, 4)
    check_f_inner("(&_wp).m", (&wp_1).m, 4)
    let mutable pwp_1 = &wp_1
    check_i_inner("_pwp", pwp_1, 4)
    check_f_inner("_pwp.m", pwp_1.m, 4)
    check_f_inner("(*_pwp).m", (*pwp_1).m, 4)
    let mutable bv_1 = ([uintptr; 2]) { 5, 6 } as Tbigv_inner
    let mutable pbv_1 = &bv_1
    check_i_inner("_bv", bv_1, 11)
    check_f_inner("_bv.m", bv_1.m, 11)
    check_f_inner("(&_bv).m", (&bv_1).m, 11)
    check_i_inner("_pbv", pbv_1, 11)
    check_f_inner("_pbv.m", pbv_1.m, 11)
    check_f_inner("(*_pbv).m", (*pbv_1).m, 11)
    let mutable bp_1 = ([uintptr; 2]) { 7, 8 } as Tbigp_inner
    check_i_inner("&_bp", &bp_1, 15)
    check_f_inner("_bp.m", bp_1.m, 15)
    check_f_inner("(&_bp).m", (&bp_1).m, 15)
    let mutable pbp_1 = &bp_1
    check_i_inner("_pbp", pbp_1, 15)
    check_f_inner("_pbp.m", pbp_1.m, 15)
    check_f_inner("(*_pbp).m", (*pbp_1).m, 15)
    let mutable t4 = T4 {}
    let mutable t3 = T3 { t4: &t4 }
    let mutable t2 = T2 { t3: &t3 }
    let mutable t1 = T1 { t2: t2 }
    check_i("t4", t4, 40)
    check_i("&t4", &t4, 40)
    check_i("t3", t3, 40)
    check_i("&t3", &t3, 40)
    check_i("t2", t2, 40)
    check_i("&t2", &t2, 40)
    check_i("t1", t1, 40)
    check_i("&t1", &t1, 40)
    let mutable f: (integer, byte) -> (byte, integer) = nil
    should_panic(function() {
        psv = nil
        f = psv.m
    })
    should_panic(function() {
        pwv = nil
        f = pwv.m
    })
    should_panic(function() {
        pbv = nil
        f = pbv.m
    })
    should_panic(function() {
        let i: Tinter = nil
        f = i.m
    })
    should_panic(function() {
        psv_1 = nil
        f = psv_1.m
    })
    should_panic(function() {
        pwv_1 = nil
        f = pwv_1.m
    })
    should_panic(function() {
        pbv_1 = nil
        f = pbv_1.m
    })
    should_panic(function() {
        let i_1: Tinter_inner = nil
        f = i_1.m
    })
    should_panic(function() {
        let t1 = T1 {}
        f = t1.t2.t3.t4.m
    })
    should_panic(function() {
        let t2 = T2 {}
        f = t2.t3.t4.m
    })
    should_panic(function() {
        let t3: &T3 = nil
        f = t3.t4.m
    })
    should_panic(function() {
        let t3 = T3 {}
        f = t3.t4.m
    })
    if f != nil {
        panic("something set f")
    }
    should_not_panic(function() {
        psp = nil
        f = psp.m
    })
    should_not_panic(function() {
        pwp = nil
        f = pwp.m
    })
    should_not_panic(function() {
        pbp = nil
        f = pbp.m
    })
    should_not_panic(function() {
        psp_1 = nil
        f = psp_1.m
    })
    should_not_panic(function() {
        pwp_1 = nil
        f = pwp_1.m
    })
    should_not_panic(function() {
        pbp_1 = nil
        f = pbp_1.m
    })
    should_not_panic(function() {
        let t4 = T4 {}
        f = t4.m
    })
    if f == nil {
        panic("nothing set f")
    }
}
