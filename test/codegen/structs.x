// asmcheck
//x:build !goexperiment.cgocheck2
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/structs.x
module codegen

export struct Z1 {
    a: integer,
    b: integer,
    c: integer,
}

export function zero1(mutable t: &Z1) {
    *t = Z1 {}
}

export struct Z2 {
    a: &integer,
    b: &integer,
    c: &integer,
}

export function zero2(mutable t: &Z2) {
    *t = Z2 {}
}

export struct I1 {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
}

export function init1(mutable p: &I1) {
    *p = I1 { a: 1, b: 2, c: 3, d: 4 }
}
