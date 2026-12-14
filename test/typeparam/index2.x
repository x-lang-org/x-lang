// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Testing various generic uses of indexing, both for reads and writes.

// X 0.0.1 — test/typeparam/index2.x
module main

import fmt

// Can index an argument (read/write) constrained to be a slice or an array.
export function index1<T>(mutable x: T) -> int64 {
    x[2] = 5
    return x[3]
}

// Can index an argument (read) constrained to be a byte array or a string.
export function index2<T>(x: T) -> byte {
    return x[3]
}

// Can index an argument (write) constrained to be a byte array, but not a string.
export function index2a<T>(mutable x: T) -> byte {
    x[2] = 'b'
    return x[3]
}

// Can index an argument (read/write) constrained to be a map. Maps can't
// be combined with any other type for indexing purposes.
export function index3<T>(mutable x: T) -> int64 {
    x[2] = 43
    return x[3]
}

// But the type of the map keys or values can be parameterized.
export function index4<T>(mutable x: {integer: T}) -> T {
    let zero: T = T::zero()
    x[2] = zero
    return x[3]
}

function test<T: Comparable>(got: T, want: T) {
    if got != want {
        panic(fmt::sprintf("got %v, want %v", got, want))
    }
}

function main() {
    let mutable x = ([int64])::with_length(4)
    x[3] = 2
    let y = ([int64; 5]) { 1, 2, 3, 4, 5 }
    let z = "abcd"
    let mutable w = ([byte])::with_length(4)
    w[3] = 5
    let mutable v = ({integer: int64})::new()
    v[3] = 18
    test(index1(x), 2 as int64)
    test(index1(y), 4 as int64)
    test(index2(z), 100 as byte)
    test(index2(w), 5 as byte)
    test(index2a(w), 5 as byte)
    test(index3(v), 18 as int64)
    test(index4(v), 18 as int64)
}
