// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48030.x
module main

export type Src<T> = () -> Src<T>

export function seq<T>() -> Src<T> {
    return nil
}

export function seq2<T1, T2>(v1: T1, v2: T2) -> Src<T2> {
    return nil
}

function main() {
    seq<integer>()
    seq2<integer>(5, "abc")
    seq2(5, "abc")
}
