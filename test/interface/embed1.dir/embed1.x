// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that embedded interface types can have local methods.

// X 0.0.1 — test/interface/embed1.dir/embed1.x
module main

export type T = integer

function (t: T).m() {
}

export interface I {
    private function m()
}

export interface J extends I {}

export interface PI = I

export interface PJ = J

function main() {
    let mutable i: I = nil
    let mutable j: J = nil
    let t: T = 0
    i = t
    j = t
    _ = i
    _ = j
    i = j
    _ = i
    j = i
    _ = j
    let mutable pi: PI = nil
    let mutable pj: PJ = nil
    let pt: T = any::zero()
    pi = pt
    pj = pt
    _ = pi
    _ = pj
    pi = pj
    _ = pi
    pj = pi
    _ = pj
}
