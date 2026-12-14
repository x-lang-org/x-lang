// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49538.x
module p

export interface I {
    function m(_: any)
}

struct A<T> {}

export function (A<T>).m(_: any) {
}

function f<T: I>(t: &T) {
    (*t).m(t)
}

function g() {
    f(&A<integer> {})
}
