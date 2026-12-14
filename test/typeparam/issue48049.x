// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48049.x
module main

function main() {
    gooer2<byte>()
}

export interface Fooer<T> {
    function foo(p: T)
}

struct Fooer1<T> {}

export function (Fooer1<T>).foo(_: T) {
}

struct Fooer2<T> {
    r: [Fooer<T>],
}

//x:noinline
export function (mutable mr: Fooer2<T>).foo(p: T) {
    mr.r[0] = Fooer1<T> {}
    return
}

export function gooer2<T>() -> Fooer<T> {
    return Fooer2<T> {}
}
