// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/floatexample_test.go
module big_test

import fmt
import math
import math.big
import unsafe as _

//go:linkname example_float_add math/big.ExampleFloat_Add
export function example_float_add() {
    let mutable x = big::FloatValue {}
    let mutable y = big::FloatValue {}
    let mutable z = big::FloatValue {}
    x.set_int64(1000)
    y.set_float64(2.718281828)
    z.set_prec(32)
    z.add(&x, &y)
    fmt::printf("x = %.10g (%s, prec = %d, acc = %s)\n", &x, x.text('p', 0), x.prec(), x.acc())
    fmt::printf("y = %.10g (%s, prec = %d, acc = %s)\n", &y, y.text('p', 0), y.prec(), y.acc())
    fmt::printf("z = %.10g (%s, prec = %d, acc = %s)\n", &z, z.text('p', 0), z.prec(), z.acc())
}

//go:linkname example_float_shift math/big.ExampleFloat_shift
export function example_float_shift() {
    {
        let mutable s = -5
        while s <= 5 {
            let mutable x = big::new_float(0.5)
            x.set_mant_exp(x, x.mant_exp(nil) + s)
            fmt::println(x)
            s += 1
        }
    }
}

//go:linkname example_float_cmp math/big.ExampleFloat_Cmp
export function example_float_cmp() {
    let inf = math::inf(1)
    let zero = 0.0
    let operands = [-inf, -1.2, -zero, 0, +1.2, +inf]
    fmt::println("   x     y  cmp")
    fmt::println("---------------")
    for x64 in operands {
        let mutable x = big::new_float(x64)
        for y64 in operands {
            let y = big::new_float(y64)
            fmt::printf("%4g  %4g  %3d\n", x, y, x.cmp(y))
        }
        fmt::println()
    }
}

//go:linkname example_rounding_mode math/big.ExampleRoundingMode
export function example_rounding_mode() {
    let operands = [2.6, 2.5, 2.1, -2.1, -2.5, -2.6]
    fmt::print("   x")
    {
        let mutable mode = big::TO_NEAREST_EVEN
        while mode <= big::TO_POSITIVE_INF {
            fmt::printf("  %s", mode)
            mode += 1
        }
    }
    fmt::println()
    for f64 in operands {
        fmt::printf("%4g", f64)
        {
            let mutable mode = big::TO_NEAREST_EVEN
            while mode <= big::TO_POSITIVE_INF {
                let f = (&big::FloatValue {}).set_prec(2).set_mode(mode).set_float64(f64)
                fmt::printf("  %*g", mode.string().length(), f)
                mode += 1
            }
        }
        fmt::println()
    }
}

//go:linkname example_float_copy math/big.ExampleFloat_Copy
export function example_float_copy() {
    let mutable x = big::FloatValue {}
    let mutable z = big::FloatValue {}
    x.set_float64(1.23)
    let r = z.copy(&x)
    fmt::printf("a) r = %g, z = %g, x = %g, r == z = %v\n", r, &z, &x, r == &z)
    z.set_int64(42)
    fmt::printf("b) r = %g, z = %g, r == z = %v\n", r, &z, r == &z)
    x.set_prec(1)
    z.copy(&x)
    fmt::printf("c) z = %g, x = %g, z == x = %v\n", &z, &x, &z == &x)
}
