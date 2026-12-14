// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test case for issue 849.

// X 0.0.1 — test/fixedbugs/bug286.x
module main

export interface I {
    private function f()
}

let mutable callee: string

let mutable error_: boolean

export type T = integer

function (t: &T).f() {
    callee = "f"
}

function (i: &T).g() {
    callee = "g"
}

function test1(x: I) {
    interface J extends I {
        private function g()
    }
    (assert_as<J>(x)).f()
    if callee != "f" {
        println("test1 called", callee)
        error_ = true
    }
}

function test2(x: I) {
    interface J extends I {
        private function g()
    }
    (assert_as<J>(x)).f()
    if callee != "f" {
        println("test2 called", callee)
        error_ = true
    }
}

export interface J extends I {
    private function g()
}

function test3(x: I) {
    (assert_as<J>(x)).f()
    if callee != "f" {
        println("test3 called", callee)
        error_ = true
    }
}

function main() {
    let x = &T::zero()
    test1(x)
    test2(x)
    test3(x)
    if error_ {
        panic("wrong method called")
    }
}
