// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/math/cmplx/example_test.x
module cmplx_test

import fmt
import math
import math.cmplx

export function example_abs() {
    fmt::printf("%.1f", cmplx::abs(3 + 4i))
}

// example_exp computes Euler's identity.
export function example_exp() {
    fmt::printf("%.1f", cmplx::exp(1i * math::PI) + 1)
}

export function example_polar() {
    let (r, theta) = cmplx::polar(2i)
    fmt::printf("r: %.1f, θ: %.1f*π", r, theta / math::PI)
}
