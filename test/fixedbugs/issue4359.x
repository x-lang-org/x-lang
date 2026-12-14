// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4359: wrong handling of broken struct fields
// causes "internal compiler error: lookdot badwidth".

// X 0.0.1 — test/fixedbugs/issue4359.x
module main

export struct T {
    x: T1,
}

function f() {
    let t: &T = nil
    _ = t.x
}
