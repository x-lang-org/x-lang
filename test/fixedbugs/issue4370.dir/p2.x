// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4370.dir/p2.x
module p2

import "./p1"

export struct T {
    export t: p1::T,
}

export function f() {
    let mutable t = T {}
    p1::f(&t.t)
}
