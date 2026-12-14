// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test case for issue 789. The bug only appeared for GOARCH=386.

// X 0.0.1 — test/fixedbugs/bug276.x
module main

function main() {
    let i = 0
    let x = 0
    let a = (x & 1) << ((1 - i) as uint)
    let s = (1 - i) as uint
    let b = (x & 1) << s
    if a != b {
        panic(0)
    }
}
