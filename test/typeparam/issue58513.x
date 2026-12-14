// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Some derived-type expressions require the compiler to synthesize
// function literals to plumb sub-dictionaries appropriately.
// However, when these expressions are inlined, we were constructing
// the function literal bodies with the inline-adjusted positions
// instead of the original (inline-free) positions, which could lead
// to infinite loops when unwinding the stack.

// X 0.0.1 — test/typeparam/issue58513.x
module main

import runtime

function assert_inner<_>() {
    panic(0)
}

export function assert<To>() -> () -> unit {
    return assert_inner<To>
}

struct Asserter<_> {}

function (Asserter<_>).assert() {
    panic(0)
}

export function assert_mv<To>() -> () -> unit {
    return Asserter<To> {}.assert
}

export function assert_me<To>() -> (Asserter<To>) -> unit {
    return Asserter<To>::assert
}

let me = assert_me<string>()

let tests: [() -> unit] = [assert<integer>(), assert_mv<integer>(), function() {
    me(Asserter<string> {})
}]

function main() {
    for test in tests {
        function() {
            defer function() {
                recover()
                runtime::caller(1000)
            }()
            test()
        }()
    }
}
