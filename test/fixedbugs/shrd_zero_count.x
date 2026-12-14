// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Folding a paired modulo-count shift into a double-register shift
// (SHRD/SHLD on amd64) must not drop the second operand when the
// shift count is zero modulo 64.

// X 0.0.1 — test/fixedbugs/shrd_zero_count.x
module main

//x:noinline
function shrd(lo: uint64, hi: uint64, bits: uint) -> uint64 {
    return (lo >> (bits & 63)) | (hi << (-bits & 63))
}

function main() {
    let got = shrd(0x1111000000000000, 0x2222, 0)
    let want = 0x1111000000002222 as uint64
    if got != want {
        println("shrd zero count: got", got, "want", want)
        panic("FAIL")
    }
}
