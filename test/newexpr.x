// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/newexpr.x
module main

// Issue #45624 is the proposal to accept new(expr) in go1.26.
// Here we test its run-time behavior.
function main() {
    {
        let p = &integer::zero()
        if *p != 123 {
            panic("wrong value")
        }
    }
    {
        let x = 42
        let p = &X::zero()
        if *p != x {
            panic("wrong value")
        }
    }
    {
        let x = ([integer; 2]) { 123, 456 }
        let p = &X::zero()
        if *p != x {
            panic("wrong value")
        }
    }
    {
        let i: integer = 0
        let v = &boolean::zero()
        if *v != false {
            panic("wrong value")
        }
    }
}

let x = &integer::zero()

let y = x
