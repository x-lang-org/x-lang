// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50642.x
module main

import fmt

export struct Temp<T> {}

let mutable temp: any

let mutable temp1: any

let mutable ch: any

export function (it: Temp<T>).has_next() -> boolean {
    let mutable ok: boolean = false
    temp1 = assert_as<Channel<T>>(ch).receive()
    (temp, ok) = assert_as<Channel<T>>(ch).receive()
    return ok
}

export type MyInt = integer

export function (i: MyInt).string() -> string {
    return "a"
}

export interface Stringer {
    function string() -> string
}

export struct Temp2<T: Stringer> {}

let mutable temp2: Stringer

export function (it: Temp2<T>).has_next() -> string {
    let x: {integer: T} = nil
    let mutable ok: boolean = false
    (temp2, ok) = x[43]
    _ = ok
    return temp2.string()
}

function main() {
    let ch1 = Channel<integer>::new(2)
    ch1.send(5)
    ch1.send(6)
    ch = ch1
    let iter = Temp<integer> {}
    iter.has_next()
    let iter2 = Temp2<MyInt> {}
    {
        let got = iter2.has_next()
        let want = "a"
        if got != want {
            panic(fmt::sprintf("got %v, want %v", got, want))
        }
    }
}
