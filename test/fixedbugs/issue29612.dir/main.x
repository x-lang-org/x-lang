// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Do not panic on conversion to anonymous interface, which
// is similar-looking interface types in different packages.

// X 0.0.1 — test/fixedbugs/issue29612.dir/main.x
module main

import fmt
import "issue29612.dir/p1/ssa" as ssa1
import "issue29612.dir/p2/ssa" as ssa2

function main() {
    let v1 = &ssa1::T {}
    _ = v1
    let v2 = &ssa2::T {}
    ssa2::works(v2)
    ssa2::panics(v2)
    swt(v1, 1)
    swt(v2, 2)
}

//x:noinline
function swt(i: any, want: integer) {
    let mutable got: integer = 0
    when i is {
        &ssa1::T => {
            got = 1
        }
        &ssa2::T => {
            got = 2
        }
        int8 | int16 | int32 | int64 => {
            got = 3
        }
        uint8 | uint16 | uint32 | uint64 => {
            got = 4
        }
    }
    if got != want {
        panic(fmt::sprintf("switch %v: got %d, want %d", i, got, want))
    }
}
