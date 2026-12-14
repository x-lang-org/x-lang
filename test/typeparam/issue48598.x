// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48598.x
module main

export interface Iterator<T> {
    function iterate()
}

export type IteratorFunc<T> = ((T) -> boolean) -> unit

export function (f: IteratorFunc<T>).iterate() {
}

export function from_iterator<T>(it: Iterator<T>) {
    it.iterate()
}

export function foo<T, R>() {
    from_iterator<R>(nil as IteratorFunc<R>)
}

function main() {
    foo<integer, integer>()
}
