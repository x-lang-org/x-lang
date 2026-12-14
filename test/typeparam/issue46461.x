// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue46461.x
module p

export type T<U: interface { function m() -> T<U> }> = integer

export type X = integer

export function (X).m() -> T<X> {
    return 0
}
