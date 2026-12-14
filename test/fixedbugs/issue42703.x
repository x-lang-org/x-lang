// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42703.x
module main

let mutable ok: [boolean; 2]

function main() {
    f()()
    if not ok[0] or not ok[1] {
        panic("FAIL")
    }
}

function f() -> () -> unit {
    ok[0] = true
    return g
}

function g() {
    ok[1] = true
}
