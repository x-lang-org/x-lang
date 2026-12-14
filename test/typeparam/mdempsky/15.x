// run -goexperiment fieldtrack
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that generics, promoted methods, and //go:nointerface
// interoperate as expected.

// X 0.0.1 — test/typeparam/mdempsky/15.x
module main

import reflect

export function type_string<T>() -> string {
    return reflect::type_of(&T::zero()).elem().string()
}

export function test<T, Bad, Good>() {
    when (&T::zero()) as any is {
        Bad => {
            println("FAIL:", type_string<T>(), "matched", type_string<Bad>())
        }
        Good => {
        }
        _ => {
            println("FAIL:", type_string<T>(), "did not match", type_string<Good>())
        }
    }
}

export function test_e<T>() {
    test<T, interface { function e_bad() }, interface { function e_good() }>()
}

export function test_x<T>() {
    test<T, interface { function x_bad() }, interface { function x_good() }>()
}

export struct E {}

//x:nointerface
export function (E).e_bad() {
}

export function (E).e_good() {
}

export struct X<T> {
    export e: E,
}

export function (self_recv: X<T>).e_bad() {
    self_recv.e.e_bad()
}

export function (self_recv: X<T>).e_good() {
    self_recv.e.e_good()
}

//x:nointerface
export function (X<T>).x_bad() {
}

export function (X<T>).x_good() {
}

export struct W {
    export x: X<integer>,
}

export function (self_recv: W).e_bad() {
    self_recv.x.e.e_bad()
}

export function (self_recv: W).e_good() {
    self_recv.x.e.e_good()
}

export function (self_recv: W).x_bad() {
    self_recv.x.x_bad()
}

export function (self_recv: W).x_good() {
    self_recv.x.x_good()
}

function main() {
    _ = E::e_good
    _ = E::e_bad
    test_e<E>()
    _ = X<integer>::e_good
    _ = X<integer>::e_bad
    _ = X<integer>::x_good
    _ = X<integer>::x_bad
    test_e<X<integer>>()
    test_x<X<integer>>()
    _ = W::e_good
    _ = W::e_bad
    _ = W::x_good
    _ = W::x_bad
    test_e<W>()
    test_x<W>()
}
