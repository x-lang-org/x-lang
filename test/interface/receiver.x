// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test Implicit methods for embedded types and
// mixed pointer and non-pointer receivers.

// X 0.0.1 — test/interface/receiver.x
module main

export type T = integer

let mutable nv: integer

let mutable np: integer

export function (t: T).v() {
    if t != 42 {
        panic(t)
    }
    nv += 1
}

export function (t: &T).p() {
    if *t != 42 {
        println(t, *t)
        panic("fail")
    }
    np += 1
}

export interface V {
    function v()
}

export interface P {
    function p()
    function v()
}

export struct S {
    export t: T,
}

export function (self_recv: &S).p() {
    self_recv.t.p()
}

export function (self_recv: S).v() {
    self_recv.t.v()
}

export struct SP {
    export t: &T,
}

export function (self_recv: SP).p() {
    self_recv.t.p()
}

export function (self_recv: SP).v() {
    self_recv.t.v()
}

function main() {
    let mutable t: T = 0
    let mutable v: V = nil
    let mutable p: P = nil
    t = 42
    t.p()
    t.v()
    v = t
    v.v()
    p = &t
    p.p()
    p.v()
    v = &t
    v.v()
    let i: any = t
    {
        let (_, ok) = try_as<P>(i)
        if ok {
            println("dynamic i.(P) succeeded incorrectly")
            panic("fail")
        }
    }
    let mutable s = S {}
    s.t = 42
    s.t.p()
    s.t.v()
    v = s
    s.t.v()
    p = &s
    p.p()
    p.v()
    v = &s
    v.v()
    let j: any = s
    {
        let (_, ok) = try_as<P>(j)
        if ok {
            println("dynamic j.(P) succeeded incorrectly")
            panic("fail")
        }
    }
    let mutable sp = SP {}
    sp.t = &t
    sp.t.p()
    sp.t.v()
    v = sp
    sp.t.v()
    p = &sp
    p.p()
    p.v()
    v = &sp
    v.v()
    p = sp
    p.p()
    p.v()
    if nv != 13 or np != 7 {
        println("bad count", nv, np)
        panic("fail")
    }
}
