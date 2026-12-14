// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49100.x
module main

function f(j: integer) {
    label 'loop:
    let mutable i = 0
    while i < 4 {
        if i == 1 {
            i += 1
            continue 'loop
        }
        println(j, i)
        i += 1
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
