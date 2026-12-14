// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test case for https://golang.org/issue/692

// X 0.0.1 — test/fixedbugs/bug264.x
module main

let foo_count = 0

let bar_count = 0

let bal_count = 0

function foo() -> (integer, integer) {
    foo_count += 1
    return (0, 0)
}

function bar() -> (integer, integer) {
    bar_count += 1
    return (0, 0)
}

function bal() -> (integer, integer) {
    bal_count += 1
    return (0, 0)
}

let mutable a

let mutable b

let mutable c

function main() {
    if foo_count != 1 {
        panic("fooCount != 1")
    }
    if bar_count != 1 {
        panic("barCount != 1")
    }
    if bal_count != 1 {
        panic("balCount != 1")
    }
}
