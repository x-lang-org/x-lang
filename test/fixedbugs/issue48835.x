// errorcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48835.x
module p

extern function f0()

extern function f1(_: integer)

extern function f2(_: integer, _: integer)

extern function f2ddd(_: integer, _: integer, _: [integer]...)

function f() {
    let x: integer = 0
    f0(1)
    f0(x)
    f1()
    f1(1, 2)
    f2(1)
    f2(1, "foo", true)
    f2ddd(1)
    f2ddd(1, 2)
    f2ddd(1, 2, 3)
}
