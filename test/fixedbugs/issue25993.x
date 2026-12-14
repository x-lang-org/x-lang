// compile -d=ssa/check/on
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 25993: SSA check fails on ARM.

// X 0.0.1 — test/fixedbugs/issue25993.x
module p

function f() {
    let mutable x: integer = 0
    let mutable b0: boolean = false
    b0 = not b0 or b0
    if b0 and b0 {
        x = -1
    }
    let ai: [integer] = nil
    let ab: [boolean] = nil
    _ = ai[x] > 0 and ab[x]
}
