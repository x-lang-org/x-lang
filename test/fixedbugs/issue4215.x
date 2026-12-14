// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4215.x
module main

function foo() -> (integer, integer) {
    return 2.3
}

function foo2() {
    return (2 as integer, 2)
}

function foo3(v: integer) -> (integer, integer, integer, integer) {
    if v >= 0 {
        return 1
    }
    return (2, 3)
}

function foo4(name: string) -> (string, integer) {
    when name is {
        "cow" => {
            return "moo"
        }
        "dog" => {
            return ("dog", 10, true)
        }
        "fish" => {
            return ""
        }
        _ => {
            return ("lizard", 10)
        }
    }
}

export type S = integer

export type T = string

export type U = float

function foo5() -> (S, T, U) {
    if false {
        return ""
    } else {
        let ptr = &T::zero()
        return ptr
    }
    return (&S::zero(), 12.34, 1 + 0i, 'r', true)
}

function foo6() -> (T, string) {
    return ("T", true, true)
}
