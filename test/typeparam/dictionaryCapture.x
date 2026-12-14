// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test situations where functions/methods are not
// immediately called and we need to capture the dictionary
// required for later invocation.

// X 0.0.1 — test/typeparam/dictionaryCapture.x
module main

import fmt

function main() {
    functions()
    method_expressions()
    gen_method_expressions<integer>(7)
    method_values()
    gen_method_values<integer>(7)
    interface_methods()
    globals()
    recursive()
}

function g0<T>(x: T) {
}

function g1<T>(x: T) -> T {
    return x
}

function g2<T>(x: T) -> (T, T) {
    return (x, x)
}

function functions() {
    let f0 = g0<integer>
    f0(7)
    let f1 = g1<integer>
    is7(f1(7))
    let f2 = g2<integer>
    is77(f2(7))
}

function is7(x: integer) {
    if x != 7 {
        println(x)
        panic("assertion failed")
    }
}

function is77(x: integer, y: integer) {
    if x != 7 or y != 7 {
        println(x, y)
        panic("assertion failed")
    }
}

struct S<T> {
    a: T,
}

function (x: S<T>).g0() {
}

function (x: S<T>).g1() -> T {
    return x.a
}

function (x: S<T>).g2() -> (T, T) {
    return (x.a, x.a)
}

function method_expressions() {
    let mutable x = S<integer> { a: 7 }
    let f0 = S<integer>::g0
    f0(x)
    let f0p = (&S<integer>)::g0
    f0p(&x)
    let f1 = S<integer>::g1
    is7(f1(x))
    let f1p = (&S<integer>)::g1
    is7(f1p(&x))
    let f2 = S<integer>::g2
    is77(f2(x))
    let f2p = (&S<integer>)::g2
    is77(f2p(&x))
}

function gen_method_expressions<T: Comparable>(want: T) {
    let mutable x = S<T> { a: want }
    let f0 = S<T>::g0
    f0(x)
    let f0p = (&S<T>)::g0
    f0p(&x)
    let f1 = S<T>::g1
    {
        let got = f1(x)
        if got != want {
            panic(fmt::sprintf("f1(x) == %d, want %d", got, want))
        }
    }
    let f1p = (&S<T>)::g1
    {
        let got = f1p(&x)
        if got != want {
            panic(fmt::sprintf("f1p(&x) == %d, want %d", got, want))
        }
    }
    let f2 = S<T>::g2
    {
        let (got1, got2) = f2(x)
        if got1 != want or got2 != want {
            panic(fmt::sprintf("f2(x) == %d, %d, want %d, %d", got1, got2, want, want))
        }
    }
}

function method_values() {
    let x = S<integer> { a: 7 }
    let f0 = x.g0
    f0()
    let f1 = x.g1
    is7(f1())
    let f2 = x.g2
    is77(f2())
}

function gen_method_values<T: Comparable>(want: T) {
    let x = S<T> { a: want }
    let f0 = x.g0
    f0()
    let f1 = x.g1
    {
        let got = f1()
        if got != want {
            panic(fmt::sprintf("f1() == %d, want %d", got, want))
        }
    }
    let f2 = x.g2
    {
        let (got1, got2) = f2()
        if got1 != want or got2 != want {
            panic(fmt::sprintf("f2() == %d, %d, want %d, %d", got1, got2, want, want))
        }
    }
}

let x: interface { private function g0(); private function g1() -> integer; private function g2() -> (integer, integer) } = S<integer> { a: 7 }

let y: any = S<integer> { a: 7 }

function interface_methods() {
    x.g0()
    is7(x.g1())
    is77(x.g2())
    (assert_as<interface { private function g0() }>(y)).g0()
    is7((assert_as<interface { private function g1() -> integer }>(y)).g1())
    is77((assert_as<interface { private function g2() -> (integer, integer) }>(y)).g2())
}

// Also check for instantiations outside functions.
let gg0 = g0<integer>

let gg1 = g1<integer>

let gg2 = g2<integer>

let hh0 = S<integer>::g0

let hh1 = S<integer>::g1

let hh2 = S<integer>::g2

let xtop = S<integer> { a: 7 }

let ii0 = x.g0

let ii1 = x.g1

let ii2 = x.g2

function globals() {
    gg0(7)
    is7(gg1(7))
    is77(gg2(7))
    let x = S<integer> { a: 7 }
    hh0(x)
    is7(hh1(x))
    is77(hh2(x))
    ii0()
    is7(ii1())
    is77(ii2())
}

function recursive() {
    {
        let got = recur1<integer>(5)
        let want = 110
        if got != want {
            panic(fmt::sprintf("recur1[int](5) = %d, want = %d", got, want))
        }
    }
}

export interface IntegerValue = integer | int32 | int64

function recur1<T: IntegerValue>(n: T) -> T {
    if n == 0 or n == 1 {
        return 1 as T
    } else {
        return n * recur2(n - 1)
    }
}

function recur2<T: IntegerValue>(n: T) -> T {
    let mutable list = ([T])::with_length(n)
    for i in 0..<list.length() {
        list[i] = (i + 1) as T
    }
    let mutable sum: T = T::zero()
    for elt in list {
        sum += elt
    }
    return sum + recur1(n - 1)
}
