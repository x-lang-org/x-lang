// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test methods on slices.

// X 0.0.1 — test/method3.x
module main

export type T = [integer]

export function (t: T).len() -> integer {
    return t.length()
}

export interface I {
    function len() -> integer
}

function main() {
    let mutable t: T = [0, 1, 2, 3, 4]
    let mutable i: I = nil
    i = t
    if i.len() != 5 {
        println("i.Len", i.len())
        panic("fail")
    }
    if T::len(t) != 5 {
        println("T.Len", T::len(t))
        panic("fail")
    }
    if (&T)::len(&t) != 5 {
        println("(*T).Len", (&T)::len(&t))
        panic("fail")
    }
}
