// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to crash when compiling assignments involving [0]T,
// where T is not SSA-able.

// X 0.0.1 — test/fixedbugs/issue19671.x
module a

function f() {
    let i: integer = 0
    let mutable arr = ([[integer; 2]; 0])::zero()
    arr[i][0] = 0
}
