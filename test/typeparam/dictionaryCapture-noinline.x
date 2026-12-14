// run -gcflags="-l"
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test situations where functions/methods are not
// immediately called and we need to capture the dictionary
// required for later invocation.

// X 0.0.1 — test/typeparam/dictionaryCapture-noinline.x
module main

function main() {
    functions()
    method_expressions()
    method_values()
    interface_methods()
    globals()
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
    let x = S<integer> { a: 7 }
    let f0 = S<integer>::g0
    f0(x)
    let f1 = S<integer>::g1
    is7(f1(x))
    let f2 = S<integer>::g2
    is77(f2(x))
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
