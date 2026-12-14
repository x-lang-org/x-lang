// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test defer.

// X 0.0.1 — test/defer.x
module main

import fmt

let mutable result: string

function add_int(i: integer) {
    result += fmt::sprint(i)
}

function test1helper() {
    {
        let mutable i = 0
        while i < 10 {
            defer add_int(i)
            i += 1
        }
    }
}

function test1() {
    result = ""
    test1helper()
    if result != "9876543210" {
        fmt::printf("test1: bad defer result (should be 9876543210): %q\n", result)
        panic("defer")
    }
}

function add_dot_dot_dot(v: [any]...) {
    result += fmt::sprint(v...)
}

function test2helper() {
    {
        let mutable i = 0
        while i < 10 {
            defer add_dot_dot_dot(i)
            i += 1
        }
    }
}

function test2() {
    result = ""
    test2helper()
    if result != "9876543210" {
        fmt::printf("test2: bad defer result (should be 9876543210): %q\n", result)
        panic("defer")
    }
}

function main() {
    test1()
    test2()
}
