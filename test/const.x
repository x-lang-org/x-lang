// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple boolean and numeric constants.

// X 0.0.1 — test/const.x
module main

import os

const C0 = 0

const CM1 = -1

const CHUGE = 1 << 100

const CHUGE_1 = CHUGE - 1

const C1 = CHUGE >> 100

const C3DIV2 = 3 / 2

const C1E3 = 1e3

const RSH1 = 1e100 >> 1000

const RSH2 = 1e302 >> 1000

const CTRUE = true

const CFALSE = not CTRUE

const F0 = 0.0

const FM1 = -1.

const FHUGE: float = 1 << 100

const FHUGE_1: float = CHUGE - 1

const F1: float = CHUGE >> 100

const F3DIV2 = 3. / 2.

const F1E3: float = 1e3

function assert(t: boolean, s: string) {
    if not t {
        panic(s)
    }
}

function ints() {
    assert(C0 == 0, "c0")
    assert(C1 == 1, "c1")
    assert(CHUGE > CHUGE_1, "chuge")
    assert(CHUGE_1 + 1 == CHUGE, "chuge 1")
    assert(CHUGE + CM1 + 1 == CHUGE, "cm1")
    assert(C3DIV2 == 1, "3/2")
    assert(C1E3 == 1000, "c1e3 int")
    assert(C1E3 == 1e3, "c1e3 float")
    assert(RSH1 == 0, "rsh1")
    assert(RSH2 == 9, "rsh2")
    let mutable i: integer = 0
    i = C0
    assert(i == C0, "i == c0")
    i = CM1
    assert(i == CM1, "i == cm1")
    i = C1
    assert(i == C1, "i == c1")
    i = C3DIV2
    assert(i == C3DIV2, "i == c3div2")
    i = C1E3
    assert(i == C1E3, "i == c1e3")
    let mutable f: float = 0.0
    f = C0
    assert(f == C0, "f == c0")
    f = CM1
    assert(f == CM1, "f == cm1")
    f = CHUGE
    assert(f == CHUGE, "f == chuge")
    f = CHUGE_1
    assert(f == CHUGE_1, "f == chuge_1")
    f = C1
    assert(f == C1, "f == c1")
    f = C3DIV2
    assert(f == C3DIV2, "f == c3div2")
    f = C1E3
    assert(f == C1E3, "f == c1e3")
}

function floats() {
    assert(F0 == C0, "f0")
    assert(F1 == C1, "f1")
    if os::getenv("GOSSAINTERP") == "" {
        assert(FHUGE == FHUGE_1, "fhuge")
    }
    assert(FHUGE_1 + 1 == FHUGE, "fhuge 1")
    assert(FHUGE + FM1 + 1 == FHUGE, "fm1")
    assert(F3DIV2 == 1.5, "3./2.")
    assert(F1E3 == 1000, "f1e3 int")
    assert(F1E3 == 1.e3, "f1e3 float")
    let mutable i: integer = 0
    i = F0
    assert(i == F0, "i == f0")
    i = FM1
    assert(i == FM1, "i == fm1")
    let mutable f: float = 0.0
    f = F0
    assert(f == F0, "f == f0")
    f = FM1
    assert(f == FM1, "f == fm1")
    f = FHUGE
    assert(f == FHUGE, "f == fhuge")
    f = FHUGE_1
    assert(f == FHUGE_1, "f == fhuge_1")
    f = F1
    assert(f == F1, "f == f1")
    f = F3DIV2
    assert(f == F3DIV2, "f == f3div2")
    f = F1E3
    assert(f == F1E3, "f == f1e3")
}

function interfaces() {
    let nil_n: any = nil
    let nil_i: &integer = nil
    let mutable five = 5
    nil == nil as any
    nil as any == nil
    let ii = function(i1: any, i2: any) -> boolean {
        return i1 == i2
    }
    let ni = function(n: any, i: integer) -> boolean {
        return n == i
    }
    let in = function(i: integer, n: any) -> boolean {
        return i == n
    }
    let pi = function(p: &integer, i: any) -> boolean {
        return p == i
    }
    let ip = function(i: any, p: &integer) -> boolean {
        return i == p
    }
    assert((nil as any == nil as any) == ii(nil_n, nil_n), "for interface{}==interface{} compiler == runtime")
    assert((nil as &integer == nil as any) == pi(nil_i, nil_n), "for *int==interface{} compiler == runtime")
    assert((nil as any == nil as &integer) == ip(nil_n, nil_i), "for interface{}==*int compiler == runtime")
    assert((&five == nil as any) == pi(&five, nil_n), "for interface{}==*int compiler == runtime")
    assert((nil as any == &five) == ip(nil_n, &five), "for interface{}==*int compiler == runtime")
    assert((5 == 5 as any) == ni(five, five), "for int==interface{} compiler == runtime")
    assert((5 as any == 5) == in(five, five), "for interface{}==int comipiler == runtime")
}

// Test that typed floating-point and complex arithmetic
// is computed with correct precision.
function truncate() {
    const X30 = 1 << 30
    const X60 = 1 << 60
    const STATIC_F32 = (X30 as float32) + 1 - X30
    const STATIC_F64 = (X60 as float) + 1 - X60
    const STATIC_C64 = (X30 as complex32) + 1 - X30
    const STATIC_C128 = (X60 as complex64) + 1 - X60
    let mutable dynamic_f32 = X30 as float32
    dynamic_f32 += 1
    dynamic_f32 -= X30
    let mutable dynamic_f64 = X60 as float
    dynamic_f64 += 1
    dynamic_f64 -= X60
    let mutable dynamic_c64 = X30 as complex32
    dynamic_c64 += 1
    dynamic_c64 -= X30
    let mutable dynamic_c128 = X60 as complex64
    dynamic_c128 += 1
    dynamic_c128 -= X60
    assert(STATIC_F32 == 0, "staticF32 == 0")
    assert(STATIC_F64 == 0, "staticF64 == 0")
    assert(dynamic_f32 == 0, "dynamicF32 == 0")
    assert(dynamic_f64 == 0, "dynamicF64 == 0")
    assert(STATIC_C64 == 0, "staticC64 == 0")
    assert(STATIC_C128 == 0, "staticC128 == 0")
    assert(dynamic_c64 == 0, "dynamicC64 == 0")
    assert(dynamic_c128 == 0, "dynamicC128 == 0")
}

function main() {
    ints()
    floats()
    interfaces()
    truncate()
    assert(CTRUE == true, "ctrue == true")
    assert(CFALSE == false, "cfalse == false")
}
