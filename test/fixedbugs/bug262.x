// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug262.x
module main

import errors
import strconv

let mutable trace: string

function f() -> string {
    trace += "f"
    return "abc"
}

function g() -> &Error {
    trace += "g"
    let mutable x: Error = nil
    return &x
}

function h() -> string {
    trace += "h"
    return "123"
}

function i() -> &integer {
    trace += "i"
    let mutable i: integer = 0
    return &i
}

function main() {
    let mutable m = ({string: integer})::new()
    (m[f()], *g()) = strconv::atoi(h())
    if m["abc"] != 123 or trace != "fgh" {
        println("BUG", m["abc"], trace)
        panic("fail")
    }
    let mutable mm = ({string: Error})::new()
    trace = ""
    mm["abc"] = errors::new("invalid")
    (*i(), mm[f()]) = strconv::atoi(h())
    if mm["abc"] != nil or trace != "ifh" {
        println("BUG1", mm["abc"], trace)
        panic("fail")
    }
}
