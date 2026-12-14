// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test for cases where certain instantiations of a generic function (F in this
// example) will always fail on a type assertion or mismatch on a type case.

// X 0.0.1 — test/typeparam/issue50002.x
module main

import fmt

export struct S {}

export function (S).m() -> byte {
    return 0
}

export interface I<T> {
    function m() -> T
}

export function f<T, A>(x: I<T>, should_match: boolean) {
    when x is {
        A => {
            if not should_match {
                fmt::printf("wanted mis-match, got match")
            }
        }
        _ => {
            if should_match {
                fmt::printf("wanted match, got mismatch")
            }
        }
    }
    let (_, ok) = try_as<A>(x)
    if ok != should_match {
        fmt::printf("ok: got %v, wanted %v", ok, should_match)
    }
    if not should_match {
        defer function() {
            if should_match {
                fmt::printf("Shouldn't have panicked")
            }
            recover()
        }()
    }
    _ = assert_as<A>(x)
    if not should_match {
        fmt::printf("Should have panicked")
    }
}

function main() {
    f<byte, string>(S {}, false)
    f<byte, S>(S {}, true)
    f<byte, S>(S {} as I<byte>, true)
}
