// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue79886.x
module main

import fmt

//x:noinline
function shifted(x: int64, y: uint64) -> int64 {
    return x >> (y as uint32)
}

function main() {
    let x = (-0x4000000000000000) as int64
    let got = shifted(x, ~(0 as uint64) & ~(((1 << 32) - 2) as uint64))
    let want = x >> 1
    if got != want {
        panic(fmt::sprintf("want %d; got %d", want, got))
    }
}
