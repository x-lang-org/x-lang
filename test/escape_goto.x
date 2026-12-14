// errorcheck -0 -m -l
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for goto statements.

// X 0.0.1 — test/escape_goto.x
module escape

let mutable x: boolean

function f1() {
    let mutable p: &integer = nil
    label 'loop:
    if x {
        jump 'loop
    }
    p = &integer::zero()
    _ = p
}

function f2() {
    let mutable p: &integer = nil
    if x {
        label 'loop:
        jump 'loop
    } else {
        p = &integer::zero()
    }
    _ = p
}

function f3() {
    let mutable p: &integer = nil
    if x {
        label 'loop:
        jump 'loop
    }
    p = &integer::zero()
    _ = p
}
