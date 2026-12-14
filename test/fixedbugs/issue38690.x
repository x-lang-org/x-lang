// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure that literal value can be passed to struct
// blank field of array/struct type, see issue #38690.

// X 0.0.1 — test/fixedbugs/issue38690.x
module main

export alias A1 = [integer; 0]

export alias A2 = [integer; 1]

export struct S1 {}

export struct S2 {
    x: integer,
}

export alias S3 = struct {}

export alias S4 = struct { x: integer }

export struct S {
    x: integer,
    _pad0: [integer; 0],
    _pad1: [integer; 1],
    _a1_2: A1,
    _a2_3: A2,
    _s1_4: S1,
    _s2_5: S2,
    _s3_6: S3,
    _s4_7: S4,
    _pad8: [S4; 1],
}

let s = S {
    x: 1,
    _pad0: ([integer; 0])::zero(),
    _pad1: ([integer; 1]) { 1 },
    _a1_2: A1::zero(),
    _a2_3: A2 { 1 },
    _s1_4: S1 {},
    _s2_5: S2 { x: 1 },
    _s3_6: S3 {},
    _s4_7: S4 { x: 1 },
    _pad8: ([S4; 1])::zero(),
}

function main() {
    f1()
    must_panic(f2)
    must_panic(f3)
}

function f1() {
    _ = S {
        x: 1,
        _pad0: ([integer; 0])::zero(),
        _pad1: ([integer; 1]) { 1 },
        _a1_2: A1::zero(),
        _a2_3: A2 { 1 },
        _s1_4: S1 {},
        _s2_5: S2 { x: 1 },
        _s3_6: S3 {},
        _s4_7: S4 { x: 1 },
        _pad8: ([S4; 1])::zero(),
    }
}

function f2() {
    _ = S {
        x: 1,
        _pad0: ([integer; 0])::zero(),
        _pad1: ([integer; 1]) { 1 },
        _a1_2: A1::zero(),
        _a2_3: A2 { 1 },
        _s1_4: S1 {},
        _s2_5: S2 { x: 1 },
        _s3_6: S3 {},
        _s4_7: function() -> S4 {
            panic("")
        }(),
        _pad8: ([S4; 1])::zero(),
    }
}

function f3() {
    _ = S {
        x: 1,
        _pad0: ([integer; 0])::zero(),
        _pad1: ([integer; 1]) { 1 },
        _a1_2: A1::zero(),
        _a2_3: A2 { 1 },
        _s1_4: S1 {},
        _s2_5: S2 { x: 1 },
        _s3_6: S3 {},
        _s4_7: S4 { x: 1 },
        _pad8: function() -> [S4; 1] {
            panic("")
        }(),
    }
}

function must_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("expected panic, got nil")
        }
    }()
    f()
}
