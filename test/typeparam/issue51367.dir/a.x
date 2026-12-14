// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51367.dir/a.x
module a

export struct A<T> {}

export function (A<T>).method() {
}

export function do_something<P>() {
    let a = A<&byte> {}
    a.method()
}
