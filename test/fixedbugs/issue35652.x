// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue35652.x
module p

function e() {
    loop {
        if true {
            continue
        }
    }
}

function g() {
}

function f() {
    let mutable i = 0
    if true {
        i += 1
    }
    loop {
        continue
        g()
    }
}
