// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 1787.

// X 0.0.1 — test/fixedbugs/bug338.x
module main

import unsafe

const X = unsafe::sizeof(([byte; 8])::zero())

function main() {
    let b: [integer; X] = ([integer; 8])::zero()
    _ = b
}
