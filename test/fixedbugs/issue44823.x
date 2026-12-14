// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 44823: miscompilation with store combining.

// X 0.0.1 — test/fixedbugs/issue44823.x
module main

import encoding.binary

//x:noinline
export function id(a: [byte; 8]) -> [byte; 8] {
    let x: [byte; 8] = ([byte; 8])::zero()
    binary::little_endian.put_uint64(x[..], binary::little_endian.uint64(a[..]))
    return x
}

let a = ([byte; 8]) { 1, 2, 3, 4, 5, 6, 7, 8 }

function main() {
    let x = id(a)
    if x != a {
        panic("FAIL")
    }
}
