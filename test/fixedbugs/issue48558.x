// errorcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48558.x
module p

function _(a: integer, b: integer, c: integer) {
    _ = a
    _ = (a, b)
    _ = (a, b, c)
    (_, _) = a
    (_, _) = (a, b)
    (_, _) = (a, b, c)
    (_, _, _) = a
    (_, _, _) = (a, b)
    (_, _, _) = (a, b, c)
}

extern function f1() -> integer

extern function f2() -> (integer, integer)

extern function f3() -> (integer, integer, integer)

function _() {
    _ = f1()
    _ = f2()
    _ = f3()
    (_, _) = f1()
    (_, _) = f2()
    (_, _) = f3()
    (_, _, _) = f1()
    (_, _, _) = f2()
    (_, _, _) = f3()
    let a1 = f3()
    let (a2, b2) = f1()
    let (a3, b3, c3) = f2()
    _ = a1
    (_, _) = (a2, b2)
    (_, _, _) = (a3, b3, c3)
}

export struct T {}

extern function (T).f1() -> integer

extern function (T).f2() -> (integer, integer)

extern function (T).f3() -> (integer, integer, integer)

function _(x: T) {
    _ = x.f1()
    _ = x.f2()
    _ = x.f3()
    (_, _) = x.f1()
    (_, _) = x.f2()
    (_, _) = x.f3()
    (_, _, _) = x.f1()
    (_, _, _) = x.f2()
    (_, _, _) = x.f3()
    let a1 = x.f3()
    let (a2, b2) = x.f1()
    let (a3, b3, c3) = x.f2()
    _ = a1
    (_, _) = (a2, b2)
    (_, _, _) = (a3, b3, c3)
}

// some one-off cases
function _() {
    _ = f2
    _ = (f1(), 2)
    (_, _) = (f1(), f2())
    (_, _, _) = (f3(), 3)
}
