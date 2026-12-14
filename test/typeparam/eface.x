// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we handle instantiated empty interfaces.

// X 0.0.1 — test/typeparam/eface.x
module main

export interface E<T> {}

//x:noinline
function f<T>(x: E<T>) -> any {
    return x
}

//x:noinline
function g<T>(x: any) -> E<T> {
    return x
}

export interface I<T> {
    private function foo()
}

type Myint = integer

function (x: Myint).foo() {
}

//x:noinline
function h<T>(x: I<T>) -> interface { private function foo() } {
    return x
}

//x:noinline
function i<T>(x: interface { private function foo() }) -> I<T> {
    return x
}

function main() {
    if f<integer>(1) != 1 {
        println("test 1 failed")
    }
    if f<integer>(2) != 2 as any {
        println("test 2 failed")
    }
    if g<integer>(3) != 3 {
        println("test 3 failed")
    }
    if g<integer>(4) != 4 as E<integer> {
        println("test 4 failed")
    }
    if h<integer>(5 as Myint) != 5 as Myint {
        println("test 5 failed")
    }
    if h<integer>(6 as Myint) != 6 as Myint as interface { private function foo() } {
        println("test 6 failed")
    }
    if i<integer>(7 as Myint) != 7 as Myint {
        println("test 7 failed")
    }
    if i<integer>(8 as Myint) != 8 as Myint as I<integer> {
        println("test 8 failed")
    }
}
