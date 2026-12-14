// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file

// X 0.0.1 — test/fixedbugs/bug248.dir/bug2.x
module s

import "./bug0" as p0
import "./bug1" as p1

let mutable v0: p0::T

let mutable v1: p1::T

export interface I0 {
    function m(_: p0::T)
}

export interface I1 {
    function m(_: p1::T)
}

// T0 satisfies I0 and p0.I
type T0 = integer

export function (T0).m(_: p0::T) {
}

// T1 satisfies I1 and p1.I
type T1 = float

export function (T1).m(_: p1::T) {
}

// check static interface assignments
let i0: I0 = 0 as T0

let i1: I1 = 0 as T1

let i2: I0 = 0 as T1

let i3: I1 = 0 as T0

let p0i: p0::I = 0 as T0

let p1i: p1::I = 0 as T1

let p0i1: p0::I = 0 as T1

let p0i2: p1::I = 0 as T0

function foobar() {
    v0 = v1
    v1 = v0
    v0 = p0::t(v1)
    v1 = p1::t(v0)
    i0 = i1
    i1 = i0
    p0i = i1
    p1i = i0
    i0 = p1i
    i1 = p0i
    p0i = p1i
    p1i = p0i
    i0 = p0i
    p0i = i0
    i1 = p1i
    p1i = i1
}
