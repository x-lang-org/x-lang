// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test computes the precision of the compiler's internal multiprecision floats.

// X 0.0.1 — test/fixedbugs/issue7740.x
module main

import fmt
import math
import runtime

const ULP = 1.0 + 2.0 / 3.0 - 5.0 / 3.0

function main() {
    let mutable prec: float = 0.0
    when runtime::COMPILER is {
        "gc" => {
            prec = math::inf(1)
        }
        "gccgo" => {
            prec = 256
        }
        _ => {
            return
        }
    }
    let p = 1 - math::log(math::abs(ULP)) / math::log(2)
    if math::abs(p - prec) > 1e-10 {
        fmt::printf("BUG: got %g; want %g\n", p, prec)
    }
}
