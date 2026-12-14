// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43570.x
module main

import fmt

export type T = [&integer; 8]

//x:noinline
function f(x: integer) -> T {
    return T::zero()
}

//x:noinline
function g(x: integer, t: T) {
    if t != T::zero() {
        panic(fmt::sprintf("bad: %v", t))
    }
}

function main() {
    const N = 10000
    let mutable q: T = T::zero()
    function() {
        {
            let mutable i = 0
            while i < N {
                q = f(0)
                g(0, q)
                sink = ([byte])::with_length(1024)
                i += 1
            }
        }
    }()
}

let mutable sink: [byte]
