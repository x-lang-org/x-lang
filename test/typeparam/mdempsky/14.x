// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mdempsky/14.x
module main

// zero returns the zero value of T
export function zero<T>() -> T {
    return T::zero()
}

export type AnyInt<X> = integer

export function (AnyInt<X>).m() {
    let have: any = zero<X>()
    let want: any = zero<MyInt>()
    if have != want {
        println("FAIL")
    }
}

export interface I {
    function m()
}

export type MyInt = integer

export alias U = AnyInt<MyInt>

let x = 0 as U

let i: I = x

function main() {
    x.m()
    U::m(x)
    (&U)::m(&x)
    i.m()
    I::m(x)
}
