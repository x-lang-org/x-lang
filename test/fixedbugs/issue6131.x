// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6131: missing typecheck after reducing
// n%1 == 0 to a constant value.

// X 0.0.1 — test/fixedbugs/issue6131.x
module main

function is_good(n: integer) -> boolean {
    return n % 1 == 0
}

function main() {
    if not is_good(256) {
        panic("!isGood")
    }
}
