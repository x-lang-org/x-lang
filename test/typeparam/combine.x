// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/combine.x
module main

import fmt

export type Gen<A> = () -> (A, boolean)

export function combine<T1, T2, T>(g1: Gen<T1>, g2: Gen<T2>, join: (T1, T2) -> T) -> Gen<T> {
    return function() -> (T, boolean) {
        let t: T = T::zero()
        let (t1, mutable ok) = g1()
        if not ok {
            return (t, false)
        }
        let mutable t2: T2 = T2::zero()
        (t2, ok) = g2()
        if not ok {
            return (t, false)
        }
        return (join(t1, t2), true)
    }
}

export struct Pair<A, B> {
    export a: A,
    export b: B,
}

function new_pair<A, B>(a: A, b: B) -> Pair<A, B> {
    return Pair<A, B> { a: a, b: b }
}

export function combine2<A, B>(ga: Gen<A>, gb: Gen<B>) -> Gen<Pair<A, B>> {
    return combine(ga, gb, new_pair<A, B>)
}

function main() {
    let g1: Gen<integer> = function() -> (integer, boolean) {
        return (3, true)
    }
    let g2: Gen<string> = function() -> (string, boolean) {
        return ("x", false)
    }
    let g3: Gen<string> = function() -> (string, boolean) {
        return ("y", true)
    }
    let gc = combine(g1, g2, new_pair<integer, string>)
    {
        let (got, ok) = gc()
        if ok {
            panic(fmt::sprintf("got %v, %v, wanted -/false", got, ok))
        }
    }
    let gc2 = combine2(g1, g2)
    {
        let (got, ok) = gc2()
        if ok {
            panic(fmt::sprintf("got %v, %v, wanted -/false", got, ok))
        }
    }
    let gc3 = combine(g1, g3, new_pair<integer, string>)
    {
        let (got, ok) = gc3()
        if not ok or got.a != 3 or got.b != "y" {
            panic(fmt::sprintf("got %v, %v, wanted {3, y}, true", got, ok))
        }
    }
    let gc4 = combine2(g1, g3)
    {
        let (got, ok) = gc4()
        if not ok or got.a != 3 or got.b != "y" {
            panic(fmt::sprintf("got %v, %v, wanted {3, y}, true", got, ok))
        }
    }
}
