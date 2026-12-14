// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50598.dir/a0.x
module a0

export struct Builder<T> {}

export function (r: Builder<T>).new1() -> T {
    let v: T = T::zero()
    return v
}

export function (r: Builder<T>).new2() -> T {
    let v: T = T::zero()
    return v
}

export struct IntBuilder {}

export function (b: IntBuilder).new() -> integer {
    return Builder<integer> {}.new2()
}
