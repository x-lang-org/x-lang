// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45359.x
module main

function f() {
    let mutable i: integer = 0
    let j: integer = 0
    let mutable b: boolean = false
    i = -(i & ~i)
    while 1 >> (i as uint) == 0 {
        _ = function() {
            (i, b) = (0, true)
        }
        _ = b
        i %= j
    }
}
