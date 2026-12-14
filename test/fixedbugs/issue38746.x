// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue38746.x
module main

let mutable g: &uint64

function main() {
    let mutable v: uint64 = 0
    g = &v
    v &= ~((1 << 31) as uint64)
    v |= 1 << 63
    v &= ~((1 << 63) as uint64)
}
