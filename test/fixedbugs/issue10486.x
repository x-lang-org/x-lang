// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 10486.
// Check stack walk during div by zero fault,
// especially on software divide systems.

// X 0.0.1 — test/fixedbugs/issue10486.x
module main

import runtime

export let mutable a: integer

export let mutable b: integer

function div_zero() -> integer {
    defer function() {
        {
            let p = recover()
            if p != nil {
                let pcs: [uintptr; 512] = ([uintptr; 512])::zero()
                runtime::callers(2, pcs[..])
                runtime::gc()
            }
        }
    }()
    return a / b
}

function main() {
    a = 1
    div_zero()
}
