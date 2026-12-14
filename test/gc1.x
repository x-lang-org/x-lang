// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// A simple test of the garbage collector.

// X 0.0.1 — test/gc1.x
module main

function main() {
    {
        let mutable i = 0
        while i < 1e5 {
            let x = &([byte; 100])::zero()
            _ = x
            i += 1
        }
    }
}
