// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This is a test case for issue 788.

// X 0.0.1 — test/fixedbugs/bug275.x
module main

function main() {
    let a: [complex32; 1] = ([complex32; 1])::zero()
    let t = a[0]
    _ = t.real()
    _ = a[0].real()
}
