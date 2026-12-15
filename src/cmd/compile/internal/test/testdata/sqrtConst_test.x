// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import math
import testing

let mutable tests = ([struct { name: string, in: float, got: float, want: float }; 6]) { struct { name: string, in: float, got: float, want: float } { name: "sqrt0", in: 0, got: math::sqrt(0), want: 0 }, struct { name: string, in: float, got: float, want: float } { name: "sqrt1", in: 1, got: math::sqrt(1), want: 1 }, struct { name: string, in: float, got: float, want: float } { name: "sqrt2", in: 2, got: math::sqrt(2), want: math::SQRT2 }, struct { name: string, in: float, got: float, want: float } { name: "sqrt4", in: 4, got: math::sqrt(4), want: 2 }, struct { name: string, in: float, got: float, want: float } { name: "sqrt100", in: 100, got: math::sqrt(100), want: 10 }, struct { name: string, in: float, got: float, want: float } { name: "sqrt101", in: 101, got: math::sqrt(101), want: 10.04987562112089 } }

let nan_tests = ([struct { name: string, in: float, got: float }; 3]) { struct { name: string, in: float, got: float } { name: "sqrtNaN", in: math::nan(), got: math::sqrt(math::nan()) }, struct { name: string, in: float, got: float } { name: "sqrtNegative", in: -1, got: math::sqrt(-1) }, struct { name: string, in: float, got: float } { name: "sqrtNegInf", in: math::inf(-1), got: math::sqrt(math::inf(-1)) } }

export function test_sqrt_const(mutable t: &testing::T) {
    for test_1 in tests {
        if test_1.got != test_1.want {
            t.errorf("%s: math.Sqrt(%f): got %f, want %f\n", test_1.name, test_1.in, test_1.got, test_1.want)
        }
    }
    for test_2 in nan_tests {
        if math::is_nan(test_2.got) != true {
            t.errorf("%s: math.Sqrt(%f): got %f, want NaN\n", test_2.name, test_2.in, test_2.got)
        }
    }
    {
        let mutable got = math::sqrt(math::inf(1))
        if not math::is_inf(got, 1) {
            t.errorf("math.Sqrt(+Inf), got %f, want +Inf\n", got)
        }
    }
}
