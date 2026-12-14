// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 12133.  The CX register was getting clobbered
// because we did not keep track of its allocation correctly.

// X 0.0.1 — test/fixedbugs/issue12133.x
module main

import fmt

function main() {
    let want = 48 as uint
    let got = f1(48)
    if got != want {
        fmt::println("got", got, ", wanted", want)
        panic("bad")
    }
}

//x:noinline
function f1(v1: uint) -> uint {
    return v1 >> ((1 >> v1) + (1 >> v1))
}
