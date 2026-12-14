// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug179.x
module main

function main() {
    label 'l:
    loop {
        loop {
            break 'l2
            continue 'l2
        }
    }
    label 'l1:
    let x = 1
    _ = x
    loop {
        break 'l1
        continue 'l1
    }
    jump 'l
}
