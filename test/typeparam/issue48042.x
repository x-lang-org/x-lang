// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48042.x
module main

import fmt
import reflect

export interface G<T> {
    private function g() -> () -> &T
}

export struct Foo<T> {}

// OCALL
function (l: &Foo<T>).f1() -> &T {
    return g<T>()()
}

// OCALLFUNC
function (l: &Foo<T>).f2() -> &T {
    let f = g<T>
    return f()()
}

// OCALLMETH
function (mutable l: &Foo<T>).f3() -> &T {
    return l.g()()
}

// OCALLINTER
function (l: &Foo<T>).f4() -> &T {
    let g: G<T> = l
    return g.g()()
}

// ODYNAMICDOTTYPE
function (l: &Foo<T>).f5() -> &T {
    let mutable x: any = nil
    x = g<T>
    return (assert_as<() -> () -> &T>(x))()()
}

function (l: &Foo<T>).g() -> () -> &T {
    return function() -> &T {
        let t = &T::zero()
        reflect::value_of(t).elem().set_int(100)
        return t
    }
}

function g<T>() -> () -> &T {
    return function() -> &T {
        let t = &T::zero()
        reflect::value_of(t).elem().set_int(100)
        return t
    }
}

function main() {
    let mutable foo = Foo<integer> {}
    {
        let n = *foo.f1()
        if n != 100 {
            panic(fmt::sprintf("%v", n))
        }
    }
    {
        let n = *foo.f2()
        if n != 100 {
            panic(fmt::sprintf("%v", n))
        }
    }
    {
        let n = *foo.f3()
        if n != 100 {
            panic(fmt::sprintf("%v", n))
        }
    }
    {
        let n = *foo.f4()
        if n != 100 {
            panic(fmt::sprintf("%v", n))
        }
    }
    {
        let n = *foo.f5()
        if n != 100 {
            panic(fmt::sprintf("%v", n))
        }
    }
}
