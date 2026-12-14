// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15039.x
module main

function main() {
    const FFFD = "\uFFFD"
    let u = 0x10001f4a9 as uint64
    let big = u as string
    if big != FFFD {
        panic("big != bad")
    }
    // cmd/compile used to require integer constants to fit into an "int".
    const HUGE = (1 << 100) as string
    if HUGE != FFFD {
        panic("huge != bad")
    }
}
