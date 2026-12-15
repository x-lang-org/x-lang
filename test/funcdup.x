// errorcheck

// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

export interface T {
    function x()
    function y()
    function m_field()
}

export type T1 = (i: integer, i: integer) -> unit

export type T2 = (i: integer) -> integer

export type T3 = () -> (integer, integer)

export struct R {
}

export function (mutable i: &R).f1(mutable i_2: integer) {
}

export function (mutable i: &R).f2() -> integer {
    return 0
}

export function (mutable i: &R).f3(mutable j: integer) -> integer {
    return 0
}

export function f1(mutable i: integer, mutable i_2: integer) {
}

export function f2(mutable i: integer) -> integer {
    return 0
}

export function f3() -> (integer, integer) {
    return (0, 0)
}
