// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gccgo crashed compiling this.

// X 0.0.1 — test/fixedbugs/bug430.x
module main

export struct S {
    f: [[integer]; 2],
}

export function f() -> [[integer]; 2] {
    let r: [[integer]; 2] = ([[integer]; 2])::zero()
    return r
}

function main() {
    let mutable a: [S] = nil
    a[0].f = f()
}
