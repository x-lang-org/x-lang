// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mdempsky/2.x
module main

export type T<A, B, C> = integer

function (T<A, B, C>).m(x: integer) {
    if x <= 0 {
        return
    }
    (0 as T<B, C, A>).m(x - 1)
}

function main() {
    (0 as T<int8, int16, int32>).m(3)
}
