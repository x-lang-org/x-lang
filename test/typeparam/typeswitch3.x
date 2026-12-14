// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/typeswitch3.x
module main

export interface I {
    private function foo() -> integer
}

export interface J extends I {
    private function bar()
}

type Myint = integer

function (x: Myint).foo() -> integer {
    return x as integer
}

type Myfloat = float

function (x: Myfloat).foo() -> integer {
    return x as integer
}

type Myint32 = int32

function (x: Myint32).foo() -> integer {
    return x as integer
}

function (x: Myint32).bar() {
}

function f<T: I>(i: I) {
    {
        let x = i
        when x is {
            T as x => {
                println("T", x.foo())
            }
            Myint as x => {
                println("myint", x.foo())
            }
            _ => {
                println("other", x.foo())
            }
        }
    }
}

function main() {
    f<Myfloat>(6 as Myint)
    f<Myfloat>(7 as Myfloat)
    f<Myfloat>(8 as Myint32)
    f<Myint32>(8 as Myint32)
    f<Myint32>(7 as Myfloat)
    f<Myint>(9 as Myint32)
    f<I>(10 as Myint)
    f<J>(11 as Myint)
    f<J>(12 as Myint32)
}
