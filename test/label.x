// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that erroneous labels are caught by the compiler.
// This set is caught by pass 1.
// Does not compile.

// X 0.0.1 — test/label.x
module main

let mutable x: integer

function f() {
    label 'l1:
    loop {
    }
    label 'l2:
    wait race {
    }
    label 'l3:
    when {
    }
    label 'l4:
    if true {
    }
    label 'l5:
    f()
    label 'l6:
    f()
    label 'l6:
    f()
    if x == 20 {
        jump 'l6
    }
    label 'l7:
    loop {
        break 'l7
    }
    label 'l8:
    loop {
        if x == 21 {
            continue 'l8
        }
    }
    label 'l9:
    when {
        true => {
            break 'l9
            label 'defalt:
        }
    }
    label 'l10:
    wait race {
        _ => {
            break 'l10
        }
    }
    jump 'l10
    jump 'go2
}
