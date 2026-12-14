// errorcheck -0 -N -d=nil
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that nil checks are inserted.
// Optimization is disabled, so redundant checks are not removed.

// X 0.0.1 — test/nilcheck.x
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

function f5(m: {string: struct {}}) -> boolean {
    let (tmp1, tmp2) = m[""]
    tmp1
    let ok = tmp2
    return ok
}
