// errorcheck -0 -d=nil
//x:build !wasm && !aix
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that nil checks are removed.
// Optimization is enabled.

// X 0.0.1 — test/nilptr3.x
module p

export struct Struct {
    export x: integer,
    export y: float,
}

export struct BigStruct {
    export x: integer,
    export y: float,
    export a: [integer; 1 << 20],
    export z: string,
}

export struct Empty {}

export struct Empty1 {
    export empty: Empty,
}

let mutable intp: &integer

let mutable arrayp: &[integer; 10]

let mutable array0p: &[integer; 0]

let mutable bigarrayp: &[integer; 1 << 26]

let mutable structp: &Struct

let mutable bigstructp: &BigStruct

let mutable emptyp: &Empty

let mutable empty1p: &Empty1

function f1() {
    _ = *intp
    _ = *arrayp
    _ = *array0p
    _ = *array0p
    _ = *intp
    _ = *arrayp
    _ = *structp
    _ = *emptyp
    _ = *arrayp
}

function f2() {
    let intp: &integer = nil
    let arrayp: &[integer; 10] = nil
    let array0p: &[integer; 0] = nil
    let bigarrayp: &[integer; 1 << 20] = nil
    let structp: &Struct = nil
    let bigstructp: &BigStruct = nil
    let emptyp: &Empty = nil
    let empty1p: &Empty1 = nil
    _ = *intp
    _ = *arrayp
    _ = *array0p
    _ = *array0p
    _ = *intp
    _ = *arrayp
    _ = *structp
    _ = *emptyp
    _ = *arrayp
    _ = *bigarrayp
    _ = *bigstructp
    _ = *empty1p
}

extern function fx10k() -> &[integer; 10000]

let mutable b: boolean

function f3(mutable x: &[integer; 10000]) {
    _ = x[9999]
    loop {
        if x[9999] != 0 {
            break
        }
    }
    x = fx10k()
    _ = x[9999]
    if b {
        _ = x[9999]
    } else {
        _ = x[9999]
    }
    _ = x[9999]
    x = fx10k()
    if b {
        _ = x[9999]
    } else {
        _ = x[9999]
    }
    _ = x[9999]
    fx10k()
    _ = x[9999]
}

function f3a() {
    let mutable x = fx10k()
    let mutable y = fx10k()
    let z = fx10k()
    _ = &x[9]
    y = z
    _ = &x[9]
    x = y
    _ = &x[9]
}

function f3b() {
    let mutable x = fx10k()
    let mutable y = fx10k()
    _ = &x[9]
    y = x
    _ = &x[9]
    x = y
    _ = &x[9]
}

extern function fx10() -> &[integer; 10]

function f4(mutable x: &[integer; 10]) {
    _ = x[9]
    loop {
        if x[9] != 0 {
            break
        }
    }
    x = fx10()
    _ = x[9]
    if b {
        _ = x[9]
    } else {
        _ = x[9]
    }
    _ = x[9]
    x = fx10()
    if b {
        _ = x[9]
    } else {
        _ = &x[9]
    }
    _ = x[9]
    fx10()
    _ = x[9]
    x = fx10()
    let mutable y = fx10()
    _ = &x[9]
    y = x
    _ = &x[9]
    x = y
    _ = &x[9]
}

function m1(m: {integer: [byte; 80]}) -> byte {
    let v = m[3]
    return v[5]
}

function m2(m: {integer: [byte; 800]}) -> byte {
    let v = m[3]
    return v[5]
}

function m3(m: {integer: [byte; 80]}) -> (byte, boolean) {
    let (v, ok) = m[3]
    return (v[5], ok)
}

function m4(m: {integer: [byte; 800]}) -> (byte, boolean) {
    let (v, ok) = m[3]
    return (v[5], ok)
}

function p1() -> byte {
    let p = &([byte; 100])::zero()
    return p[5]
}

export struct SS {
    x: byte,
}

export struct TT {
    export ss: SS,
}

function f(mutable t: &TT) -> &byte {
    let mutable s = &t.ss
    return &s.x
}

// make sure not to do nil check for newobject
function f7() -> (&Struct, float) {
    let mutable t = &Struct {}
    let p = &t.y
    return (t, *p)
}

function f9() -> [integer] {
    let mutable x = &([integer; 1])::zero()
    x[0] = 1
    let y = x[..]
    return y
}

// See issue 42673.
function f10(p: &&integer) -> integer {
    return **p
}

function f11(x: [byte]) {
    let p = x as &[byte; 0]
    _ = *p
    let q = x as &[byte; 4]
    _ = *q
}
