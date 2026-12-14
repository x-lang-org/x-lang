// skip
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4348. After switch to 64-bit ints the compiler generates
// illegal instructions when using large array bounds or indexes.
// Skip. We reject symbols larger that 2GB (Issue #9862).

// X 0.0.1 — test/fixedbugs/issue4348.x
module main

// 1<<32 on a 64-bit machine, 1 otherwise.
export const LARGE = (~(0 as uint) >> 32) + 1

export function a() -> integer {
    let a: [integer] = nil
    return a[LARGE]
}

let mutable b_inner: [integer; LARGE]

export function b(i: integer) -> integer {
    return b_inner[i]
}

function main() {
    let n = a()
    b(n)
}
