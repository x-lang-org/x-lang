// build
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73491.x
module main

export type T = integer

export const K: T = 5

export struct P {
    a: [&byte; K],
}

//x:noinline
function f(mutable p: &P) {
    {
        let mutable i: T = 0
        while i < K {
            p.a[i] = nil
            i += 1
        }
    }
}

function main() {
    f(nil)
}
