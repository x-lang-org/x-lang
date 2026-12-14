// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/double.x
module main

import fmt
import reflect

export interface Number = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float

export type MySlice = [integer]

export type MyFloatSlice = [float]

interface SliceOf<E> = [E]

function double_elems<S: SliceOf<E>, E: Number>(s: S) -> S {
    let mutable r = S::with_length(s.length())
    for (i, v) in s {
        r[i] = v + v
    }
    return r
}

// Test use of untyped constant in an expression with a generically-typed parameter
function double_elems2<S: SliceOf<E>, E: Number>(s: S) -> S {
    let mutable r = S::with_length(s.length())
    for (i, v) in s {
        r[i] = v * 2
    }
    return r
}

function main() {
    let arg = [1, 2, 3]
    let want = [2, 4, 6]
    let mutable got = double_elems<MySlice, integer>(arg)
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
    got = double_elems<MySlice>(arg)
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
    got = double_elems(arg)
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
    let farg = [1.2, 2.0, 3.5]
    let fwant = [2.4, 4.0, 7.0]
    let mutable fgot = double_elems(farg)
    if not reflect::deep_equal(fgot, fwant) {
        panic(fmt::sprintf("got %s, want %s", fgot, fwant))
    }
    fgot = double_elems2(farg)
    if not reflect::deep_equal(fgot, fwant) {
        panic(fmt::sprintf("got %s, want %s", fgot, fwant))
    }
}
