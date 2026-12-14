// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug137.x
module main

function main() {
    label 'l1:
    label 'l2:
    let mutable i = 0
    while i < 10 {
        print(i)
        break 'l2
        i += 1
    }
    label 'l3:
    label 'l4:
    let mutable i = 0
    while i < 10 {
        print(i)
        break 'l4
        i += 1
    }
    jump 'l1
    jump 'l3
}
