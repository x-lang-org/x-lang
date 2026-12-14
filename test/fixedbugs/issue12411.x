// run
//x:build !386
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 12411. Loss of AX during %.

// X 0.0.1 — test/fixedbugs/issue12411.x
module main

function main() {
    let x = f(4)
    if x != 0 {
        println("BUG: x=", x)
    }
}

//x:noinline
function f(x: integer) -> integer {
    return 2 * x % 3 % (2 % ((x << 2) ^ (x % 3)))
}
