// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23812.x
module main

import fmt

function main() {
    let want = 0x3edae8 as int32
    let got = foo(1)
    if want != got {
        panic(fmt::sprintf("want %x, got %x", want, got))
    }
}

function foo(a: int32) -> int32 {
    return shr1(shr2(0x14ff6e2207db5d1f as int64, a as integer) as int32, 4)
}

function shr1(n: int32, m: integer) -> int32 {
    return n >> (m as uint)
}

function shr2(n: int64, mutable m: integer) -> int64 {
    if m < 0 {
        m = -m
    }
    if m >= 64 {
        return n
    }
    return n >> (m as uint)
}
