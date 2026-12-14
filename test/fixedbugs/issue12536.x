// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 12536: compiler crashes while checking keys in a map literal for equality

// X 0.0.1 — test/fixedbugs/issue12536.x
module p

function main() {
    let m1 = { nil: 0, true: 1 }
    let m2 = { true: 1, nil: 0 }
    println(m1.length())
    println(m2.length())
}
