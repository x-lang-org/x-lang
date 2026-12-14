// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48602.x
module main

export interface Iterator<T> {
    function iterate(fn: T)
}

export type IteratorFunc<T> = (T) -> unit

export function (f: IteratorFunc<T>).iterate(fn: T) {
    f(fn)
}

export function foo<R>() {
    nil as IteratorFunc<R>
}

function main() {
    foo<integer>()
}
