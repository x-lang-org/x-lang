// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 1664

// X 0.0.1 — test/fixedbugs/bug363.x
module main

function main() {
    let i: uint = 33
    let a = (1 << i) + 4.5
    println(a)
    let b = (1 << i) + 4.0
    println(b)
    let c: int64 = (1 << i) + 4.0
    println(c)
}
