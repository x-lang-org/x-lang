// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78892.x
module main

function f(x: integer) -> integer {
    if x == 1 {
        return 7
    }
    return 7 / (x - 1)
}

//x:noinline
function g(x: integer) -> integer {
    let mutable r = 0
    for _ in 0..<5 {
        r += f(x)
    }
    return r
}

function main() {
    g(1)
}
