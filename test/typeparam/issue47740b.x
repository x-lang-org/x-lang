// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47740b.x
module main

import reflect

export struct S<T> {
    a: any,
}

export function (e: S<T>).m() {
    let v = reflect::value_of(e.a)
    (_, _) = try_as<integer>(v.interface())
}

function main() {
    let e = S<integer> { a: 0 }
    e.m()
}
