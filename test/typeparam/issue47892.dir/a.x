// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47892.dir/a.x
module a

export interface Index<T> {
    function g() -> T
}

export struct I1<T> {
    a: T,
}

export function (i: &I1<T>).g() -> T {
    return i.a
}
