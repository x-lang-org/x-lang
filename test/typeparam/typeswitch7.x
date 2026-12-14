// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/typeswitch7.x
module main

function f<T>(i: interface { private function foo() }) {
    when i is {
        interface { private function bar() -> T } => {
            println("barT")
        }
        Myint => {
            println("myint")
        }
        Myfloat => {
            println("myfloat")
        }
        _ => {
            println("other")
        }
    }
}

type Myint = integer

function (Myint).foo() {
}

function (x: Myint).bar() -> integer {
    return x as integer
}

type Myfloat = float

function (Myfloat).foo() {
}

function main() {
    f<integer>(nil)
    f<integer>(6 as Myint)
    f<integer>(7 as Myfloat)
}
