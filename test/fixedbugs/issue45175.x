// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45175.x
module main

//x:noinline
function f(c: boolean) -> integer {
    let mutable b = true
    let mutable x = 0
    let mutable y = 1
    while b {
        b = false
        y = x
        x = 2
        if c {
            return 3
        }
    }
    return y
}

function main() {
    {
        let got = f(false)
        if got != 0 {
            panic(got)
        }
    }
}
