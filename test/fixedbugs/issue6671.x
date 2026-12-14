// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6671: Logical operators should produce untyped bool for untyped operands.

// X 0.0.1 — test/fixedbugs/issue6671.x
module p

type Mybool = boolean

function _(x: integer, y: integer) {
    type Mybool = boolean
    let mutable b: Mybool = false
    _ = b
    b = true as boolean
    b = true
    b = true as boolean and true
    b = true and true
    b = x < y
    b = true and x < y
    b = x < y and x < y
    b = x < y or x < y
    let mutable c: boolean = true and x < y
    c = false or x < y
    _ = c
}
