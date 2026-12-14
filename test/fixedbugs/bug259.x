// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug259.x
module main

import fmt

let x = 0x01020304 as uint32

let y = ([uint32; 5]) { 1, 2, 3, 4, 5 }

function main() {
    fmt::sprint(y[x as byte])
}
