// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo did not make a copy of a value receiver when using a
// goroutine to call a method.

// X 0.0.1 — test/fixedbugs/bug512.x
module main

import sync
import sync.atomic

let mutable wg: sync::WaitGroup

export struct S {
    i1: int32,
    i2: int32,
}

let mutable done: int32

export function (mutable s: S).check(v1: int32, v2: int32) {
    loop {
        {
            let g1 = atomic::load_int32(&s.i1)
            if v1 != g1 {
                panic(g1)
            }
        }
        {
            let g2 = atomic::load_int32(&s.i2)
            if v2 != g2 {
                panic(g2)
            }
        }
        if atomic::load_int32(&done) != 0 {
            break
        }
    }
    wg.done()
}

export function f() {
    let mutable s = S { i1: 1, i2: 2 }
    concurrently { s.check(1, 2) }
    atomic::store_int32(&s.i1, 3)
    atomic::store_int32(&s.i2, 4)
    atomic::store_int32(&done, 1)
}

function main() {
    wg.add(1)
    f()
    wg.wait()
}
