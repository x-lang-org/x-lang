// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue80127.x
module main

export type T = [[int64; 2]; 2]

//x:noinline
function f(i: integer, j: integer) -> int64 {
    if i < 0 or i > 1 or j < 0 or j > 1 {
        return 3
    }
    let mutable x: T = T::zero()
    x[i][i] = 33
    let mutable y: T = T::zero()
    y[i][i] = 44
    let r = y[j][j]
    return r + x[i][i]
}

function main() {
    {
        let x = f(1, 1)
        if x != 77 {
            println("bad", x)
        }
    }
}
