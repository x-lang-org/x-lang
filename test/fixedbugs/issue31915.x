// compile -d=ssa/check/on
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31915.x
module p

extern function f()

function g() {
    let mutable a: [integer] = nil
    let mutable b: boolean = false
    loop {
        b = (b and b) != (b and b)
        while (b and b == b) or true {
            f()
            _ = a[0]
        }
        _ = &b
        a = []
    }
}
