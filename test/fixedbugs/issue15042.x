// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Exchanging two struct fields was compiled incorrectly.

// X 0.0.1 — test/fixedbugs/issue15042.x
module main

export struct S {
    i: integer,
}

export function f(c: boolean, mutable s1: S, mutable s2: S) -> (integer, integer) {
    if c {
        (s1.i, s2.i) = (s2.i, s1.i)
    }
    return (s1.i, s2.i)
}

function main() {
    let (i, j) = f(true, S { i: 1 }, S { i: 20 })
    if i != 20 or j != 1 {
        panic(i + j)
    }
}
