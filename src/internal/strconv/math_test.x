// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/math_test.go
module strconv_test

import math
import testing

export function test_log10_pow2(mutable t: &testing::T) {
    {
        let mutable x = -1600
        while x <= +1600 {
            let i_math = log10_pow2(x)
            let f_math = math::floor((x as float) * math::LN2 / math::LN10) as integer
            if i_math != f_math {
                t.common.errorf("log10Pow2(%d) = %d, want %d\n", x, i_math, f_math)
            }
            x += 1
        }
    }
}

export function test_log2_pow10(mutable t: &testing::T) {
    {
        let mutable x = -500
        while x <= +500 {
            let i_math = log2_pow10(x)
            let f_math = math::floor((x as float) * math::LN10 / math::LN2) as integer
            if i_math != f_math {
                t.common.errorf("log2Pow10(%d) = %d, want %d\n", x, i_math, f_math)
            }
            x += 1
        }
    }
}
