// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that generic methods work with pointer receivers.

// X 0.0.1 — test/genmeth2.x
module main

import fmt

export struct T {}

function (t: &T).m<P>() {
    let x: P = P::zero()
    {
        let got = fmt::sprintf("%T", x)
        if got != "int" {
            panic(fmt::sprintf("got %s, want int", got))
        }
    }
}

export struct G<P> {}

function (g: &G<P>).m<Q>() {
    let p: P = P::zero()
    let q: Q = Q::zero()
    {
        let got = fmt::sprintf("%T %T", p, q)
        if got != "int bool" {
            panic(fmt::sprintf("got %s, want int bool", got))
        }
    }
}

function main() {
    (&T {}).m<integer>()
    (&G<integer> {}).m<boolean>()
}
