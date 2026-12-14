// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to crash when compiling functions containing
// forward refs in dead code.

// X 0.0.1 — test/fixedbugs/issue19678.x
module p

let mutable f: (integer) -> unit

function g() {
    label 'l1:
    let i = 0
    jump 'l1
    label 'l2:
    f(i)
    jump 'l2
}
