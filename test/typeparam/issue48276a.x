// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48276a.x
module main

import fmt

function main() {
    is_zero<integer>(0)
}

export function is_zero<T: Comparable>(val: T) -> boolean {
    let zero: T = T::zero()
    fmt::printf("%v:%v\n", zero, val)
    return val != zero
}
