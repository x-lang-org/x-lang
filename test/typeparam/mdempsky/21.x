// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that devirtualization doesn't introduce spurious type
// assertion failures due to shaped and non-shaped interfaces having
// distinct itabs.

// X 0.0.1 — test/typeparam/mdempsky/21.x
module main

function main() {
    f<integer>()
}

export function f<T>() {
    let i: I<T> = 0 as X
    i.m()
}

export interface I<T> {
    function m()
}

export type X = integer

export function (X).m() {
}
