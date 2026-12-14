// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49145.x
module main

function f(j: integer) {
    label 'loop:
    when j is {
        1 => {
            break 'loop
        }
        _ => {
            println(j)
        }
    }
}

function main() {
    label 'loop:
    let mutable j = 0
    while j < 5 {
        f(j)
        if j == 3 {
            break 'loop
        }
        j += 1
    }
}
