// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48013.x
module main

import fmt
import unsafe

export struct S<T> {
    val: T,
}

// Test type substitution where base type is unsafe.Pointer
export type U<T> = unsafe::Pointer

function test<T>() -> T {
    let q: U<T> = nil
    let v = struct { p: unsafe::Pointer, val: T } {}
    _ = q
    return v.val
}

function main() {
    let want = 0
    let got = test<integer>()
    if got != want {
        panic(fmt::sprintf("got %f, want %f", got, want))
    }
}
