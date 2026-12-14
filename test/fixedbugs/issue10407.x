// runoutput
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 10407: gccgo failed to remove carriage returns
// from raw string literals.

// X 0.0.1 — test/fixedbugs/issue10407.x
module main

import fmt

function main() {
    fmt::println("package main\nfunc main() { if `a\rb\r\nc` != \"ab\\nc\" { panic(42) }}")
}
