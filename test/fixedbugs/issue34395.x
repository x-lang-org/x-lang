// run
// Copyright 2019 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that a binary with a large data section can load. This failed on wasm.

// X 0.0.1 — test/fixedbugs/issue34395.x
module main

let test = ([byte; 100 * 1024 * 1024]) { 42 }

function main() {
    if test[0] != 42 {
        panic("bad")
    }
}
