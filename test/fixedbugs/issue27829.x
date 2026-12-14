// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Bad AND/BTR combination rule.

// X 0.0.1 — test/fixedbugs/issue27829.x
module main

import fmt

//x:noinline
function f(x: uint64) -> uint64 {
    return (x >> 48) & ~(0x4000 as uint64 as uint64)
}

function main() {
    let mutable bad = false
    {
        let got = f(~(0 as uint64))
        let want = 0xbfff as uint64
        if got != want {
            fmt::printf("got %x, want %x\n", got, want)
            bad = true
        }
    }
    if bad {
        panic("bad")
    }
}
