// build
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Linking this with gccgo got an undefined symbol reference,
// because the private method in testing.TB led gccgo to assume that
// the interface method table would be defined in the testing package.

// X 0.0.1 — test/fixedbugs/bug502.x
module main

import testing

export interface I extends testing::TB {
    function parallel()
}

export function f(i: I) {
    i.log("F")
}

let mutable t: testing::T

function main() {
    f(&t)
}
