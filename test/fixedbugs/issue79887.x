// build
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue79887.x
module a

import math.bits

//x:noinline
function add(p: uint64, q: uint64, x: uint64, y: uint64) -> uint64 {
    let mutable c = 0 as uint64
    if p < q {
        c = 1
    }
    let (s, _) = bits::add64(x, y, c)
    return s
}

//x:noinline
function sub(p: uint64, q: uint64, x: uint64, y: uint64) -> uint64 {
    let mutable c = 0 as uint64
    if p < q {
        c = 1
    }
    let (s, _) = bits::sub64(x, y, c)
    return s
}
