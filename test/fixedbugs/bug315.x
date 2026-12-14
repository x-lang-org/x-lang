// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 1368.

// X 0.0.1 — test/fixedbugs/bug315.x
module main

function main() {
    let mutable a = complex(2, 2)
    a /= 2
}
