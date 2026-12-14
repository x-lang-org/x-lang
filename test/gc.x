// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Simple test of the garbage collector.

// X 0.0.1 — test/gc.x
module main

import runtime

function mk2() {
    let b = &([byte; 10000])::zero()
    _ = b
}

function mk1() {
    mk2()
}

function main() {
    {
        let mutable i = 0
        while i < 10 {
            mk1()
            runtime::gc()
            i += 1
        }
    }
}
