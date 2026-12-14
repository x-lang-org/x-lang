// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2821

// X 0.0.1 — test/fixedbugs/bug406.x
module main

struct Matrix {
    e: [integer],
}

function (a: Matrix).equal() -> boolean {
    for _ in 0..<a.e.length() {
    }
    for _ in 0..<a.e.length() {
    }
    return true
}

function main() {
    let a = Matrix {}
    let mutable i: any = nil
    i = true and a.equal()
    _ = i
}
