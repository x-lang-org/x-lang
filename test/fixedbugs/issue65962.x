// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue65962.x
module main

function main() {
    test1()
    test2()
}

export interface I {
    private function f()
    private function g()
    private function h()
}

//x:noinline
function ld<T>() {
    let x: I = nil
    {
        let (_, ok) = try_as<T>(x)
        if ok {
        }
    }
}

function is_i(x: any) {
    _ = assert_as<I>(x)
}

function test1() {
    defer function() {
        recover()
    }()
    ld<boolean>()
    _ = assert_as<I>(false as any)
}

export type B = boolean

function (B).f() {
}

function (B).g() {
}

function test2() {
    defer function() {
        recover()
    }()
    ld<B>()
    _ = assert_as<I>(false as B as any)
}
