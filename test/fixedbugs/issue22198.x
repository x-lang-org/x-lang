// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22198.x
module issue22198

function f(mutable a: &boolean, b: boolean) {
    if b {
        return
    }
    let mutable c = '\n'
    if b {
        c = ' '
    }
    *a = c == '\n'
}
