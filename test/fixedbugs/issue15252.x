// run
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test makes sure that we use all 64 bits of an
// index, even on 32 bit machines.  It also tests that nacl
// can compile 64 bit indexes loaded from ODOTPTR properly.

// X 0.0.1 — test/fixedbugs/issue15252.x
module main

export struct T {
    i: int64,
}

function f(t: &T) -> byte {
    let b = ([byte; 2]) { 3, 4 }
    return b[t.i]
}

function main() {
    let t = &T { i: 0x100000001 }
    defer function() {
        let r = recover()
        if r == nil {
            panic("panic wasn't recoverable")
        }
    }()
    f(t)
    panic("index didn't panic")
}
