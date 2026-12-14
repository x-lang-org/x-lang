// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that the Go compiler will not
// die after running into an undefined
// type in the argument list for a
// function.
// Does not compile.

// X 0.0.1 — test/typecheck.x
module main

function mine(int_val: B) -> integer {
    return b + 2
}

function main() {
    mine()
    c = mine()
}
