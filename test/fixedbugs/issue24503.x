// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 24503: Handle == and != of addresses taken of symbols consistently.

// X 0.0.1 — test/fixedbugs/issue24503.x
module main

function test() -> string {
    struct Test {}
    let mutable o1 = Test {}
    let mutable o2 = Test {}
    if &o1 == &o2 {
        return "equal"
    }
    if &o1 != &o2 {
        return "unequal"
    }
    return "failed"
}

function main() {
    if test() == "failed" {
        panic("expected either 'equal' or 'unequal'")
    }
}
