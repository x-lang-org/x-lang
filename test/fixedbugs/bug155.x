// build
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug155.x
module main

const BIG: uint64 = 1 << 63

function f(a: uint64) -> uint64 {
    return a << BIG
}

function main() {
    f(1)
}
