// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45323.x
module main

extern function g() -> boolean

function f(y: integer) -> boolean {
    let mutable b = true
    let mutable ok = false
    if y > 1 {
        ok = g()
    }
    if not ok {
        ok = g()
        b = false
    }
    if not ok {
        return false
    }
    return b
}
