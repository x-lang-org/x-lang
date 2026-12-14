// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure that the line number is reported correctly
// for faulting instructions.

// X 0.0.1 — test/fixedbugs/issue34123.x
module main

import fmt
import runtime

let mutable x: byte

let mutable p: &byte

//x:noinline
function f() {
    let mutable q = p
    x = 11
    *q = 12
}

function main() {
    defer function() {
        recover()
        let pcs: [uintptr; 10] = ([uintptr; 10])::zero()
        let n = runtime::callers(1, pcs[..])
        let mutable frames = runtime::callers_frames(pcs[..<n])
        loop {
            let (f_1, more) = frames.next()
            if f_1.function == "main.f" and f_1.line != 24 {
                panic(fmt::errorf("expected line 24, got line %d", f_1.line))
            }
            if not more {
                break
            }
        }
    }()
    f()
}
