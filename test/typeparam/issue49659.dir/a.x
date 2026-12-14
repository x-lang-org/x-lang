// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49659.dir/a.x
module a

export struct A<T> {
    a: integer,
}

export function (mutable a: A<T>).f() {
    _ = &a.a
}
