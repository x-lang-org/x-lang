// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/typeswitch5.x
module main

type Myint = integer

function (x: Myint).foo() -> integer {
    return x as integer
}

type Myfloat = float

function (x: Myfloat).foo() -> float {
    return x as float
}

function f<T>(i: any) {
    when i is {
        interface { private function foo() -> T } as x => {
            println("fooer", x.foo())
        }
        _ => {
            println("other")
        }
    }
}

function main() {
    f<integer>(6 as Myint)
    f<integer>(7 as Myfloat)
    f<float>(8 as Myint)
    f<float>(9 as Myfloat)
}
