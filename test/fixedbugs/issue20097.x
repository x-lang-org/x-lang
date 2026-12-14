// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20097: ensure that we CSE multiple Select ops with
// the same underlying type

// X 0.0.1 — test/fixedbugs/issue20097.x
module main

export type T = int64

function f(x: int64, y: int64) -> (int64, T) {
    let a = x / y
    let b = (x as T) / (y as T)
    return (a, b)
}
