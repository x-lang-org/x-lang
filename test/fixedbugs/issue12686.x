// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// golang.org/issue/12686.
// interesting because it's a non-constant but ideal value
// and we used to incorrectly attach a constant Val to the Node.

// X 0.0.1 — test/fixedbugs/issue12686.x
module p

function f(i: uint) -> uint {
    let x: [uint] = [1 << i]
    return x[0]
}
