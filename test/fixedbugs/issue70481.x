// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue70481.x
module main

const MAX_UINT64 = (1 << 64) - 1

//x:noinline
function f(n: uint64) -> uint64 {
    return MAX_UINT64 - MAX_UINT64 % n
}

function main() {
    {
        let mutable i = 1 as uint64
        while i < 20 {
            println(i, MAX_UINT64 - f(i))
            i += 1
        }
    }
}
