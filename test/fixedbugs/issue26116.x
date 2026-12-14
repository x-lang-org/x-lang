// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue26116.x
module main

function main() {
    let s = [0, 1, 2]
    let mutable i = 1
    while i > 0 and s[i] != 2 {
        i += 1
    }
    if i != 2 {
        panic("loop didn't run")
    }
}
