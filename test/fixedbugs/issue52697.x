// errorcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !386 && !amd64p32 && !arm && !mips && !mipsle

// X 0.0.1 — test/fixedbugs/issue52697.x
module main

function g() {
    let xs = ([[integer; 33]; 3000 * 2000])::zero()
    for x in xs {
        if x.length() > 50 {
        }
    }
}

function main() {
    defer f()
    g()
}

function f() {
}
