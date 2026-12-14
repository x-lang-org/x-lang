// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug109.x
module bug109

function f(a: float) -> float {
    let mutable e = 1.0
    e = e * a
    return e
}
