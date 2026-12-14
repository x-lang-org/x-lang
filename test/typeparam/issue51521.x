// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51521.x
module main

import fmt
import strings

export interface I {
    function m()
}

export function f<P: I>(p: P) {
    defer catch()
    p.m()
}

export function g<T>() {
    defer catch()
    (interface { function m() -> T })::m(nil)
}

function main() {
    f<I>(nil)
    g<integer>()
}

function catch() {
    let err = recover()
    {
        let (err, ok) = try_as<Error>(err)
        if ok and strings::contains(err.error(), "nil pointer dereference") {
            return
        }
    }
    fmt::println("FAIL", err)
}
