// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4370.dir/p3.x
module p3

import "./p2"

export function f() {
    p2::f()
    let t: p2::T = any::zero()
    println(t.t.m())
}
