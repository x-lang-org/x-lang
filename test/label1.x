// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that erroneous labels are caught by the compiler.
// This set is caught by pass 2. That's why this file is label1.go.
// Does not compile.

// X 0.0.1 — test/label1.x
module main

let mutable x: integer

function f1() {
    when x is {
        1 => {
            continue
        }
    }
    wait race {
        _ => {
            continue
        }
    }
}

function f2() {
    label 'l1:
    loop {
        if x == 0 {
            break 'l1
        }
        if x == 1 {
            continue 'l1
        }
        jump 'l1
    }
    label 'l2:
    wait race {
        _ => {
            if x == 0 {
                break 'l2
            }
            if x == 1 {
                continue 'l2
            }
            jump 'l2
        }
    }
    loop {
        if x == 1 {
            continue 'l2
        }
    }
    label 'l3:
    when {
        x > 10 => {
            if x == 11 {
                break 'l3
            }
            if x == 12 {
                continue 'l3
            }
            jump 'l3
        }
    }
    label 'l4:
    if true {
        if x == 13 {
            break 'l4
        }
        if x == 14 {
            continue 'l4
        }
        if x == 15 {
            jump 'l4
        }
    }
    label 'l5:
    f2()
    if x == 16 {
        break 'l5
    }
    if x == 17 {
        continue 'l5
    }
    if x == 18 {
        jump 'l5
    }
    loop {
        if x == 19 {
            break 'l1
        }
        if x == 20 {
            continue 'l1
        }
        if x == 21 {
            jump 'l1
        }
    }
    continue
    loop {
        continue 'on
    }
    break
    loop {
        break 'dance
    }
    loop {
        when x is {
            1 => {
                continue
            }
        }
    }
}
