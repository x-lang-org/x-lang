// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue37753.x
module main

//x:noinline
function f(a: uint, b: uint) -> integer {
    return ((a - b) as integer) / 8
}

function main() {
    {
        let x = f(1, 2)
        if x != 0 {
            panic(x)
        }
    }
}
