// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mdempsky/5.x
module a

export type X<T> = integer

export function (X<T>).f(_: T) {
}

function x() {
    (0 as X<any>).f(0)
}
