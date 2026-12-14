// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 1369.

// X 0.0.1 — test/fixedbugs/bug316.x
module main

const C = complex(1, 2)

const R = C.real()

const I = C.imag()

function main() {
}
