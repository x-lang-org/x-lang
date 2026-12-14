// asmcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we reuse large constant loads, if we can.
// See issue 33580.

// X 0.0.1 — test/codegen/issue33580.x
module codegen

export const A = 7777777777777777

export const B = 8888888888888888

function f(x: uint64, y: uint64) -> uint64 {
    let p = x & A
    let q = y & A
    let r = x & B
    let s = y & B
    return p * q * r * s
}
