// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4156: out of fixed registers when chaining method calls.
// Used to happen with 6g.

// X 0.0.1 — test/fixedbugs/bug455.x
module main

interface Test_i {
    function test() -> Test_i
    function result() -> boolean
}

struct Test_t {}

function new_test() -> &Test_t {
    return &Test_t {}
}

type TestFn = (string) -> TestFn

function main() {
    let mutable test = new_test()
    when {
        test.test().test().test().test().test().test().test().test().test().test().result() => {
        }
        _ => {
            panic("Result returned false unexpectedly")
        }
    }
}

export function (t: &Test_t).test() -> Test_i {
    return t
}

export function (t: &Test_t).result() -> boolean {
    return true
}
