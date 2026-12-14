// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/shape1.x
module main

export interface I {
    private function foo() -> integer
}

// There should be one instantiation of f for both squarer and doubler.
// Similarly, there should be one instantiation of f for both *incrementer and *decrementer.
function f<T: I>(x: T) -> integer {
    return x.foo()
}

type Squarer = integer

function (x: Squarer).foo() -> integer {
    return (x * x) as integer
}

type Doubler = integer

function (x: Doubler).foo() -> integer {
    return (2 * x) as integer
}

type Incrementer = int16

function (x: &Incrementer).foo() -> integer {
    return (*x + 1) as integer
}

type Decrementer = int32

function (x: &Decrementer).foo() -> integer {
    return (*x - 1) as integer
}

function main() {
    println(f(5 as Squarer))
    println(f(5 as Doubler))
    let mutable i: Incrementer = 5
    println(f(&i))
    let mutable d: Decrementer = 5
    println(f(&d))
}
