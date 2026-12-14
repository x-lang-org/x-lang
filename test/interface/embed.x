// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test methods derived from embedded interface values.

// X 0.0.1 — test/interface/embed.x
module main

import os

export const VALUE = 1e12

export interface Inter {
    function m() -> int64
}

export type T = int64

export function (t: T).m() -> int64 {
    return t as int64
}

let t = VALUE as T

let pt = &t

let ti: Inter = t

export struct S {
    export inter: Inter,
}

export function (self_recv: S).m() -> int64 {
    return self_recv.inter.m()
}

let s = S { inter: ti }

let ps = &s

let mutable i: Inter

let ok = true

function check(s: string, v: int64) {
    if v != VALUE {
        println(s, v)
        ok = false
    }
}

function main() {
    check("t.M()", t.m())
    check("pt.M()", pt.m())
    check("ti.M()", ti.m())
    check("s.M()", s.inter.m())
    check("ps.M()", ps.inter.m())
    i = t
    check("i = t; i.M()", i.m())
    i = pt
    check("i = pt; i.M()", i.m())
    i = s
    check("i = s; i.M()", i.m())
    i = ps
    check("i = ps; i.M()", i.m())
    if not ok {
        println("BUG: interface10")
        os::exit(1)
    }
}
