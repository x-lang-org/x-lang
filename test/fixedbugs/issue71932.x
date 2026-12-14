// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue71932.x
module main

import runtime

export const C = 16

export type T = [byte; C * C]

function main() {
    let mutable ts: [&T] = nil
    {
        let mutable i = 0
        while i < 100 {
            let t = &T::zero()
            if i % 2 == 0 {
                ts = ts.appending(t)
            }
            i += 1
        }
    }
    runtime::gc()
    for t in ts {
        f(t, C, C)
    }
}

//x:noinline
function f(mutable t: &T, i: uint, j: uint) {
    if i == 0 or i > C or j == 0 or j > C {
        return
    }
    let mutable p = &t[i * j - 1]
    *p = 0
    runtime::gc()
    *p = 0
}
