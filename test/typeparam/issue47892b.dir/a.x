// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47892b.dir/a.x
module a

export struct T {
    p: &int64,
}

struct I_inner {}

export function g() -> &T {
    return &T { p: nil }
}

export function (j: I_inner).f(a: &T, b: &T) -> &T {
    let mutable n = *a.p + *b.p
    return &T { p: &n }
}

export function (j: I_inner).g() -> &T {
    return &T {}
}

export interface I<Idx> {
    function g() -> Idx
    function f(a: Idx, b: Idx) -> Idx
}

export function gen() -> I<&T> {
    return I_inner {}
}
