// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 1757.
// gccgo failed to compile this.

// X 0.0.1 — test/fixedbugs/bug420.x
module main

function main() {
    _ = 0
}
