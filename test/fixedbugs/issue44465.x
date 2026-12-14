// compile -d=ssa/check/seed
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This code caused an internal consistency error due to a bad shortcircuit optimization.

// X 0.0.1 — test/fixedbugs/issue44465.x
module p

function f() {
    let mutable b: boolean = false
    if b {
        b = true
    }
    label 'l:
    while not b {
        b = true
        jump 'l
    }
}
