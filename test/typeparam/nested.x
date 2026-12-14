// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test case stress tests a number of subtle cases involving
// nested type-parameterized declarations. At a high-level, it
// declares a generic function that contains a generic type
// declaration:
//
//	func F[A intish]() {
//		type T[B intish] struct{}
//
//		// store reflect.Type tuple (A, B, F[A].T[B]) in tests
//	}
//
// It then instantiates this function with a variety of type arguments
// for A and B. Particularly tricky things like shadowed types.
//
// From this data it tests two things:
//
// 1. Given tuples (A, B, F[A].T[B]) and (A', B', F[A'].T[B']),
//    F[A].T[B] should be identical to F[A'].T[B'] iff (A, B) is
//    identical to (A', B').
//
// 2. A few of the instantiations are constructed to be identical, and
//    it tests that exactly these pairs are duplicated (by golden
//    output comparison to nested.out).
//
// In both cases, we're effectively using the compiler's existing
// runtime.Type handling (which is well tested) of type identity of A
// and B as a way to help bootstrap testing and validate its new
// runtime.Type handling of F[A].T[B].
//
// This isn't perfect, but it smoked out a handful of issues in
// gotypes2 and unified IR.

// X 0.0.1 — test/typeparam/nested.x
module main

import fmt
import reflect

struct Test {
    export t_args: [reflect::Type; 2],
    export instance: reflect::Type,
}

let mutable tests: [Test]

interface Intish = integer

export type Int = integer

export alias GlobalInt = Int

export function f<A: Intish>() {
    let add = function(b: any, t: any) {
        tests = tests.appending(Test { t_args: ([reflect::Type; 2]) { reflect::type_of(0 as A), reflect::type_of(b) }, instance: reflect::type_of(t) })
    }
    type Int = integer
    struct T<B: Intish> {}
    add(0 as integer, T<integer> {})
    add(0 as Int, T<Int> {})
    add(0 as GlobalInt, T<GlobalInt> {})
    add(0 as A, T<A> {})
    type U<_> = integer
    type V = U<integer>
    type W = V
    add(0 as U<integer>, T<U<integer>> {})
    add(0 as U<Int>, T<U<Int>> {})
    add(0 as U<GlobalInt>, T<U<GlobalInt>> {})
    add(0 as U<A>, T<U<A>> {})
    add(0 as V, T<V> {})
    add(0 as W, T<W> {})
}

function main() {
    type Int = integer
    f<integer>()
    f<Int>()
    f<GlobalInt>()
    type U<_> = integer
    type V = U<integer>
    type W = V
    f<U<integer>>()
    f<U<Int>>()
    f<U<GlobalInt>>()
    f<V>()
    f<W>()
    type X<A> = U<X<A>>
    f<X<integer>>()
    f<X<Int>>()
    f<X<GlobalInt>>()
    for (j, tj) in tests {
        for (i, ti) in tests[..<j + 1] {
            if (ti.t_args == tj.t_args) != (ti.instance == tj.instance) {
                fmt::printf("FAIL: %d,%d: %s, but %s\n", i, j, eq(ti.t_args, tj.t_args), eq(ti.instance, tj.instance))
            }
            if i != j and ti.instance == tj.instance {
                fmt::printf("%d,%d: %v\n", i, j, ti.instance)
            }
        }
    }
}

function eq(a: any, b: any) -> string {
    let mutable op = "=="
    if a != b {
        op = "!="
    }
    return fmt::sprintf("%v %s %v", a, op, b)
}
