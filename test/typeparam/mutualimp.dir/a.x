// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mutualimp.dir/a.x
module a

export type X = integer

export function (x: X).m() -> X {
    return x
}

export function f<T: interface { function m() -> U }, U: interface { function m() -> T }>() {
}

export function g() {
    f<X, X>()
}
