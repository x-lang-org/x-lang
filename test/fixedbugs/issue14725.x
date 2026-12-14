// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue14725.x
module main

import fmt

function f1() -> integer {
    let mutable x: integer = 0
    _ = x
    loop {
        defer function() {
            recover()
            x = 1
        }()
        panic(nil)
    }
}

let mutable sink: &integer

function f2() -> integer {
    let mutable x: integer = 0
    sink = &x
    defer function() {
        recover()
        x = 1
    }()
    panic(nil)
}

function f3(b: boolean) -> integer {
    let mutable x: integer = 0
    sink = &x
    defer function() {
        recover()
        x = 1
    }()
    if b {
        panic(nil)
    }
    return x
}

function main() {
    {
        let x = f1()
        if x != 1 {
            panic(fmt::sprintf("f1 returned %d, wanted 1", x))
        }
    }
    {
        let x = f2()
        if x != 1 {
            panic(fmt::sprintf("f2 returned %d, wanted 1", x))
        }
    }
    {
        let x = f3(true)
        if x != 1 {
            panic(fmt::sprintf("f3(true) returned %d, wanted 1", x))
        }
    }
    {
        let x = f3(false)
        if x != 1 {
            panic(fmt::sprintf("f3(false) returned %d, wanted 1", x))
        }
    }
}
