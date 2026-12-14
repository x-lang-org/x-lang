// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 4264: reject int division by const 0

// X 0.0.1 — test/fixedbugs/issue4264.x
module main

function main() {
    let x: integer = 0
    let y: float = 0.0
    let z: complex64 = 0.0
    println(x / 0)
    println(y / 0)
    println(z / 0)
}
