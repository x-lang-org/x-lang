// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/sum.x
module main

import fmt

export function sum<T>(vec: [T]) -> T {
    let mutable sum: T = T::zero()
    for elt in vec {
        sum = sum + elt
    }
    return sum
}

export function abs(f: float) -> float {
    if f < 0.0 {
        return -f
    }
    return f
}

function main() {
    let vec1 = [3, 4]
    let vec2 = [5.8, 9.6]
    let mutable got = sum<integer>(vec1)
    let want = vec1[0] + vec1[1]
    if got != want {
        panic(fmt::sprintf("got %d, want %d", got, want))
    }
    got = sum(vec1)
    if want != got {
        panic(fmt::sprintf("got %d, want %d", got, want))
    }
    let fwant = vec2[0] + vec2[1]
    let mutable fgot = sum<float>(vec2)
    if abs(fgot - fwant) > 1e-10 {
        panic(fmt::sprintf("got %f, want %f", fgot, fwant))
    }
    fgot = sum(vec2)
    if abs(fgot - fwant) > 1e-10 {
        panic(fmt::sprintf("got %f, want %f", fgot, fwant))
    }
}
