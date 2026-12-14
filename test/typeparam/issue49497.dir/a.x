// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49497.dir/a.x
module a

export function f<T>() -> A<T> {
    let x = A<T> {}
    return x
}

export struct A<T> {
    b: B<T>,
}

export function (a: A<T>).m() -> C<T> {
    return C<T> { b: a.b }
}

export struct B<T> {}

export struct C<T> {
    export b: B<T>,
}
