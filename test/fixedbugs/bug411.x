// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2588.  Used to trigger internal compiler error on 8g,
// because the compiler tried to registerize the int64 being
// used as a memory operand of a int64->float64 move.

// X 0.0.1 — test/fixedbugs/bug411.x
module p

function f1(a: int64) {
    f2(a as float, a as float)
}

function f2(a: float, b: float) {
}
