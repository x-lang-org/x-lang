// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23305.x
module main

function mask1(a: uint64, b: uint64) -> uint64 {
    let op1 = a as int32
    let op2 = b as int32
    return (op1 / op2) as uint32 as uint64
}

let mask2 = mask1

function main() {
    let res1 = mask1(0x1, 0xfffffffeffffffff)
    let res2 = mask2(0x1, 0xfffffffeffffffff)
    if res1 != 0xffffffff {
        println("got", res1, "want", 0xffffffff)
        panic("FAIL")
    }
    if res2 != 0xffffffff {
        println("got", res2, "want", 0xffffffff)
        panic("FAIL")
    }
}
