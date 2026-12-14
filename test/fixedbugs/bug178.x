// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug178.x
module main

function main() {
    label 'l:
    let mutable i = 0
    while i < 1 {
        label 'l1:
        loop {
            break 'l
        }
        panic("BUG: not reached - break")
        if false {
            jump 'l1
        }
        i += 1
    }
    label 'l2:
    let mutable i = 0
    while i < 1 {
        label 'l3:
        loop {
            i += 1
            continue 'l2
        }
        panic("BUG: not reached - continue")
        if false {
            jump 'l3
        }
        i += 1
    }
}
