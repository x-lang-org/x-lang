// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug344.x
module main

import fmt

function main() {
    let mutable i = 42
    let a: [&integer] = [&i, &i, &i, &i]
    let mutable x = a[0]
    jump 'start
    let z = 1
    _ = z
    for _range_v in a {
        x = _range_v
        label 'start:
        fmt::sprint(*x)
    }
}
