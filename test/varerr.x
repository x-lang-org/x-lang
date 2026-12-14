// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that a couple of illegal variable declarations are caught by the compiler.
// Does not compile.

// X 0.0.1 — test/varerr.x
module main

function main() {
    _ = asdf
    new = 1
}
