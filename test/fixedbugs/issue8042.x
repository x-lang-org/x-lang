// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that gotos across non-variable declarations
// are accepted.

// X 0.0.1 — test/fixedbugs/issue8042.x
module p

function f1() {
    jump 'l1
    const X = 0
    label 'l1:
    jump 'l2
    type T = integer
    label 'l2:
}

function f2() {
    {
        jump 'l1
    }
    const X = 0
    label 'l1:
    {
        jump 'l2
    }
    type T = integer
    label 'l2:
}

function f3(d: integer) {
    if d > 0 {
        jump 'l1
    } else {
        jump 'l2
    }
    const X = 0
    label 'l1:
    when d is {
        1 => {
            jump 'l3
        }
        2 => {
        }
        _ => {
            jump 'l4
        }
    }
    type T1 = integer
    label 'l2:
    const Y = 1
    label 'l3:
    while d > 0 {
        if d < 10 {
            jump 'l4
        }
    }
    type T2 = integer
    label 'l4:
    wait race {
        _ => {
            jump 'l5
        }
    }
    type T3 = integer
    label 'l5:
}
