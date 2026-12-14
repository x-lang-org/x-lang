// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51303.x
module main

import fmt

function main() {
    let x: [[integer]] = [[1]]
    let y: [[integer]] = [[2, 3]]
    intersect_ss(x, y)
}

interface List<E> {
    // satisfies: [E]
    function equal(x: E, y: E) -> boolean
}

// Ss is a set of sets
type Ss<E: Comparable, T: [E]> = [T]

export function (Ss<E, T>).equal(a: T, b: T) -> boolean {
    return set_eq(a, b)
}

export function intersect_ss<E: Comparable>(x: [[E]], y: [[E]]) -> [[E]] {
    return intersect_t<[E], Ss<E, [E]>>(x as Ss<E, [E]>, y as Ss<E, [E]>)
}

export function intersect_t<E, L: List<E>>(x: L, y: L) -> L {
    let mutable z: L = L::zero()
    label 'outer:
    for xe in x {
        fmt::println("xe", xe)
        for ye in y {
            fmt::println("ye", ye)
            fmt::println("x", x)
            if x.equal(xe, ye) {
                fmt::println("appending")
                z = z.appending(xe)
                continue 'outer
            }
        }
    }
    return z
}

export function set_eq<S: [E], E: Comparable>(x: S, y: S) -> boolean {
    fmt::println("SetEq", x, y)
    label 'outer:
    for xe in x {
        for ye in y {
            if xe == ye {
                continue 'outer
            }
        }
        return false
    }
    return true
}
