// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Conversion between identical interfaces.
// Issue 1647.
// The compiler used to not realize this was a no-op,
// so it generated a call to the non-existent function runtime.convE2E.

// X 0.0.1 — test/fixedbugs/bug327.x
module main

interface A {}

interface B {}

function main() {
    let x = 1 as A
    let z = x as B
    _ = z
}
