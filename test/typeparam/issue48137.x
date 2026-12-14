// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48137.x
module main

export interface Constraint<T> = () -> T

export function foo<T: Constraint<T>>() -> T {
    let mutable t: T = T::zero()
    t = function() -> T {
        return t
    }
    return t
}

function main() {
    type Bar = () -> Bar
    foo<Bar>()
}
