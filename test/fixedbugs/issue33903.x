// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that the shortcircuit pass correctly handles infinite loops.

// X 0.0.1 — test/fixedbugs/issue33903.x
module p

function f() {
    let mutable p: boolean = false
    let q: boolean = false
    loop {
        p = p and q
    }
}
