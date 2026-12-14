// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue21963.x
module main

import fmt
import runtime

//x:noinline
function f(x: [int32], y: &int8) -> int32 {
    let c = (*y) as int16 as int32
    runtime::gc()
    return x[0] * c
}

function main() {
    let x = ([int32; 1]) { 5 }
    let mutable y: int8 = -1
    {
        let got = f(x[..], &y)
        let want = (-5) as int32
        if got != want {
            panic(fmt::sprintf("wanted %d, got %d", want, got))
        }
    }
}
