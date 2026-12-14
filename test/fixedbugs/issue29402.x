// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 29402: wrong optimization of comparison of
// constant and shift on MIPS.

// X 0.0.1 — test/fixedbugs/issue29402.x
module main

//x:noinline
export function f(s: [integer]) -> boolean {
    let half = s.length() / 2
    return half >= 0
}

function main() {
    let b = f([1, 2, 3, 4])
    if not b {
        panic("FAIL")
    }
}
