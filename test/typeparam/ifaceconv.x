// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that we can convert type parameters to both empty
// and nonempty interfaces, and named and nonnamed versions
// thereof.

// X 0.0.1 — test/typeparam/ifaceconv.x
module main

import fmt

export interface E {}

function f<T>(x: T) -> any {
    let i: any = x
    return i
}

function fs<T>(x: T) -> any {
    let y: [T] = [x]
    let i: any = y
    return i
}

function g<T>(x: T) -> E {
    let i: E = x
    return i
}

export interface C {
    private function foo() -> integer
}

type MyInt = integer

function (x: MyInt).foo() -> integer {
    return (x + 1) as integer
}

function h<T: C>(x: T) -> interface { private function foo() -> integer } {
    let i: interface { private function foo() -> integer } = x
    return i
}

function i<T: C>(x: T) -> C {
    let i: C = x
    return i
}

function j<T: C>(t: T) -> C {
    return t as C
}

function js<T>(x: T) -> any {
    let y: [T] = [x]
    return y as any
}

function main() {
    {
        let got = f<integer>(7)
        let want = 7
        if got != want {
            panic(fmt::sprintf("got %d want %d", got, want))
        }
    }
    {
        let got = fs<integer>(7)
        let want = [7]
        if assert_as<[integer]>(got)[0] != want[0] {
            panic(fmt::sprintf("got %d want %d", got, want))
        }
    }
    {
        let got = g<integer>(7)
        let want = 7
        if got != want {
            panic(fmt::sprintf("got %d want %d", got, want))
        }
    }
    {
        let got = h<MyInt>(7).foo()
        let want = 8
        if got != want {
            panic(fmt::sprintf("got %d want %d", got, want))
        }
    }
    {
        let got = i<MyInt>(7).foo()
        let want = 8
        if got != want {
            panic(fmt::sprintf("got %d want %d", got, want))
        }
    }
    {
        let got = j<MyInt>(7).foo()
        let want = 8
        if got != want {
            panic(fmt::sprintf("got %d want %d", got, want))
        }
    }
    {
        let got = js<integer>(7)
        let want = [7]
        if assert_as<[integer]>(got)[0] != want[0] {
            panic(fmt::sprintf("got %d want %d", got, want))
        }
    }
}
