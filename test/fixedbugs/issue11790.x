// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 11790: Incorrect error following named pointer dereference on field

// X 0.0.1 — test/fixedbugs/issue11790.x
module main

import fmt

export struct T0 {
    x: integer,
}

export function (&T0).m0() {
    fmt::println("M0")
}

export struct T2 {
    export t0: &T0,
}

export function (self_recv: T2).m0() {
    self_recv.t0.m0()
}

export type Q = &T2

function main() {
    let mutable t0 = T0 { x: 42 }
    let mutable t2 = T2 { t0: &t0 }
    let mutable q: Q = &t2
    fmt::println(q.t0.x)
    (*q).t0.m0()
}
