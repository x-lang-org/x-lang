// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4353. An optimizer bug in 8g triggers a runtime fault
// instead of an out of bounds panic.

// X 0.0.1 — test/fixedbugs/issue4353.x
module main

let mutable aib: [integer; 100000]

let paib: &[integer; 100000] = &aib

let i64: int64 = 100023

function main() {
    defer function() {
        recover()
    }()
    _ = paib[i64]
}
