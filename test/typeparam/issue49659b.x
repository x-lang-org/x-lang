// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Testing that AddrTaken logic doesn't cause problems for function instantiations

// X 0.0.1 — test/typeparam/issue49659b.x
module main

export struct A<T> {
    val: T,
}

//x:noinline
export function (mutable a: A<T>).f() {
    _ = &a.val[2]
}

function main() {
    let mutable x = A<[integer]> {}
    x.val = ([integer])::with_length(4)
    _ = &x.val[3]
    x.f()
    let mutable y = A<[integer; 5]> {}
    _ = &y.val[3]
    y.f()
}
