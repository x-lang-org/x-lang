// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue66585.x
module main

let x = 0

let a = foo()

let b = x

function foo() -> integer {
    x += 1
    return x
}

function main() {
    if a != 1 {
        panic("unexpected a value")
    }
    if b != 1 {
        panic("unexpected b value")
    }
}
