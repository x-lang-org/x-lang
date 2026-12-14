// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4173

// X 0.0.1 — test/fixedbugs/bug454.x
module main

function main() {
    let arr: &[integer; 10] = nil
    let mutable s = 0
    for i in 0..<arr.length() {
        s += i
    }
    if s != 45 {
        println("BUG")
    }
}
