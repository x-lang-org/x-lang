// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue81687.x
module p

function rotate(x: uint32, n: integer) -> uint32 {
    if n < 0 {
        let s = (-n) as uint
        return (x << s) | (x >> (32 - s))
    }
    let s = n as uint
    return (x >> s) | (x << (32 - s))
}

function f(x: uint32) -> uint32 {
    return rotate(rotate(x, 7), -7)
}
