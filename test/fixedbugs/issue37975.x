// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure runtime.panicmakeslice* are called.

// X 0.0.1 — test/fixedbugs/issue37975.x
module main

import strings

function main() {
    let x: byte = 0
    _ = ([integer])::with_length_and_capacity(x, 300)
    let cap_out_of_range = function() {
        let i = 2
        let mutable s = ([integer])::with_length_and_capacity(i, 1)
        s[0] = 1
    }
    let len_out_of_range = function() {
        let i = -1
        let mutable s = ([integer])::with_length_and_capacity(i, 3)
        s[0] = 1
    }
    let tests: [struct { f: () -> unit, panic_str: string }] = [struct { f: () -> unit, panic_str: string } { f: cap_out_of_range, panic_str: "cap out of range" }, struct { f: () -> unit, panic_str: string } { f: len_out_of_range, panic_str: "len out of range" }]
    for tc in tests {
        should_panic(tc.panic_str, tc.f)
    }
}

function should_panic(str: string, f: () -> unit) {
    defer function() {
        let err = recover()
        let runtime_err = (assert_as<Error>(err)).error()
        if not strings::contains(runtime_err, str) {
            panic("got panic " + runtime_err + ", want " + str)
        }
    }()
    f()
}
