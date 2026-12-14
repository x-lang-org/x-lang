// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 8761
// used to confuse code generator into using temporary before initialization.
// caused 'variable live at entry' error in liveness analysis.

// X 0.0.1 — test/fixedbugs/issue8761.x
module p

function f1() {
    type C = Channel<integer>
    _ = ([[C]; 1]) { [Channel<integer>::new()] }
}

function f2() {
    interface C {}
    _ = ([[C]; 1]) { [recover()] }
}

function f3() {
    type C = &integer
    _ = ([[C]; 1]) { [&integer::zero()] }
}
