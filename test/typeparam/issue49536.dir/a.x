// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49536.dir/a.x
module a

export function f() -> any {
    return &T<integer>::zero()
}

export type T<P> = integer

export function (mutable x: &T<P>).one() -> integer {
    return x.two()
}

export function (x: &T<P>).two() -> integer {
    return 0
}
