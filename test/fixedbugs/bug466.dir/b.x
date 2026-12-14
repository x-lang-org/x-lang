// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug466.dir/b.x
module main

import "./a"

function main() {
    let s = a::func()
    if s[0] != 1 {
        println(s[0])
        panic("s[0] != 1")
    }
    if s[1] != 2 + 3i {
        println(s[1])
        panic("s[1] != 2+3i")
    }
    if s[2] != 4 + 5i {
        println(s[2])
        panic("s[2] != 4+5i")
    }
    let x = 1 + 2i
    let y = a::mul(x)
    if y != (1 + 2i) * (3 + 4i) {
        println(y)
        panic("y != (1+2i)*(3+4i)")
    }
}
