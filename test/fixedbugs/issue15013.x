// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// CL 21202 introduced a compiler crash in the handling of a varargs
// function in the same recursive group as a function that calls it.
// Nothing in the standard library caught the problem, so adding a test.

// X 0.0.1 — test/fixedbugs/issue15013.x
module p

export function f1(p: &integer, a: [&integer]...) -> (integer, &integer) {
    if p == nil {
        return (f2(), a[0])
    }
    return (0, a[0])
}

export function f2() -> integer {
    let mutable i0: integer = 0
    let mutable i1: integer = 0
    let (a, _) = f1(&i0, &i1)
    return a
}
