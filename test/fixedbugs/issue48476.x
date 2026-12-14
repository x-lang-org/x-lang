// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48476.x
module main

import fmt

//x:noinline
function f(x: uint64) -> uint64 {
    let s = "\x04"
    let c = s[0]
    return x << c << 4
}

function main() {
    {
        let want = (1 << 8) as uint64
        let got = f(1)
        if want != got {
            panic(fmt::sprintf("want %x got %x", want, got))
        }
    }
}
