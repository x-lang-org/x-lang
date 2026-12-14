// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5755.dir/a.x
module a

export interface I {
    function f()
}

type Foo1 = [byte]

type Foo2 = [character]

type Foo3 = [uint8]

type Foo4 = [int32]

type Foo5 = string

type Foo6 = string

type Foo7 = string

type Foo8 = string

type Foo9 = string

export function (f: Foo1).f() {
    return
}

export function (f: Foo2).f() {
    return
}

export function (f: Foo3).f() {
    return
}

export function (f: Foo4).f() {
    return
}

export function (f: Foo5).f() {
    return
}

export function (f: Foo6).f() {
    return
}

export function (f: Foo7).f() {
    return
}

export function (f: Foo8).f() {
    return
}

export function (f: Foo9).f() {
    return
}

export function test1(s: string) -> I {
    return s as Foo1
}

export function test2(s: string) -> I {
    return s as Foo2
}

export function test3(s: string) -> I {
    return s as Foo3
}

export function test4(s: string) -> I {
    return s as Foo4
}

export function test5(s: [byte]) -> I {
    return s as Foo5
}

export function test6(s: [character]) -> I {
    return s as Foo6
}

export function test7(s: [uint8]) -> I {
    return s as Foo7
}

export function test8(s: [int32]) -> I {
    return s as Foo8
}

export function test9(s: integer) -> I {
    return s as Foo9
}

type Bar = {integer: integer}

export function (b: Bar).f() {
    return
}

export function test_bar() -> I {
    return { 1: 2 }
}

type Baz = integer

export function is_baz(x: any) -> boolean {
    let (_, ok) = try_as<Baz>(x)
    return ok
}

type Baz2 = integer

export function is_baz2(x: any) -> boolean {
    when x is {
        Baz2 => {
            return true
        }
        _ => {
            return false
        }
    }
}
