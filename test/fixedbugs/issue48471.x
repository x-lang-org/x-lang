// errorcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48471.x
module p

export interface I {
    function m(_: integer)
}

export struct T {}

export struct T2 {}

extern function (&T2).m(_: integer)

export struct T3 {}

export function (&T3).m(_: string) {
}

export struct T4 {}

export extern function (&T4).m(_: integer)

export struct T5 {}

function (T5).m(_: integer) {
}

export struct T6 {}

function (T6).m(_: integer) -> string {
    return ""
}

extern function f(_: I)

function g() {
    f(&T {})
    let mutable i: I = nil
    i = &T {}
    i = (&T {}) as I
    i = &T2 {}
    i = &T3 {}
    i = T4 {}
    i = &I::zero()
    _ = assert_as<&T2>(i)
    _ = assert_as<&T3>(i)
    _ = assert_as<T5>(i)
    _ = assert_as<T6>(i)
    let mutable t: &T4 = nil
    t = i
    _ = t
}
