// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/dottype.x
module main

function f<T>(x: any) -> T {
    return assert_as<T>(x)
}

function f2<T>(x: any) -> (T, boolean) {
    let (t, ok) = try_as<T>(x)
    return (t, ok)
}

export interface I {
    private function foo()
}

type Myint = integer

function (Myint).foo() {
}

type Myfloat = float

function (Myfloat).foo() {
}

function g<T: I>(x: I) -> T {
    return assert_as<T>(x)
}

function g2<T: I>(x: I) -> (T, boolean) {
    let (t, ok) = try_as<T>(x)
    return (t, ok)
}

function h<T>(x: any) -> struct { a: T, b: T } {
    return assert_as<struct { a: T, b: T }>(x)
}

function k<T>(x: any) -> interface { private function bar() -> T } {
    return assert_as<interface { private function bar() -> T }>(x)
}

type Mybar = integer

function (x: Mybar).bar() -> integer {
    return x as integer
}

function main() {
    let i: any = 3 as integer
    let j: I = 3 as Myint
    let x: any = 3 as float
    let y: I = 3 as Myfloat
    println(f<integer>(i))
    shouldpanic(function() {
        f<integer>(x)
    })
    println(f2<integer>(i))
    println(f2<integer>(x))
    println(g<Myint>(j))
    shouldpanic(function() {
        g<Myint>(y)
    })
    println(g2<Myint>(j))
    println(g2<Myint>(y))
    println(h<integer>(struct { a: integer, b: integer } { a: 3, b: 5 }).a)
    println(k<integer>(3 as Mybar).bar())
    struct Large {
        a: integer,
        b: integer,
        c: integer,
        d: integer,
        e: integer,
        f: integer,
    }
    println(f<Large>(Large {}).a)
    let (l2, ok) = f2<Large>(Large {})
    println(l2.a, ok)
}

function shouldpanic(x: () -> unit) {
    defer function() {
        let e = recover()
        if e == nil {
            panic("didn't panic")
        }
    }()
    x()
}
