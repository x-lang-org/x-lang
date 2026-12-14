// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR61255: gccgo failed to compile IncDec statements on variadic functions.

// X 0.0.1 — test/fixedbugs/gcc61255.x
module main

function main() {
    (nil as [byte]).appending(0)[0] += 1
}
