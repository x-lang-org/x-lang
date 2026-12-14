// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15733.x
module main

export struct S {
    a: [byte; 1 << 16],
}

function f1() {
    let p = &S {}
    _ = p
}

export type T = [byte; 1 << 16]

function f2() {
    let p = &T::zero()
    _ = p
}
