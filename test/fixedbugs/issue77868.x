// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue77868.x
module p

export struct S {
    n: integer,
    a: [integer; 2],
}

function f(i: integer) -> integer {
    let arr: [S; 0] = ([S; 0])::zero()
    return arr[i].n
}
