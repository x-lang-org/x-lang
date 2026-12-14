// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 27356: function parameter hiding built-in function results in compiler crash

// X 0.0.1 — test/fixedbugs/issue27356.x
module p

let a = [1, 2, 3]

function _(len: integer) {
    _ = len(a)
}

let cap = false
