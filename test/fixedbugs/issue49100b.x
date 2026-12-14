// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49100b.x
module main

function r(j: integer) {
    label 'loop:
    for (i, c) in "goclang" {
        if i == 2 {
            continue 'loop
        }
        println(c as string)
    }
}

function main() {
    label 'loop:
    let mutable j = 0
    while j < 4 {
        r(j)
        if j == 0 {
            break 'loop
        }
        j += 1
    }
}
