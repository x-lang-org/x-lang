// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 4066: return values not being spilled eagerly enough

// X 0.0.1 — test/fixedbugs/issue4066.x
module main

function main() {
    let n = foo()
    if n != 2 {
        println(n)
        panic("wrong return value")
    }
}

struct Terr {}

function foo() -> integer {
    let mutable val: integer = 0
    _ = val
    val = 0
    defer function() {
        {
            let x = recover()
            if x != nil {
                _ = assert_as<Terr>(x)
            }
        }
    }()
    loop {
        val = 2
        foo1()
    }
    panic("unreachable")
}

function foo1() {
    panic(Terr {})
}
