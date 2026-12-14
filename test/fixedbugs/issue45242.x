// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45242.x
module main

import fmt

//x:noinline
function repro(mutable b: [byte], bit: int32) {
    _ = b[3]
    let v = (b[0] as uint32) | ((b[1] as uint32) << 8) | ((b[2] as uint32) << 16) | ((b[3] as uint32) << 24) | (1 << (bit & 31))
    b[0] = v as byte
    b[1] = (v >> 8) as byte
    b[2] = (v >> 16) as byte
    b[3] = (v >> 24) as byte
}

function main() {
    let b: [byte; 8] = ([byte; 8])::zero()
    repro(b[..], 32)
    let want = ([byte; 8]) { 1, 0, 0, 0, 0, 0, 0, 0 }
    if b != want {
        panic(fmt::sprintf("got %v, want %v\n", b, want))
    }
}
