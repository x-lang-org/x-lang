// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Code was miscompiled on ppc64le due to incorrect zero-extension
// that was CSE'd.

// X 0.0.1 — test/fixedbugs/issue29943.x
module main

//x:noinline
function g(i: uint64) -> uint64 {
    return i as uint32 as uint64
}

let mutable sink: uint64

function main() {
    {
        let mutable i = 0 as uint64
        while i < 1 {
            let i32 = (i - 1) as int32
            sink = (((i32 as uint32) << 1) ^ ((i32 >> 31) as uint32)) as uint64
            let x = g(i32 as uint64)
            if x != i32 as uint32 as uint64 {
                panic(x)
            }
            i += 1
        }
    }
}
