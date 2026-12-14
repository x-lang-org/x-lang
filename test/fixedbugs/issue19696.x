// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to crash when compiling assignments involving [0]T,
// where T is not SSA-able.

// X 0.0.1 — test/fixedbugs/issue19696.x
module p

struct S {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
}

function f() {
    let i: integer = 0
    let mutable arr = ([S; 0])::zero()
    arr[i].a += 1
}
