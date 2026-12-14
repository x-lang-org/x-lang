// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue62360.x
module main

import fmt
import math.big

//x:noinline
function f(x: uint32) -> &big::Int {
    return big::new_int(x as int64)
}

function main() {
    let mutable b = f(0xffffffff)
    let c = big::new_int(0xffffffff)
    if b.cmp(c) != 0 {
        panic(fmt::sprintf("b:%x c:%x", b, c))
    }
}
