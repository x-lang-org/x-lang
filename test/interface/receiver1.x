// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify compiler complains about missing implicit methods.
// Does not compile.

// X 0.0.1 — test/interface/receiver1.x
module main

export type T = integer

export extern function (t: T).v()

export extern function (t: &T).p()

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
    let mutable s = S {}
    let mutable sp = SP {}
    v = t
    p = t
    (_, _) = (v, p)
    v = &t
    p = &t
    (_, _) = (v, p)
    v = s
    p = s
    (_, _) = (v, p)
    v = &s
    p = &s
    (_, _) = (v, p)
    v = sp
    p = sp
    (_, _) = (v, p)
    v = &sp
    p = &sp
    (_, _) = (v, p)
}
