// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Compile-time constants, even if they cannot be represented
// accurately, should remain the same in operations that don't
// affect their values.

// X 0.0.1 — test/fixedbugs/issue30243.x
module main

import fmt

function main() {
    const X = 0.01
    const XI = 0.01i
    const XC = complex(0, X)
    if XI.imag() != X {
        fmt::printf("FAILED: %g != %g\n", XI.imag(), X)
    }
    if XI != complex(0, X) {
        fmt::printf("FAILED: %g != %g\n", XI, complex(0, X))
    }
}
