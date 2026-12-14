// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73476.x
module main

//x:noinline
function f(p: &[integer; 4]) {
    for i in 0..<(*p).length() {
        println(i)
    }
}

function main() {
    f(nil)
}
