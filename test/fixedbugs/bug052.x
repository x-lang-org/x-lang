// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug052.x
module main

function main() {
    let c = 10
    let d = 7
    let mutable x: [integer; 10] = ([integer; 10])::zero()
    let i = 0
    x[i] = c / d
}
