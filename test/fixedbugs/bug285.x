// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test for issue 778: Map key values that are assignment
// compatible with the map key type must be accepted according
// to the spec: https://golang.org/doc/go_spec.html#Indexes .

// X 0.0.1 — test/fixedbugs/bug285.x
module main

export struct T2 {
    x: integer,
}

function (t: &T2).f() -> integer {
    return t.x
}

function main() {
    type B = boolean
    let b = false as B
    let mutable mb = ({B: integer})::new()
    mb[false] = 42
    mb[b] = 42
    type Z = integer
    let z = 0 as Z
    let mutable mz = ({Z: integer})::new()
    mz[0] = 42
    mz[z] = 42
    type S = string
    let s = "foo" as S
    let mutable ms = ({S: integer})::new()
    ms["foo"] = 42
    ms[s] = 42
    struct T {
        x: integer,
    }
    type P = &T
    let p = nil as P
    let mutable mp = ({P: integer})::new()
    mp[nil] = 42
    mp[p] = 42
    mp[&T { x: 7 }] = 42
    type C = Channel<integer>
    let c = C::new()
    let mutable mc = ({C: integer})::new()
    mc[nil] = 42
    mc[c] = 42
    mc[C::new()] = 42
    interface I1 {}
    interface I2 {
        private function f() -> integer
    }
    let i0: any = z
    let i1: I1 = p
    let mutable m0 = ({any: integer})::new()
    let mutable m1 = ({I1: integer})::new()
    let mutable m2 = ({I2: integer})::new()
    m0[i0] = 42
    m0[i1] = 42
    m0[z] = 42
    m0[&struct { x: integer } {}] = 42
    m0[p] = 42
    m0[false] = 42
    m0[17] = 42
    m0["foo"] = 42
    m1[i0] = 42
    m1[i1] = 42
    m1[&struct { x: integer } {}] = 42
    m1[false] = 42
    m1[17] = 42
    m1["foo"] = 42
    m2[&T2 {}] = 42
}
