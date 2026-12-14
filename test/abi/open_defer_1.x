// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// For #45062, miscompilation of open defer of method invocation

// X 0.0.1 — test/abi/open_defer_1.x
module main

function main() {
    let x: integer = -1
    let y: integer = -2
    let z: integer = -3
    f(x, y, z)
}

//x:noinline
export function f(x: integer, y: integer, z: integer) {
    defer i.m(x, y, z)
    defer function() {
        recover()
    }()
    panic("XXX")
}

export type T = integer

export function (t: &T).m(x: integer, y: integer, z: integer) {
    if x == -1 and y == -2 and z == -3 {
        return
    }
    println("FAIL: Expected -1, -2, -3, but x, y, z =", x, y, z)
}

let t: T = 42

export interface I {
    function m(x: integer, y: integer, z: integer)
}

let i: I = &t
