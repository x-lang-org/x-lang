// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43835.x
module main

function main() {
    if f() {
        panic("FAIL")
    }
    {
        let (bad, _) = g()
        if bad {
            panic("FAIL")
        }
    }
    {
        let (bad, _) = h()
        if bad {
            panic("FAIL")
        }
    }
}

function f() -> boolean {
    let mutable bad: boolean = false
    defer function() {
        recover()
    }()
    let p: &integer = nil
    (bad, _) = (true, *p)
    return bad
}

function g() -> (boolean, integer) {
    defer function() {
        recover()
    }()
    let p: &integer = nil
    return (true, *p)
}

function h() -> (boolean, integer) {
    defer function() {
        recover()
    }()
    let p: &integer = nil
    return (true, *p)
}
