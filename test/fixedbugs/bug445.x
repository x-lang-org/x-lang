// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3765

// X 0.0.1 — test/fixedbugs/bug445.x
module main

function f(x: uint) -> uint {
    let m = ~(1 << x)
    return m as uint
}
