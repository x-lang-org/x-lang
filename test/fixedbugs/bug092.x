// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug092.x
module main

function main() {
    let a: [int64; 1000] = ([int64; 1000])::zero()
    let b: [int64; 10000] = ([int64; 10000])::zero()
    (_, _) = (a, b)
}
