// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test iota inside a function in a ConstSpec is accepted

// X 0.0.1 — test/fixedbugs/issue22344.x
module main

const ZERO = 0

const ONE = 1

const THREE = 3

function main() {
    const ZERO = 0
    const ONE = 1
    const THREE = 3
    ([integer; 3])::zero()
}
