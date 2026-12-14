// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test method expressions with arguments.

// X 0.0.1 — test/method4.dir/method4a.x
module method4a

export type T1 = integer

export struct T2 {
    export f: integer,
}

export interface I1 {
    function sum(_: [integer], _: integer) -> integer
}

export interface I2 {
    function sum(a: [integer], b: integer) -> integer
}

export function (i: T1).sum(a: [integer], b: integer) -> integer {
    let mutable r = (i as integer) + b
    for v in a {
        r += v
    }
    return r
}

export function (p: &T2).sum(a: [integer], b: integer) -> integer {
    let mutable r = p.f + b
    for v in a {
        r += v
    }
    return r
}
