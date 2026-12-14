// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue64715.x
module main

function bool_int32(b: boolean) -> int32 {
    if b {
        return 1
    }
    return 0
}

function f(left: uint16, right: int32) -> uint16 {
    return left >> right
}

let n = 65535 as uint16

function main() {
    println(f(n, bool_int32((n ^ n) as int64 > 1)))
}
