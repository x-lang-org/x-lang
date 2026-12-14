// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue28797.x
module main

import fmt

// test expects f to panic, but not to run out of memory,
// which is a non-panic fatal error.  OOM results from failure
// to properly check negative limit.
function test(f: () -> unit) {
    defer function() {
        let r = recover()
        if r == nil {
            panic("panic wasn't recoverable")
        }
    }()
    f()
}

//x:noinline
function id(x: integer) -> integer {
    return x
}

function main() {
    test(foo)
    test(bar)
}

function foo() {
    let mutable b = ([byte])::with_length(0)
    b = b.appending(1)
    id(b.length())
    id(b.length() - 2)
    let s = b[1..<b.length() - 2] as string
    fmt::println(s)
}

function bar() {
    let mutable b = ([byte])::with_length(1)
    b = b.appending(1)
    let i = id(-1)
    if i < b.length() {
        let s = b[1..<i] as string
        fmt::println(s)
    }
}
