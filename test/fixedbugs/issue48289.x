// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48289.x
module main

import fmt

function main() {
    let ch = Channel<integer>::new(1)
    let mutable ptrs: [&integer; 2] = ([&integer; 2])::zero()
    for i in 0..<ptrs.length() {
        ch.send(i)
        wait race {
            let mutable x = ch.receive() => {
                ptrs[i] = &x
            }
        }
    }
    for (i, ptr) in ptrs {
        if *ptr != i {
            panic(fmt::sprintf("got *ptr %d, want %d", *ptr, i))
        }
    }
}
