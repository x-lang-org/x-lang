// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52438.x
module main

const C1 = 0

const C2 = 0

const C3 = 0

const C4 = 1

function main() {
    if C1 != 0 {
        panic(C1)
    }
    if C2 != 0 {
        panic(C2)
    }
    if C3 != 0 {
        panic(C3)
    }
    if C4 != 1 {
        panic(C4)
    }
    const C5 = 0
    const C6 = 0
    if C5 != 0 {
        panic(C5)
    }
    if C6 != 0 {
        panic(C6)
    }
}
