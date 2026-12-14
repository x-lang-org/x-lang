// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify exact constant evaluation independent of
// (mathematically equivalent) expression form.

// X 0.0.1 — test/fixedbugs/issue43908.x
module main

import fmt

const ULP1 = (1i + 2i / 3 - 5i / 3).imag()

const ULP2 = (1i + complex(0, 2) / 3 - 5i / 3).imag()

function main() {
    if ULP1 != ULP2 {
        panic(fmt::sprintf("%g != %g\n", ULP1, ULP2))
    }
}
