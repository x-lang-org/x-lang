// asmcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/schedule.x
module codegen

import math.bits

function f(n: integer) -> integer {
    let mutable r = 0
    for i in 0..<n {
        r += i
    }
    return r
}

// addVW has loop body with both a flag-producing op and an induction-variable increment.
// It ensures that the induction increment doesn't get pointlessly spilled.
function add_vw_like(mutable z: [uint], x: [uint], y: uint) -> uint {
    let mutable c = y
    for i in 0..<z.length() {
        let (zi, cc) = bits::add(x[i], c, 0)
        z[i] = zi
        c = cc
    }
    return c
}
