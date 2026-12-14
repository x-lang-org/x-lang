// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR61254: gccgo failed to compile a slice expression with missing indices.

// X 0.0.1 — test/fixedbugs/gcc61254.x
module main

function main() {
    (nil as [[integer]])[..][0][0] += 1
}
