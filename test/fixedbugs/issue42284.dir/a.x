// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42284.dir/a.x
module a

export interface I {
    function m()
}

export type T = integer

export function (T).m() {
}

export function e() -> I {
    return 0 as T
}

export function f(mutable i: I) -> I {
    i = nil
    return i
}

function g() {
    let h = e()
    h.m()
    let i = f(0 as T)
    i.m()
}
