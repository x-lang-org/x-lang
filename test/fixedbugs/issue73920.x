// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73920.x
module main

function call_recover() {
    if recover() != nil {
        println("recovered")
    }
}

export type T = integer

export function (&T).m() {
    call_recover()
}

export struct S {
    export t: &T,
}

export function (self_recv: S).m() {
    self_recv.t.m()
}

let p = &S { t: &T::zero() }

let fn = (&S)::m

function main() {
    must_panic(function() {
        defer fn(p)
        panic("XXX")
    })
}

function must_panic(f: () -> unit) {
    defer function() {
        let r = recover()
        if r == nil {
            panic("didn't panic")
        }
    }()
    f()
}
