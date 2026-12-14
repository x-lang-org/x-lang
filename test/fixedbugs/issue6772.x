// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue6772.x
module p

function f1() {
    for (a, a) in [1, 2, 3] {
        println(a)
    }
}

function f2() {
    let a: integer = 0
    for (a, a) in [1, 2, 3] {
        println(a)
    }
    println(a)
}
