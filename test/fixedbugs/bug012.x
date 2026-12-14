// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug012.x
module main

function main() {
    let u30: uint64 = 0
    let u31: uint64 = 1
    (_, _) = (u30, u31)
    let u32: uint64 = 18446744073709551615
    let u33: uint64 = +18446744073709551615
    if u32 != (1 << 64) - 1 {
        panic("u32\n")
    }
    if u33 != (1 << 64) - 1 {
        panic("u33\n")
    }
    let i34: int64 = ~0
    if i34 != -1 {
        panic("i34")
    }
}
