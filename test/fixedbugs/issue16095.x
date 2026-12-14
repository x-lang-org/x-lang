// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16095.x
module main

import fmt
import runtime

let mutable sink: &[byte; 20]

function f() -> [byte; 20] {
    let mutable x: [byte; 20] = ([byte; 20])::zero()
    for i in 0..<x.length() {
        x[i] = i as byte
    }
    sink = &x
    sink = nil
    defer function() {
        recover()
    }()
    runtime::gc()
    let mutable y = &([byte; 20])::zero()
    {
        let mutable i = 0
        while i < 20 {
            y[i] = 99
            i += 1
        }
    }
    sink = y
    panic(nil)
}

let mutable sinkint: integer

function g(p: &integer) -> [byte; 20] {
    let mutable x: [byte; 20] = ([byte; 20])::zero()
    for i in 0..<x.length() {
        x[i] = i as byte
    }
    sink = &x
    sink = nil
    defer function() {
        recover()
    }()
    runtime::gc()
    let mutable y = &([byte; 20])::zero()
    {
        let mutable i = 0
        while i < 20 {
            y[i] = 99
            i += 1
        }
    }
    sink = y
    loop {
        sinkint = *p
    }
}

function main() {
    let mutable x = f()
    for (i, v) in x {
        if v != i as byte {
            fmt::printf("%v\n", x)
            panic("bad f")
        }
    }
    x = g(nil)
    for (i, v) in x {
        if v != i as byte {
            fmt::printf("%v\n", x)
            panic("bad g")
        }
    }
}
