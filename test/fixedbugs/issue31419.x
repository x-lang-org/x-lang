// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 31419: race in getitab when two goroutines try
// to do the same failed interface conversion.

// X 0.0.1 — test/fixedbugs/issue31419.x
module main

export type T = integer

export function (t: T).m() {
}

export interface I {
    function m()
    function m2()
}

let mutable t: T

let e: any = &t

let ok = false

let ch = Channel<integer>::new()

function main() {
    (_, ok) = try_as<I>(e)
    concurrently { f() }
    let mutable i: I = nil
    {
        let mutable k = 0
        while k < 10000 {
            (i, ok) = try_as<I>(e)
            if ok {
                println("iteration", k, "i =", i, "&t =", &t)
                panic("conversion succeeded")
            }
            k += 1
        }
    }
    ch.receive()
}

function f() {
    {
        let mutable i = 0
        while i < 10000 {
            f1()
            i += 1
        }
    }
    ch.send(1)
}

function f1() {
    defer function() {
        let err = recover()
        if err == nil {
            panic("did not panic")
        }
    }()
    let i = assert_as<I>(e)
    _ = i
}
